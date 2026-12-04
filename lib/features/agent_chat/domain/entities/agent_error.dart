import 'dart:convert';

import 'ai_gateway_entities.dart';

/// Thrown by the chat datasources when the AI gateway (directly or through the
/// bridge) answers with an error. Carries the HTTP status and the timing hints
/// OpenRouter sends with rate limits, so the app can explain the error and
/// disable the model for exactly as long as OpenRouter says.
class AgentGatewayException implements Exception {
  const AgentGatewayException(
    this.message, {
    this.statusCode,
    this.resetAt,
    this.retryAfter,
    this.providerCode,
    this.modelId,
  });

  /// Readable error text, never raw JSON.
  final String message;
  final int? statusCode;

  /// From the `X-RateLimit-Reset` header (Unix ms per OpenRouter's docs).
  final DateTime? resetAt;

  /// From the `Retry-After` header.
  final Duration? retryAfter;

  /// `error.metadata.provider_code`: set when the upstream model provider,
  /// not OpenRouter itself, produced the error.
  final String? providerCode;
  final String? modelId;

  @override
  String toString() =>
      statusCode == null ? message : 'HTTP $statusCode: $message';
}

enum AgentErrorKind {
  /// Daily quota for all free models is used up (`free-models-per-day`).
  dailyLimit,

  /// Too many requests in a short time (`free-models-per-min` or plain 429).
  rateLimit,

  /// The model's upstream provider is rate limiting it.
  upstreamBusy,
  noCredits,
  invalidApiKey,
  bridgeAuth,
  modelUnavailable,
  network,
  timeout,
  server,
  unknown,
}

/// Which models a failure makes unusable for a while.
enum ModelBlockScope { none, thisModel, allFreeModels }

class AgentFailure {
  const AgentFailure({
    required this.kind,
    required this.title,
    required this.message,
    required this.badge,
    this.blockScope = ModelBlockScope.none,
    this.blockedUntil,
  });

  final AgentErrorKind kind;
  final String title;
  final String message;
  final String badge;
  final ModelBlockScope blockScope;
  final DateTime? blockedUntil;

  bool get isLimit =>
      kind == AgentErrorKind.dailyLimit ||
      kind == AgentErrorKind.rateLimit ||
      kind == AgentErrorKind.upstreamBusy;

  /// Whether retrying right away can work (with the same model).
  bool get isRetryable => switch (kind) {
    AgentErrorKind.network ||
    AgentErrorKind.timeout ||
    AgentErrorKind.server ||
    AgentErrorKind.unknown => true,
    _ => false,
  };
}

AgentErrorKind? agentErrorKindFromName(String? name) {
  if (name == null) return null;
  for (final k in AgentErrorKind.values) {
    if (k.name == name) return k;
  }
  return null;
}

bool isFreeModelId(String modelId) {
  for (final m in kOpenRouterModels) {
    if (m.id == modelId) return m.isFree;
  }
  return modelId.endsWith(':free') || modelId == 'openrouter/free';
}

String modelLabelFor(String modelId) {
  for (final m in kOpenRouterModels) {
    if (m.id == modelId) return m.label;
  }
  return modelId;
}

/// "07:00", or "besok 07:00" when [time] is not today.
String formatResetTime(DateTime time, {DateTime? now}) {
  final local = time.toLocal();
  final ref = (now ?? DateTime.now()).toLocal();
  final hhmm =
      '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  final sameDay =
      local.year == ref.year &&
      local.month == ref.month &&
      local.day == ref.day;
  return sameDay ? hhmm : 'besok $hhmm';
}

/// "jam 07:00", or "besok jam 07:00" when [time] is not today.
String formatResetPhrase(DateTime time, {DateTime? now}) {
  final when = formatResetTime(time, now: now);
  return when.startsWith('besok ')
      ? 'besok jam ${when.substring(6)}'
      : 'jam $when';
}

/// "sekitar 40 detik lagi", "sekitar 3 menit lagi", or "jam 07:00".
String _waitPhrase(DateTime until, DateTime now) {
  final wait = until.difference(now);
  if (wait.inSeconds < 60) {
    final secs = wait.inSeconds < 1 ? 1 : wait.inSeconds;
    return 'sekitar $secs detik lagi';
  }
  if (wait.inMinutes < 60) {
    final mins = (wait.inSeconds / 60).ceil();
    return 'sekitar $mins menit lagi';
  }
  return formatResetPhrase(until, now: now);
}

final _statusPattern = RegExp(r'(?:HTTP|\()\s*(\d{3})\b');
final _jsonMessagePattern = RegExp(r'"message"\s*:\s*"((?:[^"\\]|\\.)*)"');
final _resetPattern = RegExp(
  r'X-RateLimit-Reset\\?"\s*:\s*\\?"?(\d{10,13})',
  caseSensitive: false,
);

/// Turns any chat error (from OpenRouter, the bridge, or the network) into
/// text a person can act on. Works on structured [AgentGatewayException]s and
/// on plain strings, including errors saved by older app/bridge versions.
AgentFailure describeAgentError(
  Object error, {
  String? modelId,
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  var text = error.toString().replaceFirst('Exception: ', '').trim();
  int? status;
  DateTime? resetAt;
  Duration? retryAfter;
  String? providerCode;
  var model = modelId;

  if (error is AgentGatewayException) {
    status = error.statusCode;
    resetAt = error.resetAt;
    retryAfter = error.retryAfter;
    providerCode = error.providerCode;
    model = error.modelId ?? model;
    text = error.message;
  }
  status ??= int.tryParse(_statusPattern.firstMatch(text)?.group(1) ?? '');
  if (resetAt == null) {
    final raw = _resetPattern.firstMatch(text)?.group(1);
    final n = int.tryParse(raw ?? '');
    if (n != null) {
      resetAt = DateTime.fromMillisecondsSinceEpoch(n < 1e12 ? n * 1000 : n);
    }
  }
  final inner = _jsonMessagePattern.firstMatch(text)?.group(1);
  final lower = text.toLowerCase();
  final modelName = model == null ? 'Model ini' : modelLabelFor(model);

  // Timing that OpenRouter itself reported, if any. Every fixed duration
  // below is only a fallback for when it reported nothing.
  final headerReset = resetAt != null && resetAt.isAfter(at) ? resetAt : null;
  final retryAt = retryAfter != null && retryAfter > Duration.zero
      ? at.add(retryAfter)
      : null;

  if (lower.contains('free-models-per-day')) {
    // Fallback: OpenRouter counts free-model requests "per UTC day"
    // (docs/api-reference/limits), so the next 00:00 UTC is the best guess.
    final utc = at.toUtc();
    final until =
        headerReset ??
        retryAt ??
        DateTime.utc(utc.year, utc.month, utc.day + 1);
    final when = formatResetTime(until, now: at);
    final whenPhrase = formatResetPhrase(until, now: at);
    return AgentFailure(
      kind: AgentErrorKind.dailyLimit,
      title: 'Kuota model gratis hari ini habis',
      message:
          'Jatah request harian untuk semua model gratis sudah terpakai. '
          'Bisa dipakai lagi $whenPhrase, atau isi minimal 10 credit di '
          'OpenRouter supaya jatahnya naik jadi 1.000 request per hari.',
      badge: 'Limit harian · reset $when',
      blockScope: ModelBlockScope.allFreeModels,
      blockedUntil: until,
    );
  }

  if (lower.contains('free-models-per-min')) {
    // Fallback guess: the documented limit is 20 requests per minute.
    final until = retryAt ?? headerReset ?? at.add(const Duration(minutes: 1));
    return AgentFailure(
      kind: AgentErrorKind.rateLimit,
      title: 'Terlalu banyak permintaan',
      message:
          'Batas 20 request per menit untuk model gratis tercapai. Kirim lagi '
          '${_waitPhrase(until, at)}.',
      badge: 'Limit per menit',
      blockScope: ModelBlockScope.allFreeModels,
      blockedUntil: until,
    );
  }

  // A provider_code means the upstream provider refused, not OpenRouter's
  // own limits (docs/api-reference/errors). The text match covers older
  // bridges that do not forward provider_code.
  final isUpstream =
      (providerCode != null && providerCode.isNotEmpty && status == 429) ||
      lower.contains('rate-limited upstream') ||
      lower.contains('temporarily rate-limited');
  if (isUpstream) {
    // Fallback guess when OpenRouter sends no Retry-After / reset time.
    final until = retryAt ?? headerReset ?? at.add(const Duration(minutes: 2));
    return AgentFailure(
      kind: AgentErrorKind.upstreamBusy,
      title: '$modelName sedang ramai',
      message:
          'Penyedia model ini lagi membatasi permintaan. Coba lagi '
          '${_waitPhrase(until, at)}, atau ganti ke model lain dulu.',
      badge: 'Model sibuk',
      blockScope: model == null
          ? ModelBlockScope.none
          : ModelBlockScope.thisModel,
      blockedUntil: until,
    );
  }

  if (status == 429 || lower.contains('rate limit')) {
    // Fallback guess when OpenRouter sends no Retry-After / reset time.
    final until = retryAt ?? headerReset ?? at.add(const Duration(minutes: 1));
    return AgentFailure(
      kind: AgentErrorKind.rateLimit,
      title: 'Terlalu banyak permintaan',
      message: 'Rate limit tercapai. Kirim lagi ${_waitPhrase(until, at)}.',
      badge: 'Rate limit',
      blockScope: model == null
          ? ModelBlockScope.none
          : ModelBlockScope.thisModel,
      blockedUntil: until,
    );
  }

  if (lower.contains('bridge_token') ||
      lower.contains('unauthorized: bridge')) {
    return const AgentFailure(
      kind: AgentErrorKind.bridgeAuth,
      title: 'Token bridge tidak cocok',
      message:
          'Server menolak koneksi. Samakan Bridge Token di tab Host dengan '
          'BRIDGE_TOKEN di file .env server.',
      badge: 'Token salah',
    );
  }

  if (status == 402 ||
      lower.contains('insufficient credits') ||
      lower.contains('more credits')) {
    return const AgentFailure(
      kind: AgentErrorKind.noCredits,
      title: 'Kredit OpenRouter habis',
      message:
          'Model berbayar butuh kredit. Pilih model bertanda FREE, atau isi '
          'kredit di openrouter.ai.',
      badge: 'Kredit habis',
    );
  }

  if (status == 401 ||
      lower.contains('invalid api key') ||
      lower.contains('no auth credentials') ||
      lower.contains('user not found')) {
    return const AgentFailure(
      kind: AgentErrorKind.invalidApiKey,
      title: 'API key OpenRouter tidak valid',
      message:
          'Cek API key di tab Host. Kalau pakai Remote Bridge, cek '
          'OPENROUTER_API_KEY di file .env server.',
      badge: 'API key salah',
    );
  }

  if (status == 404 ||
      lower.contains('no endpoints found') ||
      lower.contains('not a valid model')) {
    return AgentFailure(
      kind: AgentErrorKind.modelUnavailable,
      // The 30 minutes is a guess: OpenRouter gives no retry time for 404s.
      title: '$modelName tidak tersedia',
      message: 'Model ini sedang tidak bisa dipakai di OpenRouter. Pilih model lain.',
      badge: 'Model tidak tersedia',
      blockScope: model == null
          ? ModelBlockScope.none
          : ModelBlockScope.thisModel,
      blockedUntil: at.add(const Duration(minutes: 30)),
    );
  }

  if (lower.contains('timeout') || lower.contains('terlalu lama')) {
    return const AgentFailure(
      kind: AgentErrorKind.timeout,
      title: 'Respons terlalu lama',
      message: 'Server tidak menjawab tepat waktu. Coba kirim lagi.',
      badge: 'Timeout — ketuk untuk coba lagi',
    );
  }

  if (lower.contains('socketexception') ||
      lower.contains('connection refused') ||
      lower.contains('connection reset') ||
      lower.contains('failed host lookup') ||
      lower.contains('network is unreachable') ||
      lower.contains('terputus') ||
      lower.contains('gagal menjangkau')) {
    return const AgentFailure(
      kind: AgentErrorKind.network,
      title: 'Koneksi terputus',
      message:
          'Tidak bisa menjangkau server. Pastikan internet dan Tailscale aktif, '
          'lalu coba lagi.',
      badge: 'Offline — ketuk untuk coba lagi',
    );
  }

  if (status != null && status >= 500) {
    return const AgentFailure(
      kind: AgentErrorKind.server,
      title: 'Server AI sedang bermasalah',
      message: 'Gangguan di sisi penyedia AI. Coba lagi sebentar lagi.',
      badge: 'Gangguan server — ketuk untuk coba lagi',
    );
  }

  var detail = (inner ?? text).replaceAll(r'\"', '"').trim();
  detail = detail.replaceFirst(RegExp(r'^OpenRouter HTTP \d{3}:\s*'), '');
  if (detail.length > 180) detail = '${detail.substring(0, 180)}…';
  return AgentFailure(
    kind: AgentErrorKind.unknown,
    title: 'Permintaan gagal diproses',
    message: detail.isEmpty
        ? 'Terjadi kesalahan yang tidak diketahui.'
        : detail,
    badge: 'Gagal — ketuk untuk coba lagi',
  );
}

/// Builds an [AgentGatewayException] from an OpenRouter error response.
///
/// [resetHeader] and [retryAfter] come from the HTTP response headers
/// `X-RateLimit-Reset` and `Retry-After`, which OpenRouter documents for 429s.
/// Real free-model 429 bodies also repeat those headers inside
/// `error.metadata.headers`; that copy is used when the HTTP header is absent.
AgentGatewayException gatewayExceptionFromBody(
  int statusCode,
  String body, {
  String? modelId,
  String? resetHeader,
  Duration? retryAfter,
}) {
  String? message;
  String? providerCode;
  var resetAt = parseRateLimitReset(resetHeader);
  var retry = retryAfter;
  try {
    final decoded = jsonDecode(body);
    final err = decoded is Map<String, dynamic> ? decoded['error'] : null;
    if (err is Map<String, dynamic>) {
      message = err['message']?.toString();
      final meta = err['metadata'];
      if (meta is Map<String, dynamic>) {
        final raw = meta['raw'];
        if (raw is String &&
            raw.trim().isNotEmpty &&
            (message == null ||
                message.isEmpty ||
                message.toLowerCase() == 'provider returned error')) {
          message = raw.trim();
        }
        final code = meta['provider_code']?.toString().trim();
        if (code != null && code.isNotEmpty) providerCode = code;
        final headers = meta['headers'];
        if (headers is Map) {
          for (final entry in headers.entries) {
            final key = entry.key.toString().toLowerCase();
            if (key == 'x-ratelimit-reset') {
              resetAt ??= parseRateLimitReset(entry.value.toString());
            } else if (key == 'retry-after' && retry == null) {
              final secs = int.tryParse(entry.value.toString().trim());
              if (secs != null && secs > 0) retry = Duration(seconds: secs);
            }
          }
        }
      }
    } else if (err is String) {
      message = err;
    }
  } catch (_) {}
  message ??= body.trim().isEmpty ? 'HTTP $statusCode' : body.trim();
  if (message.length > 300) message = '${message.substring(0, 300)}…';
  return AgentGatewayException(
    message,
    statusCode: statusCode,
    resetAt: resetAt,
    retryAfter: retry,
    providerCode: providerCode,
    modelId: modelId,
  );
}

/// Parses `X-RateLimit-Reset`: Unix milliseconds per OpenRouter's docs;
/// values that look like Unix seconds are accepted too.
DateTime? parseRateLimitReset(String? value) {
  final n = num.tryParse(value?.trim() ?? '')?.toInt();
  if (n == null || n <= 0) return null;
  return DateTime.fromMillisecondsSinceEpoch(n < 1e12 ? n * 1000 : n);
}

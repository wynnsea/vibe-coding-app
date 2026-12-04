import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wynndiff/core/storage/app_local_storage.dart';
import 'package:wynndiff/features/agent_chat/data/datasources/openrouter_agent_datasource.dart';
import 'package:wynndiff/features/agent_chat/domain/entities/agent_error.dart';
import 'package:wynndiff/features/agent_chat/presentation/providers/model_limits_provider.dart';

void main() {
  // 2026-12-04 10:00 UTC
  final now = DateTime.utc(2026, 12, 4, 10);

  group('describeAgentError', () {
    test(
      'raw bridge text for the daily free limit (old bridge, truncated)',
      () {
        const raw =
            'OpenRouter HTTP 429: {"error":{"message":"Rate limit exceeded: '
            'free-models-per-day. Add 10 credits to unlock 1000 free model '
            'requests per day: https://openrouter.ai/settings/credits","code":429,'
            '"metadata":{"headers":…';
        final f = describeAgentError(
          Exception(raw),
          modelId: 'openrouter/free',
          now: now,
        );
        expect(f.kind, AgentErrorKind.dailyLimit);
        expect(f.blockScope, ModelBlockScope.allFreeModels);
        // No reset header survived truncation: falls back to next 00:00 UTC.
        expect(f.blockedUntil, DateTime.utc(2026, 12, 5));
        expect(f.message, isNot(contains('{')));
        expect(f.title, 'Kuota model gratis hari ini habis');
      },
    );

    test('uses X-RateLimit-Reset when the body has it', () {
      final reset = DateTime.utc(2026, 12, 5, 0, 0);
      final ex = gatewayExceptionFromBody(
        429,
        '{"error":{"message":"Rate limit exceeded: free-models-per-day",'
        '"code":429,"metadata":{"headers":{"X-RateLimit-Reset":'
        '"${reset.millisecondsSinceEpoch}"}}}}',
        modelId: 'google/gemma-4-31b-it:free',
      );
      expect(ex.statusCode, 429);
      expect(ex.message, 'Rate limit exceeded: free-models-per-day');
      final f = describeAgentError(ex, now: now);
      expect(f.kind, AgentErrorKind.dailyLimit);
      expect(f.blockedUntil!.isAtSameMomentAs(reset), isTrue);
    });

    test('structured error from the new bridge', () {
      final f = describeAgentError(
        AgentGatewayException(
          'Rate limit exceeded: free-models-per-day. Add 10 credits…',
          statusCode: 429,
          resetAt: DateTime.utc(2026, 12, 5),
          modelId: 'openrouter/free',
        ),
        now: now,
      );
      expect(f.kind, AgentErrorKind.dailyLimit);
      expect(
        f.blockedUntil!.isAtSameMomentAs(DateTime.utc(2026, 12, 5)),
        isTrue,
      );
    });

    test('upstream rate limit blocks only that model', () {
      final ex = gatewayExceptionFromBody(
        429,
        '{"error":{"message":"Provider returned error","code":429,'
        '"metadata":{"raw":"google/gemma-4-31b-it:free is temporarily '
        'rate-limited upstream. Please retry shortly."}}}',
        modelId: 'google/gemma-4-31b-it:free',
      );
      final f = describeAgentError(ex, now: now);
      expect(f.kind, AgentErrorKind.upstreamBusy);
      expect(f.blockScope, ModelBlockScope.thisModel);
      expect(f.title, 'Gemma 4 31B sedang ramai');
    });

    test('HTTP X-RateLimit-Reset header wins over the body copy', () {
      final fromHeader = DateTime.utc(2026, 12, 4, 23, 30);
      final ex = gatewayExceptionFromBody(
        429,
        '{"error":{"message":"Rate limit exceeded: free-models-per-day",'
        '"metadata":{"headers":{"X-RateLimit-Reset":"1"}}}}',
        resetHeader: '${fromHeader.millisecondsSinceEpoch}',
      );
      expect(ex.resetAt!.isAtSameMomentAs(fromHeader), isTrue);
      final f = describeAgentError(ex, now: now);
      expect(f.blockedUntil!.isAtSameMomentAs(fromHeader), isTrue);
    });

    test('Retry-After sets how long a rate limit lasts', () {
      final f = describeAgentError(
        const AgentGatewayException(
          'Rate limit exceeded',
          statusCode: 429,
          retryAfter: Duration(seconds: 45),
          modelId: 'google/gemma-4-31b-it:free',
        ),
        now: now,
      );
      expect(f.kind, AgentErrorKind.rateLimit);
      expect(f.blockedUntil, now.add(const Duration(seconds: 45)));
      expect(f.message, contains('sekitar 45 detik lagi'));
    });

    test('provider_code marks an upstream error without text matching', () {
      final ex = gatewayExceptionFromBody(
        429,
        '{"error":{"code":429,"message":"Rate limit exceeded",'
        '"metadata":{"error_type":"rate_limit_exceeded",'
        '"provider_code":"rate_limited"}}}',
        modelId: 'nvidia/nemotron-3.5-lightning:free',
        retryAfter: const Duration(minutes: 5),
      );
      expect(ex.providerCode, 'rate_limited');
      final f = describeAgentError(ex, now: now);
      expect(f.kind, AgentErrorKind.upstreamBusy);
      expect(f.blockScope, ModelBlockScope.thisModel);
      expect(f.blockedUntil, now.add(const Duration(minutes: 5)));
    });

    test('falls back to guessed durations only without timing hints', () {
      final f = describeAgentError(
        const AgentGatewayException('Rate limit exceeded', statusCode: 429),
        modelId: 'openrouter/free',
        now: now,
      );
      expect(f.blockedUntil, now.add(const Duration(minutes: 1)));
    });

    test('parses Retry-After as seconds or HTTP date', () {
      expect(parseRetryAfterHeader('30'), const Duration(seconds: 30));
      final at = DateTime.utc(2026, 12, 4, 10);
      expect(
        parseRetryAfterHeader('Fri, 04 Dec 2026 10:01:30 GMT', now: at),
        const Duration(seconds: 90),
      );
      expect(parseRetryAfterHeader('soon'), isNull);
      expect(parseRetryAfterHeader(null), isNull);
    });

    test('other common failures get readable text', () {
      expect(
        describeAgentError(Exception('Unauthorized: BRIDGE_TOKEN tidak cocok'))
            .kind,
        AgentErrorKind.bridgeAuth,
      );
      expect(
        describeAgentError(
          const AgentGatewayException(
            'No auth credentials found',
            statusCode: 401,
          ),
        ).kind,
        AgentErrorKind.invalidApiKey,
      );
      expect(
        describeAgentError(Exception('SocketException: Connection refused'))
            .isRetryable,
        isTrue,
      );
      final unknown = describeAgentError(
        Exception('OpenRouter HTTP 400: {"error":{"message":"Bad thing"}}'),
      );
      expect(unknown.kind, AgentErrorKind.unknown);
      expect(unknown.message, 'Bad thing');
    });
  });

  group('ModelLimitsNotifier', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AppLocalStorage.init();
    });
    tearDown(() => AppLocalStorage.setInstanceForTest(null));

    test('daily limit blocks every free model and survives a restart', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final until = DateTime.now().add(const Duration(hours: 3));
      container
          .read(modelLimitsProvider.notifier)
          .recordFailure(
            AgentFailure(
              kind: AgentErrorKind.dailyLimit,
              title: '',
              message: '',
              badge: '',
              blockScope: ModelBlockScope.allFreeModels,
              blockedUntil: until,
            ),
            'openrouter/free',
          );

      final state = container.read(modelLimitsProvider);
      expect(state.blockFor('google/gemma-4-31b-it:free'), isNotNull);
      expect(state.blockFor('anthropic/claude-sonnet-4'), isNull);

      final reloaded = ProviderContainer();
      addTearDown(reloaded.dispose);
      expect(
        reloaded
            .read(modelLimitsProvider)
            .blockFor('nvidia/nemotron-3.5-lightning:free')
            ?.kind,
        AgentErrorKind.dailyLimit,
      );

      reloaded.read(modelLimitsProvider.notifier).clearAll();
      expect(
        reloaded.read(modelLimitsProvider).blockFor('openrouter/free'),
        isNull,
      );
    });

    test('expired blocks do not apply', () {
      final state = ModelLimitsState(
        perModel: {
          'x:free': ModelBlock(
            until: DateTime.now().subtract(const Duration(seconds: 1)),
            kind: AgentErrorKind.upstreamBusy,
          ),
        },
      );
      expect(state.blockFor('x:free'), isNull);
      expect(state.pruned(DateTime.now()).isEmpty, isTrue);
    });
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/storage/app_local_storage.dart';
import '../../domain/entities/agent_error.dart';

/// Why and until when a model cannot be used.
class ModelBlock {
  const ModelBlock({required this.until, required this.kind});

  final DateTime until;
  final AgentErrorKind kind;

  /// Short label for the model picker, e.g. "Limit harian · reset 07:00".
  String get label {
    final when = formatResetTime(until);
    return switch (kind) {
      AgentErrorKind.dailyLimit => 'Kuota harian habis · reset $when',
      AgentErrorKind.upstreamBusy => 'Sedang ramai · coba lagi $when',
      AgentErrorKind.modelUnavailable => 'Tidak tersedia · cek lagi $when',
      _ => 'Kena limit · coba lagi $when',
    };
  }

  Map<String, Object> toJson() => {
    'until': until.millisecondsSinceEpoch,
    'kind': kind.name,
  };

  static ModelBlock? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final ms = (raw['until'] as num?)?.toInt();
    final kind = agentErrorKindFromName(raw['kind']?.toString());
    if (ms == null || kind == null) return null;
    return ModelBlock(
      until: DateTime.fromMillisecondsSinceEpoch(ms),
      kind: kind,
    );
  }
}

class ModelLimitsState {
  const ModelLimitsState({this.perModel = const {}, this.freeTier});

  /// Blocks for one model id.
  final Map<String, ModelBlock> perModel;

  /// Block that applies to every free model (OpenRouter's free quota is
  /// shared by all of them).
  final ModelBlock? freeTier;

  bool get isEmpty => perModel.isEmpty && freeTier == null;

  /// The active block for [modelId], the one that lasts longest if several
  /// apply, or null if the model can be used now.
  ModelBlock? blockFor(String modelId, {DateTime? now}) {
    final at = now ?? DateTime.now();
    ModelBlock? best;
    for (final b in [perModel[modelId], if (isFreeModelId(modelId)) freeTier]) {
      if (b == null || !b.until.isAfter(at)) continue;
      if (best == null || b.until.isAfter(best.until)) best = b;
    }
    return best;
  }

  /// Drops blocks that have already expired.
  ModelLimitsState pruned(DateTime now) {
    return ModelLimitsState(
      perModel: {
        for (final e in perModel.entries)
          if (e.value.until.isAfter(now)) e.key: e.value,
      },
      freeTier: freeTier != null && freeTier!.until.isAfter(now)
          ? freeTier
          : null,
    );
  }

  DateTime? get nextExpiry {
    DateTime? next;
    for (final b in [...perModel.values, ?freeTier]) {
      if (next == null || b.until.isBefore(next)) next = b.until;
    }
    return next;
  }

  String toJson() => jsonEncode({
    'perModel': {for (final e in perModel.entries) e.key: e.value.toJson()},
    'freeTier': freeTier?.toJson(),
  });

  static ModelLimitsState fromJson(String? raw) {
    if (raw == null || raw.isEmpty) return const ModelLimitsState();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final per = <String, ModelBlock>{};
      final rawPer = map['perModel'];
      if (rawPer is Map<String, dynamic>) {
        for (final e in rawPer.entries) {
          final block = ModelBlock.fromJson(e.value);
          if (block != null) per[e.key] = block;
        }
      }
      return ModelLimitsState(
        perModel: per,
        freeTier: ModelBlock.fromJson(map['freeTier']),
      );
    } catch (_) {
      return const ModelLimitsState();
    }
  }
}

/// Tracks models disabled by rate limits, persists them across restarts and
/// re-enables them automatically when their limit resets.
class ModelLimitsNotifier extends Notifier<ModelLimitsState> {
  Timer? _expiryTimer;

  @override
  ModelLimitsState build() {
    ref.onDispose(() => _expiryTimer?.cancel());
    final loaded = ModelLimitsState.fromJson(
      AppLocalStorage.loadModelLimitsJson(),
    ).pruned(DateTime.now());
    _scheduleExpiry(loaded);
    return loaded;
  }

  void _set(ModelLimitsState next) {
    state = next;
    _scheduleExpiry(next);
    unawaited(AppLocalStorage.saveModelLimitsJson(next.toJson()));
  }

  void _scheduleExpiry(ModelLimitsState s) {
    _expiryTimer?.cancel();
    final next = s.nextExpiry;
    if (next == null) return;
    final delay = next.difference(DateTime.now()) + const Duration(seconds: 1);
    _expiryTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
      _set(state.pruned(DateTime.now()));
    });
  }

  /// Records the block a failure implies for [modelId], if any.
  void recordFailure(AgentFailure failure, String modelId) {
    final until = failure.blockedUntil;
    if (until == null || !until.isAfter(DateTime.now())) return;
    final block = ModelBlock(until: until, kind: failure.kind);
    switch (failure.blockScope) {
      case ModelBlockScope.none:
        return;
      case ModelBlockScope.thisModel:
        _set(
          ModelLimitsState(
            perModel: {...state.perModel, modelId: block},
            freeTier: state.freeTier,
          ),
        );
      case ModelBlockScope.allFreeModels:
        _set(ModelLimitsState(perModel: state.perModel, freeTier: block));
    }
  }

  /// Forgets every block, e.g. after the user added OpenRouter credits.
  void clearAll() => _set(const ModelLimitsState());
}

final modelLimitsProvider =
    NotifierProvider<ModelLimitsNotifier, ModelLimitsState>(
      ModelLimitsNotifier.new,
    );

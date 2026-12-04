import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../storage/app_local_storage.dart';
import 'wynn_bridge_client.dart';

/// A saved bridge host (e.g. "PC Rumah", "VPS") the user can switch between.
///
/// Only host, port and token come from [config]; whether Remote Bridge mode is
/// on is a single app-wide switch kept in [BridgeProfilesState.enabled].
@immutable
class BridgeHostProfile {
  const BridgeHostProfile({
    required this.id,
    required this.name,
    required this.config,
  });

  final String id;
  final String name;
  final BridgeConfig config;

  String get endpointLabel => '${config.hostAddress}:${config.hostPort}';

  BridgeHostProfile copyWith({String? name, BridgeConfig? config}) {
    return BridgeHostProfile(
      id: id,
      name: name ?? this.name,
      config: config ?? this.config,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'hostAddress': config.hostAddress,
    'hostPort': config.hostPort,
    'token': config.token,
  };

  static BridgeHostProfile? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final id = raw['id']?.toString() ?? '';
    final host = raw['hostAddress']?.toString().trim() ?? '';
    if (id.isEmpty || host.isEmpty) return null;
    final port = (raw['hostPort'] as num?)?.toInt() ?? 8787;
    return BridgeHostProfile(
      id: id,
      name: (raw['name']?.toString().trim().isNotEmpty ?? false)
          ? raw['name'].toString().trim()
          : host,
      config: BridgeConfig(
        hostAddress: host,
        hostPort: port > 0 && port <= 65535 ? port : 8787,
        token: raw['token']?.toString() ?? '',
      ),
    );
  }
}

@immutable
class BridgeProfilesState {
  const BridgeProfilesState({
    required this.profiles,
    required this.activeId,
    required this.enabled,
  });

  /// Never empty.
  final List<BridgeHostProfile> profiles;
  final String activeId;
  final bool enabled;

  BridgeHostProfile get active => profiles.firstWhere(
    (p) => p.id == activeId,
    orElse: () => profiles.first,
  );

  /// The effective config every bridge call uses.
  BridgeConfig get activeConfig => active.config.copyWith(enabled: enabled);

  BridgeProfilesState copyWith({
    List<BridgeHostProfile>? profiles,
    String? activeId,
    bool? enabled,
  }) {
    return BridgeProfilesState(
      profiles: profiles ?? this.profiles,
      activeId: activeId ?? this.activeId,
      enabled: enabled ?? this.enabled,
    );
  }

  /// Builds the initial state from a single legacy [BridgeConfig].
  factory BridgeProfilesState.single(BridgeConfig config) {
    return BridgeProfilesState(
      profiles: [
        BridgeHostProfile(id: 'host-1', name: 'Host Utama', config: config),
      ],
      activeId: 'host-1',
      enabled: config.enabled,
    );
  }
}

class BridgeProfilesNotifier extends Notifier<BridgeProfilesState> {
  @override
  BridgeProfilesState build() {
    return AppLocalStorage.loadBridgeProfiles(
      fallback: BridgeConfig.fromEnvironment(),
    );
  }

  void _set(BridgeProfilesState next) {
    state = next;
    unawaited(AppLocalStorage.saveBridgeProfiles(next));
  }

  /// Switches the active host. Returns false if [id] is unknown.
  bool select(String id) {
    if (id == state.activeId) return true;
    if (!state.profiles.any((p) => p.id == id)) return false;
    _set(state.copyWith(activeId: id));
    return true;
  }

  /// Adds a host profile and makes it active. Returns its id.
  String add({
    required String name,
    required String hostAddress,
    required int hostPort,
    String token = '',
  }) {
    final id = 'host-${DateTime.now().microsecondsSinceEpoch}';
    final profile = BridgeHostProfile(
      id: id,
      name: name.trim().isEmpty ? hostAddress.trim() : name.trim(),
      config: BridgeConfig(
        hostAddress: hostAddress.trim(),
        hostPort: hostPort,
        token: token.trim(),
      ),
    );
    _set(state.copyWith(profiles: [...state.profiles, profile], activeId: id));
    return id;
  }

  void rename(String id, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _set(
      state.copyWith(
        profiles: [
          for (final p in state.profiles)
            p.id == id ? p.copyWith(name: trimmed) : p,
        ],
      ),
    );
  }

  /// Removes a profile. The last remaining profile cannot be removed.
  bool remove(String id) {
    if (state.profiles.length <= 1) return false;
    final remaining = [
      for (final p in state.profiles)
        if (p.id != id) p,
    ];
    if (remaining.length == state.profiles.length) return false;
    _set(
      state.copyWith(
        profiles: remaining,
        activeId: state.activeId == id ? remaining.first.id : state.activeId,
      ),
    );
    return true;
  }

  /// Edits the active profile's endpoint/token and/or the global switch.
  void updateActive({
    String? hostAddress,
    int? hostPort,
    String? token,
    bool? enabled,
  }) {
    final active = state.active;
    final updated = active.copyWith(
      config: active.config.copyWith(
        hostAddress: hostAddress,
        hostPort: hostPort,
        token: token,
      ),
    );
    _set(
      state.copyWith(
        profiles: [
          for (final p in state.profiles) p.id == active.id ? updated : p,
        ],
        enabled: enabled,
      ),
    );
  }
}

final bridgeProfilesProvider =
    NotifierProvider<BridgeProfilesNotifier, BridgeProfilesState>(
      BridgeProfilesNotifier.new,
    );

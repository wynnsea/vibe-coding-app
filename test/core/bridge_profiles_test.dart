import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wynndiff/core/network/wynn_bridge_client.dart';
import 'package:wynndiff/core/storage/app_local_storage.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppLocalStorage.init();
  });
  tearDown(() => AppLocalStorage.setInstanceForTest(null));

  test('migrates the legacy single-host config into one profile', () async {
    await AppLocalStorage.saveBridgeConfig(
      const BridgeConfig(
        hostAddress: '100.85.100.80',
        hostPort: 8787,
        token: 'lama',
        enabled: true,
      ),
    );

    final state = AppLocalStorage.loadBridgeProfiles(
      fallback: const BridgeConfig(),
    );

    expect(state.profiles, hasLength(1));
    expect(state.active.config.hostAddress, '100.85.100.80');
    expect(state.active.config.token, 'lama');
    expect(state.enabled, isTrue);
  });

  test('bridgeConfigProvider follows the selected profile', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final profiles = container.read(bridgeProfilesProvider.notifier);
    container.read(bridgeConfigProvider.notifier).update(enabled: true);
    final firstId = container.read(bridgeProfilesProvider).activeId;

    final vpsId = profiles.add(
      name: 'VPS',
      hostAddress: '100.93.214.19',
      hostPort: 8787,
      token: 'vps-token',
    );

    var cfg = container.read(bridgeConfigProvider);
    expect(cfg.hostAddress, '100.93.214.19');
    expect(cfg.token, 'vps-token');
    expect(cfg.isActive, isTrue, reason: 'Remote Bridge switch is global');

    // Editing through bridgeConfigProvider changes only the active profile.
    container.read(bridgeConfigProvider.notifier).update(hostPort: 9000);
    expect(container.read(bridgeConfigProvider).hostPort, 9000);

    profiles.select(firstId);
    cfg = container.read(bridgeConfigProvider);
    expect(cfg.hostAddress, isNot('100.93.214.19'));
    expect(cfg.hostPort, isNot(9000));

    profiles.select(vpsId);
    expect(container.read(bridgeConfigProvider).hostPort, 9000);
  });

  test('profiles persist and the last profile cannot be removed', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final profiles = container.read(bridgeProfilesProvider.notifier);

    final vpsId = profiles.add(
      name: 'VPS',
      hostAddress: '100.93.214.19',
      hostPort: 8787,
    );
    profiles.rename(vpsId, 'VPS Produksi');
    await Future<void>.delayed(Duration.zero);

    final restored = AppLocalStorage.loadBridgeProfiles(
      fallback: const BridgeConfig(),
    );
    expect(restored.profiles, hasLength(2));
    expect(restored.activeId, vpsId);
    expect(restored.active.name, 'VPS Produksi');

    expect(profiles.remove(vpsId), isTrue);
    final remaining = container.read(bridgeProfilesProvider);
    expect(remaining.profiles, hasLength(1));
    expect(remaining.activeId, remaining.profiles.first.id);
    expect(profiles.remove(remaining.activeId), isFalse);
  });
}

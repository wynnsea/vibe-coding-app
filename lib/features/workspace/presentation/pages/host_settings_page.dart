import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/animation/animation.dart';
import '../../../../core/network/wynn_bridge_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/theme_mode_provider.dart';
import '../../../../core/widgets/glass_surface.dart';
import '../../../../core/widgets/motion_widgets.dart';
import '../../../agent_chat/domain/entities/ai_gateway_entities.dart';
import '../../../agent_chat/domain/entities/token_usage_entities.dart';
import '../../../agent_chat/presentation/pages/token_usage_page.dart';
import '../../../agent_chat/presentation/providers/agent_chat_provider.dart';
import '../../../agent_chat/presentation/providers/ai_gateway_provider.dart';
import '../../../agent_chat/presentation/providers/persona_memory_provider.dart';
import '../../../agent_chat/presentation/providers/token_usage_provider.dart';
import '../../../ai_avatar/presentation/widgets/avatar_debug_page.dart';
import '../../domain/entities/workspace_entities.dart';
import '../providers/workspace_provider.dart';
import 'logs_page.dart';

/// Host & Bridge configuration page with editable address/port validation,
/// connection test, disconnect control, and collapsed developer endpoint info (T7.2).
class HostSettingsPage extends ConsumerStatefulWidget {
  const HostSettingsPage({super.key});

  @override
  ConsumerState<HostSettingsPage> createState() => _HostSettingsPageState();
}

class _HostSettingsPageState extends ConsumerState<HostSettingsPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _addressController;
  late final TextEditingController _portController;
  late final TextEditingController _bridgeTokenController;

  @override
  void initState() {
    super.initState();
    final bridgeCfg = ref.read(bridgeConfigProvider);
    _addressController = TextEditingController(text: bridgeCfg.hostAddress);
    _portController = TextEditingController(text: '${bridgeCfg.hostPort}');
    _bridgeTokenController = TextEditingController(text: bridgeCfg.token);
  }

  @override
  void dispose() {
    _addressController.dispose();
    _portController.dispose();
    _bridgeTokenController.dispose();
    super.dispose();
  }

  String? _validateAddress(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Alamat host wajib diisi';
    final pattern = RegExp(r'^[a-zA-Z0-9.-]+$');
    if (!pattern.hasMatch(v)) {
      return 'Gunakan IP atau hostname valid tanpa spasi';
    }
    return null;
  }

  String? _validatePort(String? value) {
    final v = value?.trim() ?? '';
    final port = int.tryParse(v);
    if (port == null || port < 1 || port > 65535) {
      return 'Port harus 1–65535';
    }
    return null;
  }

  /// Saves the address/port fields into the active profile if they are valid,
  /// so unsaved edits are not lost when switching to another host.
  void _saveFieldsToActiveProfile() {
    final address = _addressController.text.trim();
    final port = int.tryParse(_portController.text.trim());
    if (_validateAddress(address) != null || _validatePort('$port') != null) {
      return;
    }
    ref
        .read(bridgeConfigProvider.notifier)
        .update(
          hostAddress: address,
          hostPort: port,
          token: _bridgeTokenController.text.trim(),
        );
  }

  void _loadFieldsFromActiveProfile() {
    final cfg = ref.read(bridgeConfigProvider);
    _addressController.text = cfg.hostAddress;
    _portController.text = '${cfg.hostPort}';
    _bridgeTokenController.text = cfg.token;
    _formKey.currentState?.validate();
  }

  Future<void> _switchProfile(String id) async {
    if (id == ref.read(bridgeProfilesProvider).activeId) return;
    _saveFieldsToActiveProfile();
    if (!ref.read(bridgeProfilesProvider.notifier).select(id)) return;
    _loadFieldsFromActiveProfile();
    final cfg = ref.read(bridgeConfigProvider);
    ref
        .read(workspaceOverviewProvider.notifier)
        .switchHost(address: cfg.hostAddress, port: cfg.hostPort);
    if (cfg.enabled) {
      await _testConnection();
    }
  }

  Future<void> _addProfile() async {
    final result = await showDialog<_NewHostResult>(
      context: context,
      builder: (_) => _AddHostDialog(
        validateAddress: _validateAddress,
        validatePort: _validatePort,
      ),
    );
    if (result == null || !mounted) return;
    _saveFieldsToActiveProfile();
    ref
        .read(bridgeProfilesProvider.notifier)
        .add(
          name: result.name,
          hostAddress: result.address,
          hostPort: result.port,
          token: result.token,
        );
    _loadFieldsFromActiveProfile();
    final cfg = ref.read(bridgeConfigProvider);
    ref
        .read(workspaceOverviewProvider.notifier)
        .switchHost(address: cfg.hostAddress, port: cfg.hostPort);
    if (cfg.enabled) {
      await _testConnection();
    }
  }

  Future<void> _renameProfile(BridgeHostProfile profile) async {
    final controller = TextEditingController(text: profile.name);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Ganti nama host'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) => Navigator.of(dialogCtx).pop(v),
          decoration: const InputDecoration(hintText: 'mis. VPS, PC Rumah'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(controller.text),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    ref.read(bridgeProfilesProvider.notifier).rename(profile.id, name);
  }

  Future<void> _deleteProfile(BridgeHostProfile profile) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Hapus host?'),
        content: Text(
          'Profil "${profile.name}" (${profile.endpointLabel}) akan dihapus dari '
          'aplikasi. Server-nya sendiri tidak berubah.',
          style: const TextStyle(
            fontSize: 13.5,
            color: AppColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.diffDelText,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final wasActive = ref.read(bridgeProfilesProvider).activeId == profile.id;
    if (!ref.read(bridgeProfilesProvider.notifier).remove(profile.id)) return;
    if (!wasActive) return;
    _loadFieldsFromActiveProfile();
    final cfg = ref.read(bridgeConfigProvider);
    ref
        .read(workspaceOverviewProvider.notifier)
        .switchHost(address: cfg.hostAddress, port: cfg.hostPort);
  }

  Future<void> _testConnection() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final address = _addressController.text.trim();
    final port = int.parse(_portController.text.trim());
    ref
        .read(bridgeConfigProvider.notifier)
        .update(
          hostAddress: address,
          hostPort: port,
          token: _bridgeTokenController.text.trim(),
        );
    final notifier = ref.read(workspaceOverviewProvider.notifier);
    notifier.updateHostEndpoint(address: address, port: port);
    try {
      final latency = await notifier.reconnect();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Terhubung ke $address:$port (${latency}ms)'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(workspaceOverviewProvider).hostStatus;
    final (badgeBg, badgeFg) = switch (status.connectionState) {
      HostConnectionState.connected => (
        AppColors.tintGreenBg,
        AppColors.tintGreenFg,
      ),
      HostConnectionState.connecting => (
        AppColors.tintAmberBg,
        AppColors.tintAmberFg,
      ),
      HostConnectionState.disconnected => (
        AppColors.diffDelBg,
        AppColors.diffDelText,
      ),
    };

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 118),
        children: [
          Text(
            'Host & Bridge',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Koneksi privat antar perangkat ke mesin host repository',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 18),
          GlassCard(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          status.isConnected
                              ? Icons.vpn_lock_rounded
                              : Icons.wifi_off_rounded,
                          color: badgeFg,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              status.hostName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              status.isConnected
                                  ? '${status.endpointLabel} · ${status.latencyMs}ms'
                                  : status.endpointLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.monoStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          status.connectionLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: badgeFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 14),
                  _HostProfileSelector(
                    profiles: ref.watch(bridgeProfilesProvider),
                    onSelect: _switchProfile,
                    onAdd: _addProfile,
                    onRename: _renameProfile,
                    onDelete: _deleteProfile,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _FieldLabel('Alamat Host (Tailscale / IP)'),
                            TextFormField(
                              controller: _addressController,
                              validator: _validateAddress,
                              keyboardType: TextInputType.url,
                              style: AppTheme.monoStyle(fontSize: 12.5),
                              decoration: InputDecoration(
                                hintText: '100.85.100.80',
                                filled: true,
                                fillColor: AppColors.adaptiveInputFill(context),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide(
                                    color: AppColors.adaptiveBorder(context),
                                  ),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _FieldLabel('Port'),
                            TextFormField(
                              controller: _portController,
                              validator: _validatePort,
                              keyboardType: TextInputType.number,
                              style: AppTheme.monoStyle(fontSize: 12.5),
                              decoration: InputDecoration(
                                hintText: '8787',
                                filled: true,
                                fillColor: AppColors.adaptiveInputFill(context),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide(
                                    color: AppColors.adaptiveBorder(context),
                                  ),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const _FieldLabel(
                    'Bridge Token (samakan dengan .env Server)',
                  ),
                  TextField(
                    controller: _bridgeTokenController,
                    obscureText: true,
                    style: AppTheme.monoStyle(fontSize: 12),
                    onChanged: (v) => ref
                        .read(bridgeConfigProvider.notifier)
                        .update(token: v.trim()),
                    decoration: InputDecoration(
                      hintText: 'Masukkan BRIDGE_TOKEN...',
                      filled: true,
                      fillColor: AppColors.adaptiveInputFill(context),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: AppColors.adaptiveBorder(context),
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile.adaptive(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Aktifkan Remote Bridge (Server)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      ref.watch(bridgeConfigProvider).isActive
                          ? 'Chat & Git Diff tersambung ke Server Host'
                          : 'Nonaktif (pakai OpenRouter langsung / Mock)',
                      style: const TextStyle(fontSize: 11.2),
                    ),
                    value: ref.watch(bridgeConfigProvider).enabled,
                    activeTrackColor: AppColors.primary,
                    onChanged: (v) => ref
                        .read(bridgeConfigProvider.notifier)
                        .update(
                          hostAddress: _addressController.text.trim(),
                          hostPort:
                              int.tryParse(_portController.text.trim()) ?? 8787,
                          token: _bridgeTokenController.text.trim(),
                          enabled: v,
                        ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed:
                              status.connectionState ==
                                  HostConnectionState.connecting
                              ? null
                              : _testConnection,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            visualDensity: VisualDensity.standard,
                            minimumSize: const Size(0, 50),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(
                            Icons.network_check_rounded,
                            size: 18,
                          ),
                          label: Text(
                            status.connectionState ==
                                    HostConnectionState.connecting
                                ? 'Menyambung…'
                                : 'Tes koneksi',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed:
                            status.connectionState ==
                                HostConnectionState.disconnected
                            ? null
                            : () => ref
                                  .read(workspaceOverviewProvider.notifier)
                                  .simulateDisconnect(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.diffDelText,
                          visualDensity: VisualDensity.standard,
                          minimumSize: const Size(0, 50),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                          side: BorderSide(
                            color: AppColors.diffDelText.withValues(
                              alpha: 0.35,
                            ),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('Putuskan'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  _HostMetaRow(label: 'Repository', value: status.repoFullName),
                  const SizedBox(height: 8),
                  _HostMetaRow(label: 'Active Branch', value: status.branch),
                  const SizedBox(height: 8),
                  const _HostMetaRow(
                    label: 'Transport',
                    value: 'Tailscale Private Mesh',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const _AiGatewayCard(),
          const SizedBox(height: 14),
          const _PersonaMemoryCard(),
          const SizedBox(height: 14),
          GlassCard(
            blur: false,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: SwitchListTile.adaptive(
              dense: true,
              contentPadding: EdgeInsets.zero,
              secondary: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.tintPurpleBg,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  ref.watch(darkModeProvider)
                      ? Icons.dark_mode_rounded
                      : Icons.light_mode_rounded,
                  color: AppColors.tintPurpleFg,
                  size: 20,
                ),
              ),
              title: const Text(
                'Midnight Glass (Dark Mode)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                ref.watch(darkModeProvider)
                    ? 'Tema gelap aktif untuk coding malam'
                    : 'Tema Ethereal Pastel terang aktif',
                style: const TextStyle(fontSize: 11.5),
              ),
              value: ref.watch(darkModeProvider),
              activeTrackColor: AppColors.primary,
              onChanged: (v) =>
                  ref.read(darkModeProvider.notifier).setDarkMode(v),
            ),
          ),
          const SizedBox(height: 14),
          const _ReduceMotionCard(),
          const SizedBox(height: 14),
          GlassCard(
            blur: false,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            onTap: () => Navigator.of(context).push(
              EtherealPageRoute<void>(
                builder: (_) => const TokenUsagePage(heroOrigin: 'host'),
              ),
            ),
            child: Row(
              children: [
                SharedElement(
                  tag: HeroTags.tokenUsageIcon('host'),
                  flightShuttleBuilder: SharedElementShuttles.crossFade,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.tintBlueBg,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.data_usage_rounded,
                      color: AppColors.tintBlueFg,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Konsumsi Token AI',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Hari ini: ${formatTokenCount(ref.watch(tokenUsageProvider).todayTotalTokens)} / ${formatTokenCount(ref.watch(tokenUsageProvider).dailyBudget)} (${ref.watch(tokenUsageProvider).budgetPercent}%)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GlassCard(
            blur: false,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            onTap: () => Navigator.of(
              context,
            ).push(EtherealPageRoute<void>(builder: (_) => const LogsPage())),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.terminal_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Terminal Logs',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.adaptiveTextPrimary(context),
                        ),
                      ),
                      Text(
                        '${ref.watch(agentChatProvider).logs.length} event eksekusi & tool-call server',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.adaptiveTextSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GlassCard(
            blur: false,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            onTap: () => Navigator.of(context).push(
              EtherealPageRoute<void>(builder: (_) => const AvatarDebugPage()),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.tintPurpleBg,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.face_retouching_natural_rounded,
                    color: AppColors.tintPurpleFg,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Preview Avatar Wynn',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.adaptiveTextPrimary(context),
                        ),
                      ),
                      Text(
                        'Galeri 9 mood, slider ekspresi & reaksi Wynn',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.adaptiveTextSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            blur: false,
            child: Theme(
              data: Theme.of(context)
                  .copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                childrenPadding: const EdgeInsets.only(bottom: 8),
                initiallyExpanded: false,
                title: Text(
                  'Info developer',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.adaptiveTextPrimary(context),
                  ),
                ),
                subtitle: Text(
                  'Daftar endpoint Server Bridge',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.adaptiveTextSecondary(context),
                  ),
                ),
                children: const [
                  _EndpointRow(
                    method: 'POST',
                    path: '/prompt',
                    desc: 'SSE real-time stream',
                  ),
                  _EndpointRow(
                    method: 'GET',
                    path: '/system/stats',
                    desc: 'CPU, RAM, Disk & Uptime',
                  ),
                  _EndpointRow(
                    method: 'GET',
                    path: '/repos',
                    desc: 'List & switch project server',
                  ),
                  _EndpointRow(
                    method: 'GET',
                    path: '/git/diff',
                    desc: 'Unified diff hunks',
                  ),
                  _EndpointRow(
                    method: 'POST',
                    path: '/git/commit',
                    desc: 'Approve & push',
                  ),
                  _EndpointRow(
                    method: 'POST',
                    path: '/git/reset',
                    desc: 'Discard / rollback',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AiGatewayCard extends ConsumerStatefulWidget {
  const _AiGatewayCard();

  @override
  ConsumerState<_AiGatewayCard> createState() => _AiGatewayCardState();
}

class _AiGatewayCardState extends ConsumerState<_AiGatewayCard> {
  late final TextEditingController _baseUrlController;
  late final TextEditingController _apiKeyController;
  bool _obscureKey = true;
  bool _testing = false;
  GatewayTestResult? _lastTest;

  @override
  void initState() {
    super.initState();
    final cfg = ref.read(aiGatewayProvider);
    _baseUrlController = TextEditingController(text: cfg.baseUrl);
    _apiKeyController = TextEditingController(text: cfg.apiKey);
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  void _saveConfig() {
    ref
        .read(aiGatewayProvider.notifier)
        .updateConfig(
          baseUrl: _baseUrlController.text.trim(),
          apiKey: _apiKeyController.text.trim(),
        );
  }

  Future<void> _saveAndTest() async {
    _saveConfig();
    setState(() => _testing = true);
    final res = await ref.read(aiGatewayProvider.notifier).testConnection();
    if (!mounted) return;
    setState(() {
      _testing = false;
      _lastTest = res;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _applyPreset(String url) {
    _baseUrlController.text = url;
    ref.read(aiGatewayProvider.notifier).applyGatewayPreset(url);
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(aiGatewayProvider);
    final badgeBg = cfg.isConfigured
        ? AppColors.tintGreenBg
        : AppColors.tintAmberBg;
    final badgeFg = cfg.isConfigured
        ? AppColors.tintGreenFg
        : AppColors.tintAmberFg;

    return GlassCard(
      blur: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.tintPurpleBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.hub_rounded,
                  color: AppColors.tintPurpleFg,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AI Gateway (OpenRouter)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      'Multi-model & Multi-agent streaming',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  cfg.isConfigured ? 'Live AI' : 'Mock Mode',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: badgeFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ActionChip(
                label: Text(
                  'OpenRouter',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.adaptiveTextPrimary(context),
                  ),
                ),
                backgroundColor: AppColors.adaptiveChipSelectedBg(context),
                onPressed: () => _applyPreset(kDefaultOpenRouterBaseUrl),
              ),
              ActionChip(
                label: Text(
                  'Gemini Compat',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.adaptiveTextPrimary(context),
                  ),
                ),
                backgroundColor: AppColors.adaptiveChipBg(context),
                onPressed: () => _applyPreset(
                  'https://generativelanguage.googleapis.com/v1beta/openai',
                ),
              ),
              ActionChip(
                label: Text(
                  'Server Lokal',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.adaptiveTextPrimary(context),
                  ),
                ),
                backgroundColor: AppColors.adaptiveChipBg(context),
                onPressed: () => _applyPreset('http://100.85.100.80:11434/v1'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _FieldLabel('Gateway Base URL'),
          TextField(
            controller: _baseUrlController,
            keyboardType: TextInputType.url,
            style: AppTheme.monoStyle(fontSize: 12),
            onChanged: (_) => _saveConfig(),
            decoration: InputDecoration(
              hintText: kDefaultOpenRouterBaseUrl,
              filled: true,
              fillColor: AppColors.adaptiveInputFill(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: AppColors.adaptiveBorder(context),
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 11,
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _FieldLabel('API Key (sk-or-v1-...)'),
          TextField(
            controller: _apiKeyController,
            obscureText: _obscureKey,
            style: AppTheme.monoStyle(fontSize: 12),
            onChanged: (_) => _saveConfig(),
            decoration: InputDecoration(
              hintText: 'Kosongkan untuk tetap di Mock Mode',
              filled: true,
              fillColor: AppColors.adaptiveInputFill(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: AppColors.adaptiveBorder(context),
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 11,
              ),
              suffixIcon: IconButton(
                tooltip: _obscureKey ? 'Tampilkan API Key' : 'Sembunyikan',
                icon: Icon(
                  _obscureKey
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded,
                  size: 19,
                ),
                onPressed: () => setState(() => _obscureKey = !_obscureKey),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Aktifkan AI Gateway Live',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              cfg.isConfigured
                  ? 'Prompt dikirim langsung ke OpenRouter SSE'
                  : 'Isi API Key untuk beralih dari mock ke AI sungguhan',
              style: const TextStyle(fontSize: 11.2),
            ),
            value: cfg.useLiveGateway,
            activeTrackColor: AppColors.primary,
            onChanged: (v) => ref
                .read(aiGatewayProvider.notifier)
                .updateConfig(useLiveGateway: v),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _testing ? null : _saveAndTest,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                visualDensity: VisualDensity.standard,
                minimumSize: const Size(0, 50),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.bolt_rounded, size: 18),
              label: Text(
                _testing ? 'Mengetes AI Gateway…' : 'Simpan & Tes AI Gateway',
              ),
            ),
          ),
          if (_lastTest != null) ...[
            const SizedBox(height: 8),
            Text(
              _lastTest!.message,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: _lastTest!.ok
                    ? AppColors.tintGreenFg
                    : AppColors.diffDelText,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PersonaMemoryCard extends ConsumerStatefulWidget {
  const _PersonaMemoryCard();

  @override
  ConsumerState<_PersonaMemoryCard> createState() => _PersonaMemoryCardState();
}

class _PersonaMemoryCardState extends ConsumerState<_PersonaMemoryCard> {
  late final TextEditingController _memoryController;

  @override
  void initState() {
    super.initState();
    _memoryController = TextEditingController(
      text: ref.read(personaMemoryProvider),
    );
  }

  @override
  void dispose() {
    _memoryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      blur: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.tintPurpleBg,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.tintPurpleFg,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Memori & Gaya Bicara Wynn',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      'Natural, santai ("aku–kamu") & ingat profil kamu',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _FieldLabel('Catatan yang diingat Wynn lintas sesi'),
          TextField(
            controller: _memoryController,
            minLines: 2,
            maxLines: 4,
            style: const TextStyle(fontSize: 12.5, height: 1.4),
            decoration: InputDecoration(
              hintText: 'Contoh: Panggil aku Wayan, suka penjelasan santai...',
              filled: true,
              fillColor: AppColors.adaptiveInputFill(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: AppColors.adaptiveBorder(context),
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 11,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    ref
                        .read(personaMemoryProvider.notifier)
                        .updateMemory(_memoryController.text);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Memori personal Wynn tersimpan'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    visualDensity: VisualDensity.standard,
                    minimumSize: const Size(0, 50),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.save_rounded, size: 17),
                  label: const Text('Simpan Memori'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () {
                  ref.read(personaMemoryProvider.notifier).resetToDefault();
                  _memoryController.text = ref.read(personaMemoryProvider);
                },
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.standard,
                  minimumSize: const Size(0, 50),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Reset'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Saved bridge hosts as one grouped, full-width list: tap a row to switch,
/// "Tambah" in the header to add, and each row's menu to rename or delete.
class _HostProfileSelector extends StatelessWidget {
  const _HostProfileSelector({
    required this.profiles,
    required this.onSelect,
    required this.onAdd,
    required this.onRename,
    required this.onDelete,
  });

  final BridgeProfilesState profiles;
  final ValueChanged<String> onSelect;
  final VoidCallback onAdd;
  final ValueChanged<BridgeHostProfile> onRename;
  final ValueChanged<BridgeHostProfile> onDelete;

  @override
  Widget build(BuildContext context) {
    final canDelete = profiles.profiles.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                'Host Tersimpan',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.adaptiveTextSecondary(context),
                ),
              ),
            ),
            BouncyTap(
              onTap: onAdd,
              semanticLabel: 'Tambah host',
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
                decoration: BoxDecoration(
                  color: AppColors.adaptiveChipSelectedBg(context),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 16, color: AppColors.primary),
                    SizedBox(width: 3),
                    Text(
                      'Tambah',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.adaptiveInputFill(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.adaptiveBorder(context)),
          ),
          // Layout + exit animation: host baru membuka ruang lalu muncul,
          // host yang dihapus bergeser keluar lalu barisnya menutup.
          child: AnimatedPresenceList(
            children: [
              for (final (i, profile) in profiles.profiles.indexed)
                Column(
                  key: ValueKey(profile.id),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 60,
                        color: AppColors.adaptiveBorder(context)
                            .withValues(alpha: 0.5),
                      ),
                    _HostRow(
                      profile: profile,
                      isActive: profile.id == profiles.activeId,
                      canDelete: canDelete,
                      onTap: () => onSelect(profile.id),
                      onRename: () => onRename(profile),
                      onDelete: () => onDelete(profile),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HostRow extends StatelessWidget {
  const _HostRow({
    required this.profile,
    required this.isActive,
    required this.canDelete,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  final BridgeHostProfile profile;
  final bool isActive;
  final bool canDelete;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colorDuration = Motion.fadeDuration(context, MotionDurations.medium);
    return AnimatedContainer(
      duration: colorDuration,
      curve: MotionCurves.inOut,
      color: isActive
          ? AppColors.adaptiveChipSelectedBg(context)
          : Colors.transparent,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: colorDuration,
                  curve: MotionCurves.inOut,
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: isActive ? null : AppColors.tintBlueBg,
                    gradient: isActive ? AppColors.primaryGradient : null,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    Icons.dns_rounded,
                    size: 18,
                    color: isActive ? Colors.white : AppColors.tintBlueFg,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.adaptiveTextPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        profile.endpointLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.monoStyle(
                          fontSize: 11,
                          color: AppColors.adaptiveTextSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                // Spring: label "Aktif" muncul memantul di host baru dan
                // menyusut keluar dari host lama.
                AnimatedVisibility(
                  visible: isActive,
                  axis: Axis.horizontal,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Text(
                      'Aktif',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Opsi ${profile.name}',
                  icon: Icon(
                    Icons.more_vert_rounded,
                    size: 18,
                    color: AppColors.adaptiveTextSecondary(context),
                  ),
                  color: AppColors.isDark(context)
                      ? const Color(0xFF1E233E)
                      : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: AppColors.adaptiveBorder(context)),
                  ),
                  onSelected: (value) {
                    if (value == 'rename') onRename();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (_) => [
                    _menuItem(
                      context,
                      value: 'rename',
                      icon: Icons.edit_rounded,
                      label: 'Ganti nama',
                    ),
                    _menuItem(
                      context,
                      value: 'delete',
                      icon: Icons.delete_outline_rounded,
                      label: canDelete
                          ? 'Hapus host'
                          : 'Hapus (minimal 1 host)',
                      destructive: true,
                      enabled: canDelete,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _menuItem(
    BuildContext context, {
    required String value,
    required IconData icon,
    required String label,
    bool destructive = false,
    bool enabled = true,
  }) {
    final color = !enabled
        ? AppColors.textMuted
        : destructive
        ? AppColors.diffDelText
        : AppColors.adaptiveTextPrimary(context);
    return PopupMenuItem<String>(
      value: value,
      enabled: enabled,
      height: 42,
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _NewHostResult {
  const _NewHostResult({
    required this.name,
    required this.address,
    required this.port,
    required this.token,
  });

  final String name;
  final String address;
  final int port;
  final String token;
}

class _AddHostDialog extends StatefulWidget {
  const _AddHostDialog({
    required this.validateAddress,
    required this.validatePort,
  });

  final FormFieldValidator<String> validateAddress;
  final FormFieldValidator<String> validatePort;

  @override
  State<_AddHostDialog> createState() => _AddHostDialogState();
}

class _AddHostDialogState extends State<_AddHostDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _port = TextEditingController(text: '8787');
  final _token = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _port.dispose();
    _token.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      _NewHostResult(
        name: _name.text.trim(),
        address: _address.text.trim(),
        port: int.parse(_port.text.trim()),
        token: _token.text.trim(),
      ),
    );
  }

  InputDecoration _decoration(
    BuildContext context, {
    required String label,
    String? hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: AppColors.adaptiveInputFill(context),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.adaptiveBorder(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.adaptiveBorder(context)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text('Tambah host'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                decoration: _decoration(
                  context,
                  label: 'Nama',
                  hint: 'mis. VPS',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _address,
                validator: widget.validateAddress,
                keyboardType: TextInputType.url,
                style: AppTheme.monoStyle(fontSize: 13),
                decoration: _decoration(
                  context,
                  label: 'Alamat (Tailscale / IP)',
                  hint: '100.x.y.z',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _port,
                validator: widget.validatePort,
                keyboardType: TextInputType.number,
                style: AppTheme.monoStyle(fontSize: 13),
                decoration: _decoration(context, label: 'Port'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _token,
                obscureText: true,
                style: AppTheme.monoStyle(fontSize: 13),
                onFieldSubmitted: (_) => _submit(),
                decoration: _decoration(
                  context,
                  label: 'Bridge Token',
                  hint: 'BRIDGE_TOKEN di .env server',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Tambah')),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 6),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: AppColors.adaptiveTextSecondary(context),
        ),
      ),
    );
  }
}

class _HostMetaRow extends StatelessWidget {
  const _HostMetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.adaptiveTextPrimary(context),
            ),
          ),
        ),
      ],
    );
  }
}

class _EndpointRow extends StatelessWidget {
  const _EndpointRow({
    required this.method,
    required this.path,
    required this.desc,
  });

  final String method;
  final String path;
  final String desc;

  @override
  Widget build(BuildContext context) {
    final isPost = method == 'POST';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 48,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(
              color: isPost ? AppColors.primarySoft : AppColors.tintBlueBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              method,
              style: AppTheme.monoStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: isPost ? AppColors.primaryDark : AppColors.tintBlueFg,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            path,
            style: AppTheme.monoStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              desc,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontSize: 11.2),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Kurangi animasi": menggabungkan pilihan pengguna dengan setelan
/// aksesibilitas OS. Bila OS sudah meminta, saklarnya terkunci aktif.
class _ReduceMotionCard extends ConsumerWidget {
  const _ReduceMotionCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userReduced = ref.watch(reduceMotionProvider);
    final systemReduced =
        MotionPreferences.maybeOf(context)?.systemReduced ?? false;
    final reduced = userReduced || systemReduced;

    return GlassCard(
      blur: false,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: SwitchListTile.adaptive(
        dense: true,
        contentPadding: EdgeInsets.zero,
        secondary: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.tintTealBg,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(
            reduced ? Icons.motion_photos_off_rounded : Icons.animation_rounded,
            color: AppColors.tintTealFg,
            size: 20,
          ),
        ),
        title: const Text(
          'Kurangi animasi',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          systemReduced
              ? 'Diatur oleh setelan aksesibilitas perangkat'
              : reduced
              ? 'Gerak, pegas & gulungan angka dimatikan; hanya fade singkat'
              : 'Animasi pegas, morph & transisi penuh aktif',
          style: const TextStyle(fontSize: 11.5),
        ),
        value: reduced,
        activeTrackColor: AppColors.primary,
        onChanged: systemReduced
            ? null
            : (v) => ref.read(reduceMotionProvider.notifier).setReduceMotion(v),
      ),
    );
  }
}

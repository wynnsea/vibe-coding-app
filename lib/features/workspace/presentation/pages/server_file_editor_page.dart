import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/animation/morph.dart';
import '../../../../core/network/wynn_bridge_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/ethereal_background.dart';
import '../../../../core/widgets/glass_surface.dart';
import '../../../git_diff/presentation/providers/git_diff_provider.dart';

/// Full-screen text editor for one file on the bridge host. Saves with
/// `POST /files/write`; Ctrl+S also saves when a hardware keyboard is attached.
class ServerFileEditorPage extends ConsumerStatefulWidget {
  const ServerFileEditorPage({
    super.key,
    required this.path,
    required this.initialContent,
  });

  final String path;
  final String initialContent;

  @override
  ConsumerState<ServerFileEditorPage> createState() =>
      _ServerFileEditorPageState();
}

class _ServerFileEditorPageState extends ConsumerState<ServerFileEditorPage> {
  late final TextEditingController _controller;
  late final bool _usesCrlf;
  late String _savedText;
  MorphButtonStatus _saveStatus = MorphButtonStatus.idle;
  Timer? _statusTimer;

  bool get _saving => _saveStatus == MorphButtonStatus.loading;

  /// Menampilkan hasil simpan (centang / silang) sebentar di tombol yang
  /// ber-morph, lalu kembali ke bentuk pill.
  void _flashStatus(MorphButtonStatus status, Duration hold) {
    _statusTimer?.cancel();
    setState(() => _saveStatus = status);
    _statusTimer = Timer(hold, () {
      if (mounted) setState(() => _saveStatus = MorphButtonStatus.idle);
    });
  }

  @override
  void initState() {
    super.initState();
    // Edit with \n only and restore Windows line endings on save, so saving
    // an untouched CRLF file does not turn every line into a diff.
    _usesCrlf = widget.initialContent.contains('\r\n');
    _savedText = widget.initialContent.replaceAll('\r\n', '\n');
    _controller = TextEditingController(text: _savedText);
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  bool get _isDirty => _controller.text != _savedText;

  Future<void> _save() async {
    if (_saving || !_isDirty) return;
    _statusTimer?.cancel();
    setState(() => _saveStatus = MorphButtonStatus.loading);
    final text = _controller.text;
    final payload = _usesCrlf ? text.replaceAll('\n', '\r\n') : text;
    try {
      await WynnBridgeClient().writeFile(
        ref.read(bridgeConfigProvider),
        path: widget.path,
        content: payload,
      );
      if (!mounted) return;
      _savedText = text;
      _flashStatus(
        MorphButtonStatus.success,
        const Duration(milliseconds: 1100),
      );
      unawaited(ref.read(gitDiffProvider.notifier).refresh());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tersimpan: ${widget.path}'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _flashStatus(
        MorphButtonStatus.failure,
        const Duration(milliseconds: 1400),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gagal menyimpan: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  Future<bool> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Buang perubahan?'),
        content: const Text(
          'Perubahan yang belum disimpan akan hilang.',
          style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Lanjut edit'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.diffDelText,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Buang'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  Future<void> _close() async {
    if (_isDirty && !await _confirmDiscard()) return;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fileName = widget.path.split('/').last;

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _controller,
      builder: (context, _, _) {
        final dirty = _isDirty;
        return PopScope(
          canPop: !dirty,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _close();
          },
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.keyS, control: true):
                  _save,
              const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _save,
            },
            child: Scaffold(
              body: EtherealBackground(
                child: SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                        child: Row(
                          children: [
                            GlassCircleButton(
                              icon: Icons.chevron_left_rounded,
                              tooltip: 'Kembali',
                              onTap: _close,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    dirty ? '$fileName •' : fileName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  Text(
                                    widget.path,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.monoStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Morph: pill "Simpan" → lingkaran loading →
                            // centang/silang → kembali ke pill.
                            MorphButton(
                              label: dirty ? 'Simpan' : 'Tersimpan',
                              icon: dirty
                                  ? Icons.save_rounded
                                  : Icons.cloud_done_rounded,
                              status: _saveStatus,
                              onPressed: dirty ? _save : null,
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF15192E)
                                : Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.adaptiveBorder(context),
                            ),
                          ),
                          child: TextField(
                            controller: _controller,
                            expands: true,
                            maxLines: null,
                            keyboardType: TextInputType.multiline,
                            textAlignVertical: TextAlignVertical.top,
                            autocorrect: false,
                            enableSuggestions: false,
                            smartDashesType: SmartDashesType.disabled,
                            smartQuotesType: SmartQuotesType.disabled,
                            style: AppTheme.monoStyle(
                              fontSize: 12.5,
                              height: 1.45,
                              color: isDark
                                  ? const Color(0xFFE9ECFF)
                                  : AppColors.textPrimary,
                            ),
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.all(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

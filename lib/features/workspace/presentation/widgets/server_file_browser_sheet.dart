import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/wynn_bridge_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/glass_surface.dart';
import '../../../git_diff/presentation/providers/git_diff_provider.dart';
import '../pages/server_file_editor_page.dart';

/// Opens the server file manager: browse, view, create, edit, rename and
/// delete files in the active repository on the bridge host.
Future<void> showServerFileBrowserSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _ServerFileBrowserSheet(),
  );
}

class _ServerFileBrowserSheet extends ConsumerStatefulWidget {
  const _ServerFileBrowserSheet();

  @override
  ConsumerState<_ServerFileBrowserSheet> createState() =>
      _ServerFileBrowserSheetState();
}

class _ServerFileBrowserSheetState
    extends ConsumerState<_ServerFileBrowserSheet> {
  String _currentDir = '.';
  List<ServerFileEntry> _entries = const [];
  ServerFileContent? _openedFile;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDir('.'));
  }

  Future<void> _loadDir(String dir) async {
    final cfg = ref.read(bridgeConfigProvider);
    if (!cfg.isActive) {
      setState(() {
        _error =
            'Aktifkan Remote Bridge di tab Host untuk melihat file server.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _openedFile = null;
    });
    try {
      final list = await WynnBridgeClient().fetchFiles(cfg, dir: dir);
      if (!mounted) return;
      setState(() {
        _currentDir = dir;
        _entries = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _openFile(ServerFileEntry entry) async {
    if (entry.isDir) {
      await _loadDir(entry.path);
      return;
    }
    await _openPath(entry.path);
  }

  Future<void> _openPath(String path) async {
    final cfg = ref.read(bridgeConfigProvider);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final content = await WynnBridgeClient().readFile(cfg, path);
      if (!mounted) return;
      setState(() {
        _openedFile = content;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  String _joinPath(String name) {
    final clean = name.trim().replaceAll(RegExp(r'^/+'), '');
    return _currentDir == '.' || _currentDir.isEmpty
        ? clean
        : '$_currentDir/$clean';
  }

  String _parentOf(String path) {
    final idx = path.lastIndexOf('/');
    return idx <= 0 ? '' : path.substring(0, idx + 1);
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
    );
  }

  String _errorText(Object e) => e.toString().replaceFirst('Exception: ', '');

  /// Runs a file-system change on the bridge, then reloads the folder and the
  /// git diff so the Diff tab shows the change.
  Future<bool> _mutate(
    Future<void> Function(BridgeConfig cfg) action,
    String successMessage,
  ) async {
    try {
      await action(ref.read(bridgeConfigProvider));
    } catch (e) {
      _showMessage(_errorText(e));
      return false;
    }
    unawaited(ref.read(gitDiffProvider.notifier).refresh());
    _showMessage(successMessage);
    return true;
  }

  Future<void> _createEntry({required bool isDir}) async {
    final name = await _askName(
      title: isDir ? 'Folder baru' : 'File baru',
      hint: isDir ? 'nama_folder' : 'nama_file.dart (boleh sub/folder/file)',
      confirmLabel: 'Buat',
    );
    if (name == null) return;
    final path = _joinPath(name);
    final ok = await _mutate(
      (cfg) => isDir
          ? WynnBridgeClient().createDirectory(cfg, path)
          : WynnBridgeClient().writeFile(
              cfg,
              path: path,
              content: '',
              createOnly: true,
            ),
      isDir ? 'Folder dibuat: $path' : 'File dibuat: $path',
    );
    if (!ok) return;
    await _loadDir(_currentDir);
    if (!isDir) await _editFile(path, '');
  }

  Future<void> _renameEntry(ServerFileEntry entry) async {
    final name = await _askName(
      title: 'Ganti nama',
      hint: 'nama baru',
      initial: entry.name,
      confirmLabel: 'Simpan',
    );
    if (name == null || name == entry.name) return;
    final target = '${_parentOf(entry.path)}$name';
    final ok = await _mutate(
      (cfg) => WynnBridgeClient().renamePath(cfg, from: entry.path, to: target),
      'Diganti nama jadi $target',
    );
    if (ok) await _loadDir(_currentDir);
  }

  Future<void> _deleteEntry(ServerFileEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(entry.isDir ? 'Hapus folder?' : 'Hapus file?'),
        content: Text(
          entry.isDir
              ? '"${entry.path}" beserta SEMUA isinya akan dihapus dari server.'
              : '"${entry.path}" akan dihapus dari server.',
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
    if (confirmed != true) return;
    final ok = await _mutate(
      (cfg) => WynnBridgeClient().deletePath(
        cfg,
        entry.path,
        recursive: entry.isDir,
      ),
      'Dihapus: ${entry.path}',
    );
    if (ok) await _loadDir(_currentDir);
  }

  Future<void> _editFile(String path, String content) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            ServerFileEditorPage(path: path, initialContent: content),
      ),
    );
    if (!mounted) return;
    await _openPath(path);
  }

  void _editOpenedFile() {
    final file = _openedFile;
    if (file == null) return;
    if (file.truncated) {
      _showMessage(
        'File terlalu besar untuk diedit di HP (lebih dari 120 KB).',
      );
      return;
    }
    _editFile(file.path, file.content);
  }

  /// Asks for a file/folder name. Returns null when cancelled or invalid.
  Future<String?> _askName({
    required String title,
    required String hint,
    required String confirmLabel,
    String initial = '',
  }) async {
    final controller = TextEditingController(text: initial);
    final formKey = GlobalKey<FormState>();
    String? validate(String? v) {
      final value = v?.trim() ?? '';
      if (value.isEmpty) return 'Nama wajib diisi';
      if (value.startsWith('/')) return 'Gunakan path relatif';
      final parts = value.split('/');
      if (parts.any((p) => p == '..' || p == '.' || p.isEmpty)) {
        return 'Path tidak valid';
      }
      if (parts.contains('.git')) return '.git tidak boleh diubah';
      return null;
    }

    final result = await showDialog<String>(
      context: context,
      builder: (dialogCtx) {
        void submit() {
          if (formKey.currentState?.validate() ?? false) {
            Navigator.of(dialogCtx).pop(controller.text.trim());
          }
        }

        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Text(title),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              autofocus: true,
              validator: validate,
              autocorrect: false,
              style: AppTheme.monoStyle(fontSize: 13),
              onFieldSubmitted: (_) => submit(),
              decoration: InputDecoration(
                hintText: hint,
                helperText: 'di ${_currentDir == '.' ? '/' : '$_currentDir/'}',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(onPressed: submit, child: Text(confirmLabel)),
          ],
        );
      },
    );
    controller.dispose();
    return result;
  }

  void _goUp() {
    if (_openedFile != null) {
      setState(() => _openedFile = null);
      return;
    }
    if (_currentDir == '.' || _currentDir.isEmpty) return;
    final parts = _currentDir.split('/')..removeLast();
    _loadDir(parts.isEmpty ? '.' : parts.join('/'));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canGoUp = _openedFile != null || _currentDir != '.';

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF15192E) : const Color(0xFFF7F7FD),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4.5,
                decoration: BoxDecoration(
                  color: AppColors.textMuted.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    if (canGoUp)
                      IconButton(
                        tooltip: 'Kembali',
                        icon: const Icon(Icons.arrow_back_rounded, size: 20),
                        onPressed: _goUp,
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _openedFile != null
                                ? _openedFile!.path.split('/').last
                                : 'File Explorer Server',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            _openedFile?.path ?? _currentDir,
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
                    if (_openedFile != null)
                      IconButton(
                        tooltip: _openedFile!.truncated
                            ? 'File terlalu besar untuk diedit'
                            : 'Edit file',
                        icon: Icon(
                          Icons.edit_rounded,
                          size: 19,
                          color: _openedFile!.truncated
                              ? AppColors.textMuted
                              : AppColors.primary,
                        ),
                        onPressed: _editOpenedFile,
                      ),
                    if (_openedFile == null && _error == null)
                      PopupMenuButton<bool>(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        tooltip: 'Buat baru',
                        icon: const Icon(
                          Icons.add_rounded,
                          size: 22,
                          color: AppColors.primary,
                        ),
                        onSelected: (isDir) => _createEntry(isDir: isDir),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: false,
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.note_add_outlined),
                              title: Text('File baru'),
                            ),
                          ),
                          PopupMenuItem(
                            value: true,
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.create_new_folder_outlined),
                              title: Text('Folder baru'),
                            ),
                          ),
                        ],
                      ),
                    if (_openedFile != null)
                      IconButton(
                        tooltip: 'Salin isi file',
                        icon: const Icon(Icons.copy_rounded, size: 19),
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: _openedFile!.content),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Isi file disalin ke clipboard'),
                            ),
                          );
                        },
                      ),
                    IconButton(
                      tooltip: 'Tutup',
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      )
                    : _openedFile != null
                    ? _CodeContentView(
                        file: _openedFile!,
                        scrollController: scrollController,
                      )
                    : _entries.isEmpty
                    ? Center(
                        child: Text(
                          'Folder kosong',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        itemCount: _entries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = _entries[index];
                          return GlassCard(
                            blur: false,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            borderRadius: 16,
                            onTap: () => _openFile(item),
                            child: Row(
                              children: [
                                Icon(
                                  item.isDir
                                      ? Icons.folder_rounded
                                      : Icons.description_outlined,
                                  size: 20,
                                  color: item.isDir
                                      ? AppColors.primary
                                      : AppColors.textSecondary,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.monoStyle(
                                      fontSize: 12.5,
                                      fontWeight: item.isDir
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color:
                                          Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.color ??
                                          AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                if (!item.isDir)
                                  Text(
                                    _formatBytes(item.size),
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(fontSize: 10.5),
                                  ),
                                SizedBox(
                                  width: 32,
                                  height: 28,
                                  child: PopupMenuButton<String>(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    tooltip: 'Opsi ${item.name}',
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(
                                      Icons.more_vert_rounded,
                                      size: 18,
                                      color: AppColors.textMuted,
                                    ),
                                    onSelected: (action) {
                                      if (action == 'rename') {
                                        _renameEntry(item);
                                      } else if (action == 'delete') {
                                        _deleteEntry(item);
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'rename',
                                        child: Text('Ganti nama / pindah'),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text(
                                          'Hapus',
                                          style: TextStyle(
                                            color: AppColors.diffDelText,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '$bytes B';
  }
}

class _CodeContentView extends StatelessWidget {
  const _CodeContentView({required this.file, required this.scrollController});

  final ServerFileContent file;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    final lines = file.content.replaceAll('\r\n', '\n').split('\n');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? const Color(0xFFE9ECFF) : AppColors.textPrimary;

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
      itemCount: lines.length,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 1.5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 38,
                child: Text(
                  '${index + 1}',
                  textAlign: TextAlign.right,
                  style: AppTheme.monoStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SelectableText(
                  lines[index],
                  style: AppTheme.monoStyle(
                    fontSize: 11.8,
                    color: textColor,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/animation/animation.dart';
import '../../../../core/network/wynn_bridge_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/git_graph_loader.dart';
import '../../../../core/widgets/glass_surface.dart';
import '../../../../core/widgets/motion_widgets.dart';
import '../../../workspace/presentation/providers/workspace_provider.dart';
import '../../domain/entities/diff_entities.dart';
import '../providers/git_diff_provider.dart';
import '../widgets/git_diff_bottom_sheet.dart';

enum _DiffSubTab { changes, history }

/// Dedicated Diff tab with live working-tree diffs, Recent Commits history,
/// and 1-tap Branch Switcher.
class GitDiffPage extends ConsumerStatefulWidget {
  const GitDiffPage({super.key});

  @override
  ConsumerState<GitDiffPage> createState() => _GitDiffPageState();
}

class _GitDiffPageState extends ConsumerState<GitDiffPage> {
  _DiffSubTab _subTab = _DiffSubTab.changes;
  List<GitCommitItem> _commits = const [];
  bool _loadingCommits = false;
  String? _commitsError;

  Future<void> _loadCommits() async {
    final cfg = ref.read(bridgeConfigProvider);
    if (!cfg.isActive) {
      setState(() {
        _commits = const [];
        _commitsError =
            'Aktifkan Server Bridge di tab Host untuk melihat riwayat commit.';
      });
      return;
    }
    setState(() {
      _loadingCommits = true;
      _commitsError = null;
    });
    try {
      final list = await WynnBridgeClient().fetchGitLog(cfg);
      if (!mounted) return;
      setState(() {
        _commits = list;
        _loadingCommits = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _commitsError = e.toString().replaceFirst('Exception: ', '');
        _loadingCommits = false;
      });
    }
  }

  Future<void> _openBranchSwitcher() async {
    final cfg = ref.read(bridgeConfigProvider);
    if (!cfg.isActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Aktifkan Server Bridge di tab Host untuk ganti branch.',
          ),
        ),
      );
      return;
    }
    try {
      final res = await WynnBridgeClient().fetchGitBranches(cfg);
      if (!mounted) return;
      final picked = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (ctx) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF15192E) : const Color(0xFFF7F7FD),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Ganti Branch', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 10),
                ...res.branches.map((b) {
                  final active = b == res.active;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      active
                          ? Icons.radio_button_checked_rounded
                          : Icons.call_split_rounded,
                      color: active
                          ? AppColors.primary
                          : AppColors.textSecondary,
                      size: 20,
                    ),
                    title: Text(
                      b,
                      style: AppTheme.monoStyle(
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color:
                            Theme.of(ctx).textTheme.bodyMedium?.color ??
                            AppColors.textPrimary,
                      ),
                    ),
                    trailing: active
                        ? const Text(
                            'AKTIF',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.tintGreenFg,
                            ),
                          )
                        : null,
                    onTap: () => Navigator.of(ctx).pop(b),
                  );
                }),
              ],
            ),
          );
        },
      );
      if (picked == null || picked == res.active || !mounted) return;
      await WynnBridgeClient().checkoutBranch(cfg, picked);
      await Future.wait([
        ref.read(workspaceOverviewProvider.notifier).refresh(),
        ref.read(gitDiffProvider.notifier).refresh(),
      ]);
      if (_subTab == _DiffSubTab.history) {
        await _loadCommits();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Berpindah ke branch "$picked"')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final diffState = ref.watch(gitDiffProvider);
    final snapshot = diffState.snapshot;
    final repoConnected =
        ref.watch(bridgeConfigProvider).isActive &&
        ref.watch(workspaceOverviewProvider).hostStatus.isConnected;
    final isHistory = _subTab == _DiffSubTab.history;

    return SafeArea(
      bottom: false,
      child: GitGraphRefreshView(
        mainBranch: snapshot.branch,
        topBranch: 'feat/diff',
        bottomBranch: 'git/log',
        onRefresh: () async {
          await ref.read(gitDiffProvider.notifier).refresh();
          if (isHistory) await _loadCommits();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 116),
          children: [
            FadeSlideEntrance(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Git Diff Review',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          snapshot.repoFullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _BranchPill(
                    branch: snapshot.branch,
                    onTap: _openBranchSwitcher,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 60),
              child: _DiffSegmentedControl(
                selected: _subTab,
                changesCount: snapshot.files.length,
                onChanged: (tab) {
                  if (tab == _subTab) return;
                  setState(() => _subTab = tab);
                  if (tab == _DiffSubTab.history) _loadCommits();
                },
              ),
            ),
            const SizedBox(height: 14),
            AnimatedSwitcher(
              duration: Motion.fadeDuration(context, MotionDurations.medium),
              switchInCurve: MotionCurves.enter,
              switchOutCurve: MotionCurves.exitReversed,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              transitionBuilder: (child, animation) {
                final fromRight = child.key == const ValueKey('tab-history');
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: Motion.isReduced(context)
                          ? Offset.zero
                          : Offset(fromRight ? 0.06 : -0.06, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: isHistory
                  ? KeyedSubtree(
                      key: const ValueKey('tab-history'),
                      child: _buildHistory(context),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('tab-changes'),
                      child: _buildChanges(
                        context,
                        snapshot,
                        repoConnected: repoConnected,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChanges(
    BuildContext context,
    GitDiffSnapshot snapshot, {
    required bool repoConnected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DiffSummaryCard(
          files: snapshot.files.length,
          additions: snapshot.totalAdditions,
          deletions: snapshot.totalDeletions,
          onReview: snapshot.hasChanges
              ? () => showGitDiffBottomSheet(context)
              : null,
        ),
        const SizedBox(height: 16),
        if (!snapshot.hasChanges)
          !repoConnected
              ? _DiffEmptyState(
                  icon: Icons.link_off_rounded,
                  iconColor: AppColors.tintAmberFg,
                  iconBg: AppColors.tintAmberBg,
                  title: 'Hubungkan repo dulu',
                  message:
                      'Pastikan Server Bridge aktif dan host terhubung di '
                      'tab Host, lalu pilih repo untuk melihat perubahan.',
                )
              : _DiffEmptyState(
                  icon: Icons.verified_rounded,
                  iconColor: AppColors.tintGreenFg,
                  iconBg: AppColors.tintGreenBg,
                  title: 'Working tree bersih',
                  message:
                      snapshot.lastActionMessage ??
                      'Kirim prompt baru untuk melihat perubahan diff.',
                  actionLabel: 'Muat ulang',
                  onAction: () => ref.read(gitDiffProvider.notifier).refresh(),
                )
        else ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Text(
              'File berubah',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          StaggerScope(
            interval: const Duration(milliseconds: 45),
            child: AnimatedPresenceList(
              itemSpacing: 10,
              children: [
                for (final (index, file) in snapshot.files.indexed)
                  StaggerItem(
                    key: ValueKey(file.path),
                    index: index,
                    child: _DiffFileListTile(
                      file: file,
                      onTap: () => showGitDiffBottomSheet(
                        context,
                        initialFilePath: file.path,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildHistory(BuildContext context) {
    if (_loadingCommits) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: GitGraphLoader(
          mainBranch: ref.read(gitDiffProvider).snapshot.branch,
          topBranch: 'git/log',
          bottomBranch: 'git/commits',
          caption: 'Memuat riwayat commit...',
        ),
      );
    }
    if (_commitsError != null) {
      return _DiffEmptyState(
        icon: Icons.history_toggle_off_rounded,
        iconColor: AppColors.tintAmberFg,
        iconBg: AppColors.tintAmberBg,
        title: 'Riwayat belum bisa dimuat',
        message: _commitsError!,
        actionLabel: 'Coba lagi',
        onAction: _loadCommits,
      );
    }
    if (_commits.isEmpty) {
      return const _DiffEmptyState(
        icon: Icons.history_rounded,
        iconColor: AppColors.tintPurpleFg,
        iconBg: AppColors.tintPurpleBg,
        title: 'Belum ada commit',
        message: 'Riwayat commit repo aktif akan muncul di sini.',
      );
    }
    return StaggerScope(
      interval: const Duration(milliseconds: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, c) in _commits.indexed)
            StaggerItem(
              index: index,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _CommitTile(commit: c),
              ),
            ),
        ],
      ),
    );
  }
}

class _DiffFileListTile extends StatelessWidget {
  const _DiffFileListTile({required this.file, required this.onTap});

  final DiffFile file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (file.status) {
      DiffFileStatus.added => (AppColors.diffAddBg, AppColors.diffAddText),
      DiffFileStatus.modified => (AppColors.tintAmberBg, AppColors.tintAmberFg),
      DiffFileStatus.deleted => (AppColors.diffDelBg, AppColors.diffDelText),
    };

    return BouncyTap(
      onTap: onTap,
      child: GlassCard(
        padding: const EdgeInsets.all(14),
        borderRadius: 20,
        blur: false,
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Text(
                file.statusSymbol,
                style: AppTheme.monoStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.monoStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    file.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(fontSize: 11.2),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    file.summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.adaptiveTextPrimary(context),
                      fontSize: 11.8,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '+${file.additions}',
                      style: AppTheme.monoStyle(
                        fontSize: 11.2,
                        fontWeight: FontWeight.w700,
                        color: AppColors.diffAddText,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '-${file.deletions}',
                      style: AppTheme.monoStyle(
                        fontSize: 11.2,
                        fontWeight: FontWeight.w700,
                        color: AppColors.diffDelText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Pill branch aktif di header; ketuk untuk membuka pemilih branch.
class _BranchPill extends StatelessWidget {
  const _BranchPill({required this.branch, required this.onTap});

  final String branch;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BouncyTap(
      onTap: onTap,
      semanticLabel: 'Ganti branch, sekarang $branch',
      child: Container(
        constraints: const BoxConstraints(maxWidth: 150, minHeight: 40),
        padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
        decoration: BoxDecoration(
          color: AppColors.adaptiveChipSelectedBg(context),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.18)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.call_split_rounded,
              size: 16,
              color: AppColors.primary,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                branch,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.monoStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.adaptiveTextPrimary(context),
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: AppColors.adaptiveTextSecondary(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kontrol segmen dua tab dengan indikator pill yang meluncur (pegas
/// "cair") di antara "Perubahan" dan "Riwayat Commit".
class _DiffSegmentedControl extends StatelessWidget {
  const _DiffSegmentedControl({
    required this.selected,
    required this.changesCount,
    required this.onChanged,
  });

  final _DiffSubTab selected;
  final int changesCount;
  final ValueChanged<_DiffSubTab> onChanged;

  static const double _height = 46;
  static const double _inset = 4;

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    return Container(
      height: _height,
      decoration: BoxDecoration(
        color: AppColors.adaptiveInputFill(context),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: AppColors.adaptiveBorder(context)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segment = (constraints.maxWidth - _inset * 2) / 2;
          final index = selected.index;
          return Stack(
            children: [
              LiquidIndicator(
                left: _inset + segment * index,
                width: segment,
                top: _inset,
                bottom: _inset,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF3D3070) : Colors.white,
                    borderRadius: BorderRadius.circular(99),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.16),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned.fill(
                child: Row(
                  children: [
                    for (final tab in _DiffSubTab.values)
                      Expanded(
                        child: _SegmentButton(
                          selected: tab == selected,
                          onTap: () => onChanged(tab),
                          label: switch (tab) {
                            _DiffSubTab.changes => 'Perubahan',
                            _DiffSubTab.history => 'Riwayat Commit',
                          },
                          icon: switch (tab) {
                            _DiffSubTab.changes => Icons.difference_rounded,
                            _DiffSubTab.history => Icons.history_rounded,
                          },
                          count: tab == _DiffSubTab.changes
                              ? changesCount
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.selected,
    required this.onTap,
    required this.label,
    required this.icon,
    this.count,
  });

  final bool selected;
  final VoidCallback onTap;
  final String label;
  final IconData icon;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? AppColors.primary
        : AppColors.adaptiveTextSecondary(context);
    final duration = Motion.fadeDuration(context, MotionDurations.short);
    return Semantics(
      button: true,
      selected: selected,
      label: count == null ? label : '$label, $count file',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: duration,
                child: Icon(
                  icon,
                  key: ValueKey(selected),
                  size: 16,
                  color: color,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: AnimatedDefaultTextStyle(
                  duration: duration,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: color,
                  ),
                  // Diperkecil bila sempit, tidak pernah dipotong "…".
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, maxLines: 1, softWrap: false),
                  ),
                ),
              ),
              if (count != null)
                AnimatedVisibility(
                  visible: count! > 0,
                  axis: Axis.horizontal,
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 6),
                    child: AnimatedContainer(
                      duration: duration,
                      constraints: const BoxConstraints(minWidth: 22),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.primary
                            : AppColors.adaptiveChipBg(context),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: RollingNumber(
                          value: count!,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: selected
                                ? Colors.white
                                : AppColors.adaptiveTextSecondary(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ringkasan diff: tiga tile statistik (file, baris ditambah, baris dihapus)
/// dan tombol Review yang muncul hanya saat ada perubahan.
class _DiffSummaryCard extends StatelessWidget {
  const _DiffSummaryCard({
    required this.files,
    required this.additions,
    required this.deletions,
    required this.onReview,
  });

  final int files;
  final int additions;
  final int deletions;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(12),
      borderRadius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: 'File',
                  value: files,
                  color: AppColors.tintPurpleFg,
                  bg: AppColors.tintPurpleBg,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatTile(
                  label: 'Ditambah',
                  value: additions,
                  prefix: additions > 0 ? '+' : '',
                  color: AppColors.tintGreenFg,
                  bg: AppColors.tintGreenBg,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatTile(
                  label: 'Dihapus',
                  value: deletions,
                  prefix: deletions > 0 ? '−' : '',
                  color: AppColors.diffDelText,
                  bg: AppColors.diffDelBg,
                ),
              ),
            ],
          ),
          AnimatedVisibility(
            visible: onReview != null,
            axis: Axis.vertical,
            alignment: Alignment.topCenter,
            minScale: 0.9,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: FilledButton.icon(
                onPressed: onReview,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  visualDensity: VisualDensity.standard,
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.rate_review_rounded, size: 18),
                label: const Text('Review perubahan'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
    this.prefix = '',
  });

  final String label;
  final int value;
  final String prefix;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: isDark ? color.withValues(alpha: 0.14) : bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Label penuh tanpa ikon agar muat di tile sempit; bila tetap
          // kurang, teks diperkecil, tidak dipotong "…".
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 4),
          RollingNumber(
            value: value,
            prefix: prefix,
            rollOnFirstBuild: true,
            style: AppTheme.monoStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Keadaan kosong yang seragam untuk tab Perubahan dan Riwayat Commit.
class _DiffEmptyState extends StatelessWidget {
  const _DiffEmptyState({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(icon, size: 28, color: iconColor),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.4),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            BouncyTap(
              onTap: onAction,
              semanticLabel: actionLabel,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.adaptiveChipSelectedBg(context),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.refresh_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      actionLabel!,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CommitTile extends StatelessWidget {
  const _CommitTile({required this.commit});

  final GitCommitItem commit;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      blur: false,
      padding: const EdgeInsets.all(13),
      borderRadius: 18,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.adaptiveChipSelectedBg(context),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              commit.hash,
              style: AppTheme.monoStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  commit.subject,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: 13.5),
                ),
                const SizedBox(height: 3),
                Text(
                  '${commit.author} · ${commit.relativeTime}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

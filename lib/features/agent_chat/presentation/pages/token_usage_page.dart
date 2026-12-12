import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/animation/animation.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/ethereal_background.dart';
import '../../../../core/widgets/glass_surface.dart';
import '../../../../core/widgets/motion_widgets.dart';
import '../../domain/entities/token_usage_entities.dart';
import '../providers/token_usage_provider.dart';
import '../widgets/rolling_token_count.dart';

/// Full-screen AI Token Consumption & Daily Budget Manager.
class TokenUsagePage extends ConsumerWidget {
  const TokenUsagePage({super.key, this.heroOrigin});

  /// Asal navigasi untuk shared element ikon token (lihat
  /// [HeroTags.tokenUsageIcon]); `null` = tanpa shared element.
  final String? heroOrigin;

  static const _budgetPresets = <int>[50000, 100000, 250000, 500000, 1000000];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(tokenUsageProvider);
    final notifier = ref.read(tokenUsageProvider.notifier);
    final byModel = usage.todayByModel.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final recent = usage.records.take(15).toList();
    final barColor = usage.isNearLimit
        ? AppColors.diffDelText
        : AppColors.primary;

    return Scaffold(
      body: EtherealBackground(
        child: SafeArea(
          child: StaggerScope(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                StaggerItem(
                  index: 0,
                  child: Row(
                    children: [
                      GlassCircleButton(
                        icon: Icons.chevron_left_rounded,
                        tooltip: 'Kembali',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Konsumsi Token AI',
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Pantau & atur batas penggunaan token harian',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Daily budget overview card
                StaggerItem(
                  index: 1,
                  child: GlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _heroIcon(
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: usage.isNearLimit
                                      ? AppColors.diffDelBg
                                      : AppColors.primarySoft,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(
                                  Icons.data_usage_rounded,
                                  color: barColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Pemakaian Hari Ini',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  Text(
                                    '${usage.todayRequestCount} request · Total semua: ${formatTokenCount(usage.allTimeTotalTokens)}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: usage.isNearLimit
                                    ? AppColors.diffDelBg
                                    : AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: RollingNumber(
                                value: usage.budgetPercent,
                                suffix: '%',
                                rollOnFirstBuild: true,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: barColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Flexible(
                              child: RollingTokenCount(
                                count: usage.todayTotalTokens,
                                suffix: ' token',
                                rollOnFirstBuild: true,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Target: ${formatTokenCount(usage.dailyBudget)} / hari',
                                textAlign: TextAlign.end,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: SpringBuilder(
                            from: 0,
                            value: usage.budgetProgress,
                            spring: MotionSprings.smooth,
                            builder: (context, progress, _) =>
                                LinearProgressIndicator(
                                  value: progress.clamp(0.0, 1.0),
                                  minHeight: 9,
                                  backgroundColor: AppColors.primarySoft,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    barColor,
                                  ),
                                ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _TokenPillStat(
                                label: 'Prompt (Input)',
                                count: usage.todayPromptTokens,
                                color: AppColors.tintBlueFg,
                                bg: AppColors.tintBlueBg,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _TokenPillStat(
                                label: 'Completion (Output)',
                                count: usage.todayCompletionTokens,
                                color: AppColors.tintPurpleFg,
                                bg: AppColors.tintPurpleBg,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // Daily budget selector
                StaggerItem(
                  index: 2,
                  child: GlassCard(
                    blur: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Batas Budget Harian',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Pilih batas token harian agar pemakaian AI tetap terkendali.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 10),
                        // Grid 3 kolom agar semua pilihan sama lebar.
                        LayoutBuilder(
                          builder: (context, constraints) {
                            const gap = 8.0;
                            final width = (constraints.maxWidth - gap * 2) / 3;
                            return Wrap(
                              spacing: gap,
                              runSpacing: gap,
                              children: [
                                for (final preset in _budgetPresets)
                                  SizedBox(
                                    width: width,
                                    child: _BudgetOption(
                                      label: formatTokenCount(preset),
                                      selected: usage.dailyBudget == preset,
                                      onTap: () =>
                                          notifier.setDailyBudget(preset),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: _actionButtonStyle(
                                  context,
                                  AppColors.primary,
                                ),
                                onPressed: usage.todayTotalTokens == 0
                                    ? null
                                    : () {
                                        notifier.resetToday();
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Counter token hari ini di-reset',
                                            ),
                                          ),
                                        );
                                      },
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 16,
                                ),
                                label: const Text(
                                  'Reset hari ini',
                                  maxLines: 1,
                                  softWrap: false,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: usage.records.isEmpty
                                    ? null
                                    : () {
                                        notifier.resetAll();
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Semua riwayat token dihapus',
                                                ),
                                              ),
                                            );
                                      },
                                style: _actionButtonStyle(
                                  context,
                                  AppColors.diffDelText,
                                ),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 17,
                                ),
                                label: const Text(
                                  'Hapus semua',
                                  maxLines: 1,
                                  softWrap: false,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                StaggerItem(
                  index: 3,
                  child: AnimatedVisibility(
                    visible: byModel.isNotEmpty,
                    axis: Axis.vertical,
                    alignment: Alignment.topCenter,
                    minScale: 0.94,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: GlassCard(
                        blur: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pemakaian per Model (Hari Ini)',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 10),
                            ...byModel.map((entry) {
                              final ratio = usage.todayTotalTokens > 0
                                  ? (entry.value / usage.todayTotalTokens)
                                        .clamp(0.0, 1.0)
                                  : 0.0;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            entry.key,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '${formatTokenCount(entry.value)} tok',
                                          style: AppTheme.monoStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(99),
                                      child: LinearProgressIndicator(
                                        value: ratio,
                                        minHeight: 6,
                                        backgroundColor: AppColors.primarySoft,
                                        valueColor:
                                            const AlwaysStoppedAnimation(
                                              AppColors.primary,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                StaggerItem(
                  index: 4,
                  child: Text(
                    'Riwayat Request Terbaru',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 8),
                StaggerItem(
                  index: 5,
                  // Layout + exit animation: riwayat yang dihapus bergeser
                  // keluar lalu ruangnya menutup; yang baru masuk dari atas.
                  child: AnimatedPresenceList(
                    itemSpacing: 8,
                    children: [
                      if (recent.isEmpty)
                        GlassCard(
                          key: const ValueKey('token-history-empty'),
                          blur: false,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 24,
                          ),
                          child: SizedBox(
                            width: double.infinity,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.bolt_rounded,
                                  size: 28,
                                  color: AppColors.textMuted,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Belum ada konsumsi token tercatat',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Kirim prompt di Chat AI untuk mulai melacak pemakaian token otomatis.',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ...recent.map((r) {
                          final dt = r.timestamp;
                          final timeLabel = dt != null
                              ? '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
                              : '';
                          return KeyedSubtree(
                            key: ValueKey(
                              'token-${r.timestampIso}-${r.model}-${r.totalTokens}',
                            ),
                            child: GlassCard(
                              blur: false,
                              padding: const EdgeInsets.all(12),
                              borderRadius: 16,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          r.model,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${r.source} · in ${formatTokenCount(r.promptTokens)} / out ${formatTokenCount(r.completionTokens)}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${formatTokenCount(r.totalTokens)} tok',
                                        style: AppTheme.monoStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      if (timeLabel.isNotEmpty)
                                        Text(
                                          timeLabel,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(fontSize: 10.5),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _heroIcon(Widget child) {
    final origin = heroOrigin;
    if (origin == null) return child;
    return SharedElement(
      tag: HeroTags.tokenUsageIcon(origin),
      flightShuttleBuilder: SharedElementShuttles.crossFade,
      child: child,
    );
  }
}

class _TokenPillStat extends StatelessWidget {
  const _TokenPillStat({
    required this.label,
    required this.count,
    required this.color,
    required this.bg,
  });

  final String label;
  final int count;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 10.8,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 2),
          RollingTokenCount(
            count: count,
            rollOnFirstBuild: true,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

ButtonStyle _actionButtonStyle(BuildContext context, Color color) {
  return OutlinedButton.styleFrom(
    foregroundColor: color,
    visualDensity: VisualDensity.standard,
    minimumSize: const Size(0, 48),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    side: BorderSide(color: color.withValues(alpha: 0.45)),
    textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
  );
}

/// Pilihan budget harian: tombol pill berpadding lega, sudut 12px.
class _BudgetOption extends StatelessWidget {
  const _BudgetOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = Motion.fadeDuration(context, MotionDurations.short);
    final fg = selected
        ? AppColors.primary
        : AppColors.adaptiveTextPrimary(context);
    return Semantics(
      button: true,
      selected: selected,
      label: 'Budget $label token per hari',
      excludeSemantics: true,
      child: BouncyTap(
        onTap: onTap,
        child: AnimatedContainer(
          duration: duration,
          curve: MotionCurves.inOut,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.adaptiveChipSelectedBg(context)
                : AppColors.adaptiveInputFill(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? AppColors.primary.withValues(alpha: 0.55)
                  : AppColors.adaptiveBorder(context),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedVisibility(
                visible: selected,
                axis: Axis.horizontal,
                child: const Padding(
                  padding: EdgeInsetsDirectional.only(end: 4),
                  child: Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                ),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: fg,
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

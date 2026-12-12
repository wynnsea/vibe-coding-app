import 'package:material_ui/material_ui.dart';

import '../../../../core/animation/rolling_number.dart';
import '../../domain/entities/token_usage_entities.dart';

/// Jumlah token yang bergulung seperti odometer, dengan format yang sama
/// dengan [formatTokenCount] (`840`, `12.4K`, `1.2M`).
class RollingTokenCount extends StatelessWidget {
  const RollingTokenCount({
    super.key,
    required this.count,
    this.style,
    this.suffix = '',
    this.rollOnFirstBuild = false,
  });

  final int count;
  final TextStyle? style;

  /// Teks setelah satuan, mis. `' token'`.
  final String suffix;
  final bool rollOnFirstBuild;

  @override
  Widget build(BuildContext context) {
    final (num value, int digits, String unit) = switch (count) {
      >= 1000000 => (count / 1000000, 1, 'M'),
      >= 1000 => (count / 1000, 1, 'K'),
      _ => (count, 0, ''),
    };
    return RollingNumber(
      value: value,
      fractionDigits: digits,
      suffix: '$unit$suffix',
      style: style,
      rollOnFirstBuild: rollOnFirstBuild,
      semanticsLabel: '${formatTokenCount(count)}$suffix',
    );
  }
}

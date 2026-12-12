import 'dart:math' as math;

import 'package:flutter/physics.dart' show SpringSimulation;
import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Angka yang setiap digitnya "bergulung" seperti odometer saat nilainya
/// berubah.
///
/// * Setiap kolom digit dikunci berdasarkan posisinya dari kanan (satuan,
///   puluhan, …) sehingga digit yang tidak berubah tetap diam.
/// * Digit bergerak dengan pegas dan mempertahankan kecepatan bila nilai
///   berubah lagi sebelum selesai (mis. slider digeser cepat).
/// * Digit baru di depan masuk dengan melebar; digit yang hilang keluar
///   dengan menyusut, sehingga lebar angka berubah mulus.
/// * Lebar tiap digit seragam (tabular figures) agar angka tidak bergoyang.
/// * Bila ruangnya kurang, angka diperkecil (bukan dipotong).
/// * Pembaca layar membaca nilai utuh lewat [semanticsLabel].
class RollingNumber extends StatefulWidget {
  const RollingNumber({
    super.key,
    required this.value,
    this.style,
    this.fractionDigits = 0,
    this.groupSeparator,
    this.decimalSeparator = '.',
    this.prefix = '',
    this.suffix = '',
    this.rollOnFirstBuild = false,
    this.semanticsLabel,
  });

  final num value;
  final TextStyle? style;
  final int fractionDigits;

  /// Pemisah ribuan, mis. `'.'` untuk "258.750". `null` = tanpa pemisah.
  final String? groupSeparator;
  final String decimalSeparator;

  /// Teks statis sebelum/sesudah angka (mis. `'$ '`, `' ms'`).
  final String prefix;
  final String suffix;

  /// Bila `true`, semua digit bergulung dari 0 saat angka pertama kali
  /// terlihat.
  final bool rollOnFirstBuild;

  /// Label aksesibilitas; default [displayText].
  final String? semanticsLabel;

  /// Teks utuh yang ditampilkan: `prefix + angka terformat + suffix`.
  String get displayText {
    final number = format(
      value,
      fractionDigits: fractionDigits,
      groupSeparator: groupSeparator,
      decimalSeparator: decimalSeparator,
    );
    return '$prefix$number$suffix';
  }

  static String format(
    num value, {
    int fractionDigits = 0,
    String? groupSeparator,
    String decimalSeparator = '.',
  }) {
    final fixed = value.abs().toStringAsFixed(fractionDigits);
    final dot = fixed.indexOf('.');
    final integer = dot == -1 ? fixed : fixed.substring(0, dot);
    final fraction = dot == -1 ? '' : fixed.substring(dot + 1);

    final grouped = StringBuffer();
    for (var i = 0; i < integer.length; i++) {
      final fromRight = integer.length - i;
      grouped.write(integer[i]);
      if (groupSeparator != null && fromRight > 1 && fromRight % 3 == 1) {
        grouped.write(groupSeparator);
      }
    }
    final sign = value < 0 ? '-' : '';
    final decimals = fraction.isEmpty ? '' : '$decimalSeparator$fraction';
    return '$sign$grouped$decimals';
  }

  @override
  State<RollingNumber> createState() => _RollingNumberState();
}

class _RollingNumberState extends State<RollingNumber> {
  late String _text = _formatted;

  /// Karakter depan yang sudah tidak ada dan sedang dianimasikan keluar,
  /// diindeks berdasarkan posisi dari kanan.
  final Map<int, String> _exiting = {};
  bool _hasBuilt = false;

  String get _formatted => RollingNumber.format(
    widget.value,
    fractionDigits: widget.fractionDigits,
    groupSeparator: widget.groupSeparator,
    decimalSeparator: widget.decimalSeparator,
  );

  @override
  void didUpdateWidget(covariant RollingNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _formatted;
    if (next == _text) return;
    if (!Motion.isReduced(context)) {
      for (var place = next.length; place < _text.length; place++) {
        _exiting[place] = _text[_text.length - 1 - place];
      }
    }
    _exiting.removeWhere((place, _) => place < next.length);
    _text = next;
  }

  void _handleExited(int place) {
    if (mounted) setState(() => _exiting.remove(place));
  }

  /// Spasi di ujung teks bisa tidak dihitung lebarnya oleh mesin paragraf;
  /// spasi tak-terputus (NBSP) selalu dihitung.
  static String _keepSpaces(String text) => text.replaceAll(' ', '\u00A0');

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    final style = base.copyWith(
      fontFeatures: [...?base.fontFeatures, const FontFeature.tabularFigures()],
    );
    final strut = StrutStyle.fromTextStyle(style, forceStrutHeight: true);
    final text = _text;
    final placeCount = math.max(
      text.length,
      _exiting.keys.fold<int>(-1, math.max) + 1,
    );

    final cells = <Widget>[];
    for (var place = placeCount - 1; place >= 0; place--) {
      if (place >= text.length) {
        final char = _exiting[place];
        if (char == null) continue;
        cells.add(
          _CellPresence(
            key: ValueKey('exit-$place'),
            exiting: true,
            onExited: () => _handleExited(place),
            child: _Glyph(char, style: style, strut: strut),
          ),
        );
        continue;
      }

      final char = text[text.length - 1 - place];
      final digit = int.tryParse(char);
      if (digit == null) {
        cells.add(
          _CellPresence(
            key: ValueKey('glyph-$place-$char'),
            entering: _hasBuilt,
            child: _Glyph(char, style: style, strut: strut),
          ),
        );
      } else {
        cells.add(
          _CellPresence(
            key: ValueKey('digit-$place'),
            entering: _hasBuilt,
            child: _DigitRoller(
              digit: digit,
              style: style,
              strut: strut,
              rollFromZero: _hasBuilt || widget.rollOnFirstBuild,
            ),
          ),
        );
      }
    }
    _hasBuilt = true;

    return Semantics(
      container: true,
      label: widget.semanticsLabel ?? widget.displayText,
      child: ExcludeSemantics(
        // Angka tidak boleh terpotong/elipsis: bila ruangnya kurang (layar
        // sempit, teks diperbesar), seluruh angka diperkecil agar muat.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            textDirection: TextDirection.ltr,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              if (widget.prefix.isNotEmpty)
                _Glyph(_keepSpaces(widget.prefix), style: style, strut: strut),
              ...cells,
              if (widget.suffix.isNotEmpty)
                _Glyph(_keepSpaces(widget.suffix), style: style, strut: strut),
            ],
          ),
        ),
      ),
    );
  }
}

class _Glyph extends StatelessWidget {
  const _Glyph(this.text, {required this.style, required this.strut});

  final String text;
  final TextStyle style;
  final StrutStyle strut;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: style,
      strutStyle: strut,
      maxLines: 1,
      softWrap: false,
      textAlign: TextAlign.center,
    );
  }
}

/// Satu kolom digit. Saat diam hanya menggambar satu glyph; saat bergulung
/// menggambar strip `9 0 1 … 9 0` yang digeser vertikal dan dipotong setinggi
/// satu baris (digit tetangga di ujung strip menampung pantulan pegas).
class _DigitRoller extends StatefulWidget {
  const _DigitRoller({
    required this.digit,
    required this.style,
    required this.strut,
    required this.rollFromZero,
  });

  final int digit;
  final TextStyle style;
  final StrutStyle strut;
  final bool rollFromZero;

  @override
  State<_DigitRoller> createState() => _DigitRollerState();
}

class _DigitRollerState extends State<_DigitRoller>
    with SingleTickerProviderStateMixin {
  static const _strip = [9, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0];

  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.rollFromZero ? 0 : widget.digit.toDouble(),
  );
  late bool _pendingFirstRoll = widget.rollFromZero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_pendingFirstRoll) return;
    if (Motion.isReduced(context)) {
      _pendingFirstRoll = false;
      _position.value = widget.digit.toDouble();
    } else if (Visibility.of(context)) {
      // Tunggu sampai angkanya benar-benar terlihat (mis. tab dibuka).
      _pendingFirstRoll = false;
      _rollTo(widget.digit);
    }
  }

  @override
  void didUpdateWidget(covariant _DigitRoller oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.digit != oldWidget.digit && !_pendingFirstRoll) {
      _rollTo(widget.digit);
    }
  }

  void _rollTo(int digit) {
    if (Motion.isReduced(context)) {
      _position.value = digit.toDouble();
      return;
    }
    _position.animateWith(
      SpringSimulation(
        MotionSprings.digit,
        _position.value,
        digit.toDouble(),
        _position.velocity,
        snapToEnd: true,
      ),
    );
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  Widget _glyph(String text) =>
      _Glyph(text, style: widget.style, strut: widget.strut);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _position,
      builder: (context, _) {
        final value = _position.value.clamp(-1.0, 10.0);
        final atRest = !_position.isAnimating && value == value.roundToDouble();

        final Widget content;
        if (atRest) {
          content = OverflowBox(
            minWidth: 0,
            maxWidth: double.infinity,
            minHeight: 0,
            maxHeight: double.infinity,
            child: _glyph('${value.round() % 10}'),
          );
        } else {
          content = OverflowBox(
            alignment: Alignment.topCenter,
            minWidth: 0,
            maxWidth: double.infinity,
            minHeight: 0,
            maxHeight: double.infinity,
            child: FractionalTranslation(
              translation: Offset(0, -(value + 1) / _strip.length),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [for (final d in _strip) _glyph('$d')],
              ),
            ),
          );
        }

        return Stack(
          children: [
            // Penentu ukuran & baseline sel: lebar satu digit, tinggi satu
            // baris. Tidak dicat (opacity 0).
            Opacity(opacity: 0, child: _glyph('0')),
            Positioned.fill(
              child: IgnoreBaseline(
                child: ClipRect(clipper: const _RowClipper(), child: content),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Memotong atas-bawah setinggi satu baris tanpa memotong sisi kiri-kanan
/// glyph yang sedikit lebih lebar dari sel.
class _RowClipper extends CustomClipper<Rect> {
  const _RowClipper();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-size.width, 0, size.width * 2, size.height);

  @override
  bool shouldReclip(_RowClipper oldClipper) => false;
}

/// Animasi lebar + opacity untuk kolom yang baru muncul atau sedang keluar.
class _CellPresence extends StatefulWidget {
  const _CellPresence({
    super.key,
    required this.child,
    this.entering = false,
    this.exiting = false,
    this.onExited,
  });

  final Widget child;
  final bool entering;
  final bool exiting;
  final VoidCallback? onExited;

  @override
  State<_CellPresence> createState() => _CellPresenceState();
}

class _CellPresenceState extends State<_CellPresence>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: MotionDurations.medium,
    value: widget.entering ? 0 : 1,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reduced = Motion.isReduced(context);
    if (widget.exiting) {
      if (reduced) {
        _controller.value = 0;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => widget.onExited?.call(),
        );
      } else {
        _controller.reverse().whenComplete(() => widget.onExited?.call());
      }
    } else if (widget.entering) {
      if (reduced) {
        _controller.value = 1;
      } else {
        _controller.forward();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = MotionCurves.inOut.transform(_controller.value);
        return ClipRect(
          clipBehavior: t < 1 ? Clip.hardEdge : Clip.none,
          child: Align(
            alignment: Alignment.centerRight,
            widthFactor: t,
            heightFactor: 1,
            child: Opacity(opacity: t, child: child),
          ),
        );
      },
    );
  }
}

/// Teks yang berganti dengan gerak "gulung" vertikal: teks lama naik keluar,
/// teks baru masuk dari bawah. Saat gerak dikurangi hanya cross-fade.
class RollingText extends StatelessWidget {
  const RollingText(
    this.text, {
    super.key,
    this.style,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.alignment = AlignmentDirectional.centerStart,
  });

  final String text;
  final TextStyle? style;
  final int maxLines;
  final TextOverflow overflow;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.isReduced(context);
    return ClipRect(
      child: AnimatedSwitcher(
        duration: Motion.fadeDuration(context, MotionDurations.medium),
        switchInCurve: MotionCurves.enter,
        switchOutCurve: MotionCurves.exitReversed,
        layoutBuilder: (current, previous) =>
            Stack(alignment: alignment, children: [...previous, ?current]),
        transitionBuilder: (child, animation) {
          if (reduced) return FadeTransition(opacity: animation, child: child);
          final incoming = child.key == ValueKey(text);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: Offset(0, incoming ? 0.7 : -0.7),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: Text(
          text,
          key: ValueKey(text),
          style: style,
          maxLines: maxLines,
          overflow: overflow,
        ),
      ),
    );
  }
}

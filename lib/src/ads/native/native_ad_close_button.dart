import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/l10n/ad_strings.dart';

/// Cỡ nút đóng / Next / đếm ngược của native toàn màn trên Android, như base
/// Android 1.1.1: vùng bấm [button], vòng tròn nhìn thấy [circle] viền trắng;
/// quanh nút là vành đệm [ring] nuốt chạm (bấm trượt không thành bấm quảng
/// cáo). Cả cụm cao [strip], bằng dải trên cùng mà mẫu Full Android chừa trống
/// (`NativeAdDesign.fullCloseStrip`), nên nút không nằm trên quảng cáo.
abstract final class FullScreenCloseMetrics {
  static const double strip = 72;
  static const double button = 56;
  static const double circle = 40;
  static const double ring = 8;

  /// Bề ngang nút chữ (Next), như `minWidth` nút Next của Full5 base.
  static const double textButtonWidth = 72;
}

/// Nút đóng native ad. [dimension] là vùng chạm, biểu tượng tròn rộng
/// [circleDimension] px (mặc định 28).
///
/// [textButton]: nút chữ (native toàn màn giữa các trang Onboarding, theo
/// `settings.onboarding_full_close_button`), chữ là [label]; null = chữ "Next"
/// có sẵn của package theo ngôn ngữ app. Chữ dài thu nhỏ cho vừa nút
/// [textButtonWidth] px.
///
/// [emphasized]: kiểu nút của native toàn màn Android (base 1.1.1): nền tối
/// đậm viền trắng 2 px, biểu tượng 20 px, thấy được trên cả ad nền tối.
class NativeAdCloseButton extends StatelessWidget {
  const NativeAdCloseButton({
    required this.onPressed,
    this.child,
    this.textButton = false,
    this.label,
    this.dimension = 48,
    this.circleDimension = 28,
    this.textButtonWidth = 56,
    this.emphasized = false,
    super.key,
  });

  final VoidCallback onPressed;
  final Widget? child;
  final bool textButton;
  final AdTextBuilder? label;
  final double dimension;

  /// Đường kính nền tròn của biểu tượng X (không dùng cho nút chữ).
  final double circleDimension;

  /// Bề ngang nút chữ, cũng là bề ngang vùng chạm của nó.
  final double textButtonWidth;

  /// Nền tối đậm viền trắng của native toàn màn Android.
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final text = textButton
        ? label?.call(context) ?? AdStrings.next(context)
        : null;
    return _build(text);
  }

  Widget _build(String? text) => Semantics(
    button: true,
    label: text ?? 'Close ad',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: SizedBox(
        width: textButton ? textButtonWidth : dimension,
        height: dimension,
        child: Center(
          child:
              child ??
              (text != null
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFF017FE6),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: SizedBox(
                        width: textButtonWidth,
                        height: 40,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                text,
                                maxLines: 1,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : DecoratedBox(
                      decoration: emphasized
                          ? _emphasizedCircle
                          : const BoxDecoration(
                              color: Color(0x66000000),
                              shape: BoxShape.circle,
                            ),
                      child: SizedBox.square(
                        dimension: circleDimension,
                        child: Icon(
                          Icons.close,
                          size: emphasized ? 20 : 16,
                          color: Colors.white,
                        ),
                      ),
                    )),
        ),
      ),
    ),
  );
}

/// Nền nút đóng / đếm ngược của native toàn màn Android (`bg_ad_full_action`
/// của base): tối đậm, viền trắng.
const _emphasizedCircle = BoxDecoration(
  color: Color(0xE6303438),
  shape: BoxShape.circle,
  border: Border.fromBorderSide(BorderSide(color: Colors.white, width: 2)),
);

/// Vành đệm [FullScreenCloseMetrics.ring] quanh nút đóng / đếm ngược của
/// native toàn màn Android: nuốt mọi chạm trong vành (kể cả lúc chưa có nút),
/// để bấm trượt khỏi nút không thành bấm quảng cáo bên dưới.
class FullScreenCloseRing extends StatelessWidget {
  const FullScreenCloseRing({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTap: () {},
    child: Padding(
      padding: const EdgeInsets.all(FullScreenCloseMetrics.ring),
      child: child,
    ),
  );
}

/// Đếm ngược trước khi native toàn màn có nút đóng (`wait_ms`): số giây còn
/// lại ở giữa, viền ngoài là vòng tiến trình chạy liên tục theo thời gian đã
/// chờ, đầy vòng thì nút đóng hiện ra. Cùng chỗ, cùng cỡ với
/// [NativeAdCloseButton] (tròn 28 px; khi nút đóng là chữ thì nằm giữa bề
/// ngang 56 px của nút chữ) để nút đóng hiện đúng vị trí số đếm.
///
/// [total] là cả thời gian chờ, [startedAt] là lúc bắt đầu đếm; vòng tính phần
/// đã chờ từ hai giá trị này. Thiếu một trong hai thì chỉ có vòng nền.
class NativeAdCountdown extends StatefulWidget {
  const NativeAdCountdown({
    required this.seconds,
    this.total,
    this.startedAt,
    this.textButton = false,
    this.dimension = 48,
    this.circleDimension = 28,
    this.textButtonWidth = 56,
    this.emphasized = false,
    super.key,
  });

  final int seconds;
  final Duration? total;
  final DateTime? startedAt;
  final bool textButton;
  final double dimension;

  /// Đường kính nền tròn, bằng nút đóng sẽ hiện ở chỗ này.
  final double circleDimension;

  /// Bề ngang nút chữ sẽ hiện ở chỗ này (số đếm nằm giữa bề ngang đó).
  final double textButtonWidth;

  /// Kiểu nền của native toàn màn Android (xem [NativeAdCloseButton]).
  final bool emphasized;

  @override
  State<NativeAdCountdown> createState() => _NativeAdCountdownState();
}

class _NativeAdCountdownState extends State<NativeAdCountdown>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void didUpdateWidget(covariant NativeAdCountdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.total != widget.total ||
        oldWidget.startedAt != widget.startedAt) {
      _run();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  /// Đặt vòng ở phần đã chờ rồi chạy đều tới đầy trong phần thời gian còn lại.
  void _run() {
    final total = widget.total;
    final startedAt = widget.startedAt;
    if (total == null || startedAt == null || total <= Duration.zero) {
      _progress.value = 0;
      return;
    }
    final elapsed = DateTime.now().difference(startedAt);
    _progress.value = (elapsed.inMicroseconds / total.inMicroseconds).clamp(
      0.0,
      1.0,
    );
    final left = total - elapsed;
    if (left > Duration.zero) _progress.animateTo(1, duration: left);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Ad closes in ${widget.seconds} seconds',
    child: SizedBox(
      width: widget.textButton ? widget.textButtonWidth : widget.dimension,
      height: widget.dimension,
      child: Center(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _CountdownRingPainter(
              _progress,
              emphasized: widget.emphasized,
            ),
            child: SizedBox.square(
              dimension: widget.circleDimension,
              child: Center(
                child: Text(
                  '${widget.seconds}',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: widget.emphasized ? 16 : 13,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Nền tròn mờ, vòng nền trắng nhạt và cung trắng đi theo chiều kim đồng hồ từ
/// đỉnh, dài theo [progress] (0 → 1). Vòng lùi vào trong nền tròn [_inset] để
/// cung trắng không lẫn vào ad nền sáng.
class _CountdownRingPainter extends CustomPainter {
  _CountdownRingPainter(this.progress, {this.emphasized = false})
    : super(repaint: progress);

  final Animation<double> progress;

  /// Nền tối đậm viền trắng như nút đóng [NativeAdCloseButton.emphasized].
  final bool emphasized;

  static const double _stroke = 2.5;
  static const double _inset = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    if (emphasized) {
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = const Color(0xE6303438),
      );
      canvas.drawCircle(
        center,
        radius - 1,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white,
      );
    } else {
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = const Color(0x66000000),
      );
    }
    // Có viền trắng thì vòng tiến trình lùi vào trong viền.
    final ringRadius = radius - _inset - _stroke / 2 - (emphasized ? 2 : 0);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke;
    canvas.drawCircle(
      center,
      ringRadius,
      ring..color = const Color(0x4DFFFFFF),
    );
    final sweep = 2 * math.pi * progress.value;
    if (sweep <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: ringRadius),
      -math.pi / 2,
      sweep,
      false,
      ring
        ..color = Colors.white
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_CountdownRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.emphasized != emphasized;
}

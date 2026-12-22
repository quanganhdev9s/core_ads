import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import 'native_ad_close_button.dart';
import 'native_ad_style.dart';
import 'native_ad_template.dart';
import 'template_scale.dart';

/// A loading layout shaped like the selected native factory.
///
/// [style]: màu nền và viền thẻ (`card_bg`, `card_stroke`) của style native,
/// để khung chờ cùng màu với thẻ sẽ hiện; nền tối thì khối chờ cũng tối.
///
/// Khung chờ co giãn theo chiều rộng ô cùng tỉ lệ với mẫu native
/// ([TemplateScale]), nên ad về không làm khối nút, icon, lề nhảy cỡ.
class NativeAdShimmer extends StatelessWidget {
  const NativeAdShimmer({
    required this.factoryId,
    required this.height,
    super.key,
    this.width = double.infinity,
    this.style,
  });

  final String? factoryId;
  final double width;
  final double height;
  final NativeAdStyle? style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final screen = MediaQuery.maybeSizeOf(context);
      final slotWidth = width.isFinite
          ? width
          : constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : screen?.width ?? TemplateScale.refWidth;
      final full =
          NativeAdTemplate.forFactory(factoryId).skeletonKind ==
          NativeAdSkeletonKind.full;
      final scale = TemplateScale.of(
        slotWidth,
        screenShortestSide: screen?.shortestSide ?? double.infinity,
        height: full ? height : null,
        full: full,
      );
      // Dựng ở cỡ thiết kế (chia tỉ lệ) rồi phóng đều cả khối về đúng ô.
      return SizedBox(
        width: width.isFinite ? width : slotWidth,
        height: height,
        child: FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.topLeft,
          child: _skeleton(slotWidth / scale, height / scale),
        ),
      );
    },
  );

  Widget _skeleton(double width, double height) {
    final template = NativeAdTemplate.forFactory(factoryId);
    final card = style?.color(NativeAdStyleKeys.cardBackground);
    final dark = card == null
        ? template.dark
        : ThemeData.estimateBrightnessForColor(card) == Brightness.dark;
    final fullScreen = template.skeletonKind == NativeAdSkeletonKind.full;
    final base = dark ? const Color(0xFF343434) : const Color(0xFFE7E9EC);
    final highlight = dark ? const Color(0xFF505050) : const Color(0xFFF8F9FA);
    final background = card ?? (dark ? const Color(0xFF1B1B1B) : Colors.white);
    final outline =
        style?.color(NativeAdStyleKeys.cardStroke) ??
        (dark ? Colors.transparent : const Color(0xFFEBEBEB));
    final compactHeight = height < 100;
    final kind = template.skeletonKind;
    final layout = height < 56
        ? null
        : compactHeight
        ? NativeAdSkeletonKind.tiny
        : height < _mediaMinHeight && _withMedia.contains(kind)
        ? (height < _smallMinHeight
              ? NativeAdSkeletonKind.tiny
              : NativeAdSkeletonKind.small)
        : kind;

    return Semantics(
      label: 'Loading native ad',
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: fullScreen ? null : BorderRadius.circular(12),
            border: fullScreen ? null : Border.all(color: outline),
          ),
          child: ClipRRect(
            borderRadius: fullScreen
                ? BorderRadius.zero
                : BorderRadius.circular(12),
            child: Shimmer(
              gradient: LinearGradient(
                colors: [base, highlight, base],
                stops: const [0.15, 0.5, 0.85],
              ),
              child: Padding(
                padding: EdgeInsets.all(
                  template.skeletonKind == NativeAdSkeletonKind.full
                      ? 0
                      : compactHeight
                      ? 8
                      : 12,
                ),
                child: layout == null
                    ? _block(base, radius: 8)
                    : _layout(layout, base),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Bố cục có ô media (thêm hàng thông tin, nút, lề) cần chừng này; ô thấp
  /// hơn (vd native Big khi xoay ngang) bỏ media để không tràn: dùng bố cục
  /// small (hàng thông tin + nút, cần [_smallMinHeight]), thấp nữa thì tiny.
  static const _mediaMinHeight = 160.0;
  static const _smallMinHeight = 120.0;

  static const _withMedia = {
    NativeAdSkeletonKind.big,
    NativeAdSkeletonKind.bigButtonFirst,
    NativeAdSkeletonKind.full,
    NativeAdSkeletonKind.collapsible,
    NativeAdSkeletonKind.card,
  };

  Widget _layout(NativeAdSkeletonKind kind, Color color) => switch (kind) {
    NativeAdSkeletonKind.tiny => _tiny(color, circularButton: false),
    NativeAdSkeletonKind.tinyCircle => _tiny(color, circularButton: true),
    NativeAdSkeletonKind.small => _small(color),
    NativeAdSkeletonKind.smallIcon => _smallIcon(color),
    NativeAdSkeletonKind.smallIconEnd => _smallIconEnd(color),
    NativeAdSkeletonKind.big => _big(color),
    NativeAdSkeletonKind.bigButtonFirst => _big(color, buttonFirst: true),
    NativeAdSkeletonKind.full => _full(color),
    NativeAdSkeletonKind.collapsible => _collapsible(color),
    NativeAdSkeletonKind.card => _big(color, compact: true),
  };

  Widget _tiny(Color color, {required bool circularButton}) => Row(
    children: [
      _block(color, width: 40, height: 40, radius: 8),
      const SizedBox(width: 8),
      Expanded(child: _text(color, compact: true)),
      const SizedBox(width: 8),
      _block(color, width: circularButton ? 40 : 76, height: 40, radius: 20),
    ],
  );

  Widget _small(Color color) => Column(
    children: [
      Expanded(child: _info(color)),
      const SizedBox(height: 8),
      _block(color, height: 48, radius: 24),
    ],
  );

  Widget _smallIcon(Color color) => Row(
    children: [
      _block(color, width: 96, height: 96, radius: 16),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          children: [
            Expanded(child: _text(color)),
            const SizedBox(height: 8),
            _block(color, height: 48, radius: 24),
          ],
        ),
      ),
    ],
  );

  /// Small5: chữ + CTA ôm chữ (cao 40) căn trái, icon 96 bên phải.
  Widget _smallIconEnd(Color color) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 54, child: _text(color)),
            const SizedBox(height: 8),
            _block(color, width: 88, height: 40, radius: 20),
          ],
        ),
      ),
      const SizedBox(width: 8),
      _block(color, width: 96, height: 96, radius: 16),
    ],
  );

  Widget _big(Color color, {bool buttonFirst = false, bool compact = false}) =>
      Column(
        children: [
          if (buttonFirst) ...[
            _block(color, height: 48, radius: 24),
            const SizedBox(height: 8),
          ],
          Expanded(child: _block(color, radius: 8)),
          const SizedBox(height: 8),
          compact ? _text(color, compact: true) : _info(color),
          if (!buttonFirst) ...[
            const SizedBox(height: 8),
            _block(color, height: 48, radius: 24),
          ],
        ],
      );

  Widget _full(Color color) => LayoutBuilder(
    builder: (context, constraints) => Column(
      children: [
        // Mẫu Full Android chừa dải trên cùng cho nút đóng (base 1.1.1). Ô
        // thấp hơn dải + phần thông tin (máy ngang) thì bỏ dải như bỏ media.
        if (defaultTargetPlatform == TargetPlatform.android &&
            constraints.maxHeight >=
                FullScreenCloseMetrics.strip + _fullInfoHeight)
          const SizedBox(height: FullScreenCloseMetrics.strip),
        Expanded(child: _block(color, radius: 0)),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _info(color),
              const SizedBox(height: 12),
              _block(color, height: 48, radius: 24),
            ],
          ),
        ),
      ],
    ),
  );

  /// Phần thông tin + CTA dưới media của mẫu Full: 16 + 48 + 12 + 48 + 16.
  static const double _fullInfoHeight = 140;

  Widget _collapsible(Color color) => Column(
    children: [
      Expanded(child: _block(color, radius: 8)),
      const SizedBox(height: 8),
      _info(color),
      const SizedBox(height: 8),
      _block(color, height: 48, radius: 24),
    ],
  );

  Widget _info(Color color) => SizedBox(
    height: 48,
    child: Row(
      children: [
        _block(color, width: 48, height: 48, radius: 8),
        const SizedBox(width: 8),
        Expanded(child: _text(color)),
      ],
    ),
  );

  Widget _text(Color color, {bool compact = false}) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FractionallySizedBox(
        widthFactor: 0.82,
        alignment: Alignment.centerLeft,
        child: _block(color, height: compact ? 10 : 12, radius: 4),
      ),
      const SizedBox(height: 6),
      FractionallySizedBox(
        widthFactor: 0.58,
        alignment: Alignment.centerLeft,
        child: _block(color, height: compact ? 8 : 10, radius: 4),
      ),
    ],
  );

  Widget _block(
    Color color, {
    double? width,
    double? height,
    required double radius,
  }) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

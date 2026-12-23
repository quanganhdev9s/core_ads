import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';

import 'native_ad_type.dart';
import 'template_scale.dart';

/// The layout shape shared by native factories and their loading placeholders.
enum NativeAdSkeletonKind {
  tiny,
  tinyCircle,
  small,
  smallIcon,

  /// Small5: chữ + CTA ôm chữ bên trái, icon lớn bên phải.
  smallIconEnd,
  big,
  bigButtonFirst,
  full,
  collapsible,
  card,
}

/// Flutter-side metadata for the factory IDs registered on Android and iOS.
///
/// Factory IDs, heights, and collapse pairs come from [NativeAdType].
final class NativeAdTemplate {
  const NativeAdTemplate._(this._type, this.skeletonKind, {this.dark = false})
    : _customFactoryId = null;

  const NativeAdTemplate._custom(this._customFactoryId)
    : _type = null,
      skeletonKind = NativeAdSkeletonKind.small,
      dark = false;

  final NativeAdType? _type;
  final String? _customFactoryId;

  /// ID của factory có sẵn hoặc ID riêng do app đăng ký.
  String get factoryId =>
      _type?.factoryId ?? _customFactoryId ?? NativeAdType.small1.factoryId;

  /// Fixed height in logical pixels; null for proportional and full-screen ads.
  double? get referenceHeight =>
      _type == null ? NativeAdType.small1.height : _type.height;

  /// Resolves the default height against the current screen height.
  ///
  /// [slotWidth]: chiều rộng ô; có thì chiều cao cố định nhân theo
  /// [TemplateScale] (xem [NativeAdType.resolveHeight]). Factory riêng của
  /// app không co giãn.
  double? heightForScreen(
    double screenHeight, {
    TargetPlatform? platform,
    double? screenWidth,
    double? slotWidth,
  }) => _type == null
      ? NativeAdType.small1.height
      : _type.resolveHeight(
          screenHeight,
          platform: platform,
          screenWidth: screenWidth,
          slotWidth: slotWidth,
        );

  /// Chiều cao nhỏ nhất để media không xuống dưới 120 ở tỉ lệ [scale]; null
  /// nếu layout không có media co giãn. Xem [NativeAdType.minHeight].
  double? minHeight({TargetPlatform? platform, double scale = 1}) =>
      _type?.minHeight(platform: platform, scale: scale);

  /// Chiều cao nhỏ nhất mẫu có media co giãn còn vừa (mẫu thu nhỏ hết mức,
  /// media 40); null nếu layout không có media co giãn. Xem
  /// [NativeAdType.fitMinHeight].
  double? fitMinHeight({TargetPlatform? platform}) =>
      _type?.fitMinHeight(platform: platform);

  /// Chiều cao ô native rộng [slotWidth] trên màn [screen].
  ///
  /// Lấy [preferred] (chiều cao app đặt) hoặc chiều cao của template (đã nhân
  /// theo [TemplateScale] của ô), rồi với layout có media co giãn (Big,
  /// LanguageStart, Collap mở rộng):
  /// - không thấp hơn phần cố định + media 120 ([minHeight]);
  /// - không cao hơn [maxHeight] (chỗ trống): mẫu Kotlin / Swift co media
  ///   tới 120, rồi thu nhỏ cả mẫu tới 70%, rồi co media tiếp tới 40;
  /// - không thấp hơn [fitMinHeight] dù [maxHeight] nhỏ hơn: ô giữ mức này và
  ///   app cắt phần tràn.
  ///
  /// [mediaHeight]: `media_height_dp` của template riêng (style). Media không
  /// cao quá số này (mẫu Kotlin / Swift kẹp trần, nhân theo tỉ lệ nhưng không
  /// dưới 120), nên khi app không đặt [preferred], ô không cao hơn phần cố
  /// định + media đó - không chừa khoảng trống trong thẻ, như khung base
  /// Android co theo nội dung.
  ///
  /// Layout khác (Tiny, Small, Card) giữ chiều cao của template. Full trả về
  /// null.
  double? slotHeight({
    required Size screen,
    required double slotWidth,
    double? preferred,
    double maxHeight = double.infinity,
    TargetPlatform? platform,
    double? mediaHeight,
  }) {
    var height =
        preferred ??
        heightForScreen(
          screen.height,
          platform: platform,
          screenWidth: screen.width,
          slotWidth: slotWidth,
        );
    if (height == null) return null;
    final scale = TemplateScale.of(
      slotWidth,
      screenShortestSide: screen.shortestSide,
    );
    final comfortable = minHeight(platform: platform, scale: scale);
    final floor = fitMinHeight(platform: platform);
    if (comfortable == null || floor == null) return height;
    if (preferred == null && mediaHeight != null) {
      final content = _type!
          .contentHeight(
            platform: platform,
            scale: scale,
            mediaHeight: mediaHeight,
          )!
          .ceilToDouble();
      height = math.min(height, content);
    }
    return math.max(
      math.min(math.max(height, comfortable.ceilToDouble()), maxHeight),
      floor,
    );
  }

  final NativeAdSkeletonKind skeletonKind;
  final bool dark;

  String? get collapsedFactoryId => _type?.collapsedType?.factoryId;

  bool get isCollapsible => _type?.collapsedType != null;

  /// Chọn hình dạng shimmer theo type; ID tuỳ biến dùng dạng Small mặc định.
  static NativeAdTemplate forFactory(String? id) {
    final type = NativeAdType.fromFactoryId(id);
    if (type == null) return NativeAdTemplate._custom(id);

    final skeletonKind = switch (type) {
      NativeAdType.tiny1 ||
      NativeAdType.collap1Collapsed ||
      NativeAdType.collap3Collapsed => NativeAdSkeletonKind.tiny,
      NativeAdType.collap2Collapsed
          when defaultTargetPlatform == TargetPlatform.iOS =>
        NativeAdSkeletonKind.tiny,
      NativeAdType.tiny2 ||
      NativeAdType.collap2Collapsed => NativeAdSkeletonKind.tinyCircle,
      NativeAdType.small1 ||
      NativeAdType.small2 ||
      NativeAdType.small4 => NativeAdSkeletonKind.small,
      NativeAdType.small3 => NativeAdSkeletonKind.smallIcon,
      NativeAdType.small5 => NativeAdSkeletonKind.smallIconEnd,
      NativeAdType.big5 ||
      NativeAdType.big6 ||
      NativeAdType.languageStart2 => NativeAdSkeletonKind.bigButtonFirst,
      NativeAdType.big1 ||
      NativeAdType.big2 ||
      NativeAdType.big3 ||
      NativeAdType.big4 ||
      NativeAdType.big7 ||
      NativeAdType.big8 ||
      NativeAdType.big9 => NativeAdSkeletonKind.big,
      NativeAdType.languageStart1 => NativeAdSkeletonKind.big,
      NativeAdType.full1 ||
      NativeAdType.full2 ||
      NativeAdType.full3 ||
      NativeAdType.full4 ||
      NativeAdType.full5 => NativeAdSkeletonKind.full,
      NativeAdType.collap1Expanded ||
      NativeAdType.collap2Expanded ||
      NativeAdType.collap3Expanded => NativeAdSkeletonKind.collapsible,
      NativeAdType.card1 || NativeAdType.card2 => NativeAdSkeletonKind.card,
    };
    return NativeAdTemplate._(
      type,
      skeletonKind,
      dark:
          type == NativeAdType.full4 ||
          type == NativeAdType.full2 &&
              defaultTargetPlatform == TargetPlatform.android,
    );
  }
}

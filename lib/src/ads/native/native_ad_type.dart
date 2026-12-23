import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'template_scale.dart';

/// Các native factory và quy tắc tính chiều cao mặc định trong Flutter.
///
/// Big, Collap dạng mở rộng và Card trên iOS lấy tỷ lệ chiều cao màn hình.
/// Các loại `Full*` dùng toàn bộ vùng hiển thị do màn hình chứa ad quyết định.
///
/// Số đo của mẫu là cỡ ở ô rộng 360; mẫu vẽ ở Kotlin / Swift co giãn theo
/// chiều rộng ô ([TemplateScale]). Truyền `slotWidth` thì chiều cao cố định
/// (Tiny, Small, Card) và phần cố định quanh media nhân theo cùng tỉ lệ.
enum NativeAdType {
  tiny1('Tiny1', 80),
  tiny2('Tiny2', 74),
  small1('Small1', 136, iosHeight: 138),
  small2(
    'Small2',
    138,
    iosHeight: 146,
    iosPadHeight: 166,
    iosUnscaledHeight: 136,
  ),
  small3(
    'Small3',
    136,
    iosHeight: 146,
    iosPadHeight: 166,
    iosUnscaledHeight: 120,
  ),
  small4('Small4', 130, iosHeight: 130),
  // TODO(small5-ios): iOS đang dùng tạm layout Small5 của Android (cao 130),
  // chưa có thiết kế iOS riêng.
  small5('Small5', 130, iosHeight: 130),
  big1('Big1', null, screenHeightFraction: 0.36, iosScreenHeightFraction: 0.42),
  big2('Big2', null, screenHeightFraction: 0.36, iosScreenHeightFraction: 0.42),
  big3('Big3', null, screenHeightFraction: 0.36, iosScreenHeightFraction: 0.39),
  big4('Big4', null, screenHeightFraction: 0.36, iosScreenHeightFraction: 0.39),
  big5('Big5', null, screenHeightFraction: 0.36, iosScreenHeightFraction: 0.36),
  big6('Big6', null, screenHeightFraction: 0.36, iosScreenHeightFraction: 0.42),
  big7('Big7', null, screenHeightFraction: 0.33, iosScreenHeightFraction: 0.39),
  big8('Big8', null, screenHeightFraction: 0.33, iosScreenHeightFraction: 0.39),
  big9('Big9', null, screenHeightFraction: 0.30, iosScreenHeightFraction: 0.36),
  languageStart1('LanguageStart1', null, screenHeightFraction: 0.36),
  languageStart2('LanguageStart2', null, screenHeightFraction: 0.36),
  full1('Full1', null),
  full2('Full2', null),
  full3('Full3', null),
  full4('Full4', null),
  full5('Full5', null),
  collap1Expanded(
    'Collap1Expanded',
    null,
    screenHeightFraction: 0.36,
    iosScreenHeightFraction: 0.42,
  ),
  collap1Collapsed('Collap1Collapsed', 80),
  collap2Expanded(
    'Collap2Expanded',
    null,
    screenHeightFraction: 0.40,
    iosScreenHeightFraction: 0.40,
  ),
  collap2Collapsed('Collap2Collapsed', 74, iosHeight: 80),
  collap3Expanded(
    'Collap3Expanded',
    null,
    screenHeightFraction: 0.33,
    iosScreenHeightFraction: 0.40,
  ),
  collap3Collapsed('Collap3Collapsed', 80),
  card1('Card1', 240, iosScreenHeightFraction: 0.27, iosUnscaledHeight: 120),
  // Height metadata only; the Card2 native factory is not registered yet.
  card2('Card2', null, iosScreenHeightFraction: 0.27);

  const NativeAdType(
    this.factoryId,
    this.height, {
    this.screenHeightFraction,
    this.iosHeight,
    this.iosPadHeight,
    this.iosScreenHeightFraction,
    this.iosUnscaledHeight,
  });

  /// ID đăng ký native factory trên Android/iOS.
  final String factoryId;

  /// Chiều cao cố định tính bằng logical pixel; `null` nếu dùng tỷ lệ hoặc Full.
  final double? height;

  /// Tỷ lệ chiều cao màn hình cho Big và Collap dạng mở rộng.
  final double? screenHeightFraction;

  /// Chiều cao cố định riêng trên iOS cho các layout Small.
  final double? iosHeight;

  /// Chiều cao cố định trên iPad khi không biết chiều rộng ô (gọi
  /// [resolveHeight] không có `slotWidth`). Biết chiều rộng ô thì mẫu iPad
  /// là mẫu iPhone nhân theo [TemplateScale] (tối đa 1,5), như tablet Android.
  final double? iosPadHeight;

  /// Tỷ lệ riêng trên iOS; nếu không khai báo sẽ dùng chiều cao Android.
  final double? iosScreenHeightFraction;

  /// Phần chiều cao mẫu iOS không nhỏ đi khi ô hẹp hơn 360 (tỉ lệ < 1): ảnh
  /// vuông 120 của Small2 / Small3 / Card1 (AdMob đòi media tối thiểu 120×120
  /// cho video, `NativeAdLayouts.squareMedia` giữ mức này), cộng lề trên 16
  /// chừa góc AdChoices với Small2. Tỉ lệ ≥ 1 thì cả mẫu to theo tỉ lệ.
  final double? iosUnscaledHeight;

  /// Chiều cao mặc định theo chiều cao màn hình; Full trả về `null`.
  ///
  /// [slotWidth]: chiều rộng ô sẽ chứa native. Có thì chiều cao cố định
  /// (Tiny, Small, Card) nhân theo [TemplateScale.of] của ô (ô hẹp thấp đi,
  /// tablet cao lên) cho khít mẫu đã co giãn - trừ [iosUnscaledHeight] trên
  /// iOS khi ô hẹp; chiều cao theo tỷ lệ màn hình giữ nguyên.
  double? resolveHeight(
    double screenHeight, {
    TargetPlatform? platform,
    double? screenWidth,
    double? slotWidth,
  }) {
    final ios = (platform ?? defaultTargetPlatform) == TargetPlatform.iOS;
    if (slotWidth != null) {
      final fixed = ios ? iosHeight ?? height : height;
      if (fixed != null) {
        final scale = TemplateScale.of(
          slotWidth,
          screenShortestSide: screenWidth == null
              ? double.infinity
              : math.min(screenWidth, screenHeight),
        );
        final unscaled = ios && scale < 1 ? iosUnscaledHeight ?? 0 : 0;
        return (fixed * scale + unscaled * (1 - scale)).ceilToDouble();
      }
    }
    if (ios) {
      if (screenWidth != null && screenWidth >= 600 && iosPadHeight != null) {
        return iosPadHeight;
      }
      if (iosHeight != null) return iosHeight;
      if (iosScreenHeightFraction != null) {
        return screenHeight * iosScreenHeightFraction!;
      }
    }
    return height ??
        (screenHeightFraction == null
            ? null
            : screenHeight * screenHeightFraction!);
  }

  /// Media nhỏ nhất AdMob chấp nhận (logical pixel).
  static const double minMediaHeight = 120;

  /// Media nhỏ nhất khi mẫu đã thu hết mức ([TemplateScale.minScale]) mà vẫn
  /// không vừa ô, như `LAST_RESORT_MEDIA_DP` của base Android.
  static const double lastResortMediaHeight = 40;

  /// Chiều cao nhỏ nhất để layout có media co giãn (Big, LanguageStart,
  /// Collap mở rộng) giữ media 120: phần cố định nhân [scale] (tỉ lệ của ô,
  /// [TemplateScale.of]) + [minMediaHeight]. Null với layout không có media
  /// co giãn.
  double? minHeight({TargetPlatform? platform, double scale = 1}) {
    final fixed = _fixedHeight(platform);
    return fixed == null ? null : fixed * scale + minMediaHeight;
  }

  /// Chiều cao nội dung khi media cao [mediaHeight] (`media_height_dp` của
  /// style): phần cố định nhân [scale]; media nhân [scale] nhưng không dưới
  /// [minMediaHeight] (AdMob không phân phát ad video vào MediaView nhỏ hơn
  /// 120), như mẫu Kotlin / Swift. Null với layout không có media co giãn.
  double? contentHeight({
    TargetPlatform? platform,
    double scale = 1,
    required double mediaHeight,
  }) {
    final fixed = _fixedHeight(platform);
    return fixed == null
        ? null
        : fixed * scale + math.max(mediaHeight * scale, minMediaHeight);
  }

  /// Chiều cao nhỏ nhất mẫu có media co giãn còn vừa: phần cố định thu tới
  /// [TemplateScale.minScale] (cộng chỗ chừa góc AdChoices không co) + media
  /// [lastResortMediaHeight]. Ô thấp hơn số này thì đáy ad bị cắt. Null với
  /// layout không có media co giãn.
  double? fitMinHeight({TargetPlatform? platform}) {
    final fixed = _fixedHeight(platform);
    return fixed == null
        ? null
        : (fixed * TemplateScale.minScale +
                  _unscaledReserve +
                  lastResortMediaHeight)
              .ceilToDouble();
  }

  /// Phần không thu theo tỉ lệ khi mẫu nhỏ hết mức: lề trên tối thiểu 16 của
  /// thẻ chừa góc AdChoices, chữ tối thiểu, làm tròn.
  static const double _unscaledReserve = 8;

  double? _fixedHeight(TargetPlatform? platform) =>
      (platform ?? defaultTargetPlatform) == TargetPlatform.iOS
      ? _iosFixedHeight
      : _androidFixedHeight;

  /// Tổng phần không co (lề thẻ 13 × 2, tiêu đề, hàng thông tin, CTA, khoảng
  /// cách 8) quanh media co giãn, theo `NativeAdLayouts.kt`. Sửa layout native
  /// thì sửa số này.
  double? get _androidFixedHeight => switch (this) {
    big1 => 144,
    big2 => 104,
    big3 => 138,
    big4 || big5 || big6 => 146,
    big7 || big8 => 110,
    big9 => 82,
    languageStart1 || languageStart2 => 146,
    collap1Expanded => 146,
    collap2Expanded => 182,
    collap3Expanded => 118,
    _ => null,
  };

  /// Như [_androidFixedHeight], theo `NativeAdLayouts.swift`.
  double? get _iosFixedHeight => switch (this) {
    big1 || big2 || big6 || collap1Expanded => 138,
    big3 || big4 || big7 || big8 => 110,
    big5 || big9 => 82,
    languageStart1 || languageStart2 => 146,
    collap2Expanded || collap3Expanded => 118,
    _ => null,
  };

  /// Factory nhỏ tương ứng khi native dạng Collap được thu gọn.
  NativeAdType? get collapsedType => switch (this) {
    NativeAdType.collap1Expanded => NativeAdType.collap1Collapsed,
    NativeAdType.collap2Expanded => NativeAdType.collap2Collapsed,
    NativeAdType.collap3Expanded => NativeAdType.collap3Collapsed,
    _ => null,
  };

  /// Tìm loại native theo factory ID lấy từ Remote Config hoặc placement.
  static NativeAdType? fromFactoryId(String? factoryId) {
    for (final type in values) {
      if (type.factoryId == factoryId) return type;
    }
    return null;
  }
}

/// Factory dự phòng theo vị trí hiển thị khi config không khai báo template.
abstract final class NativeAdFactoryDefaults {
  /// Native placement thông thường.
  static const native = NativeAdType.big1;

  /// Nhánh native của banner khi không dùng layout thu gọn.
  static const bannerNative = NativeAdType.small1;

  /// Nhánh native có thể thu gọn của banner.
  static const expandedCollapse = NativeAdType.collap1Expanded;

  /// Chỉ dùng khi factory lớn không có cặp layout nhỏ.
  static const collapsedCollapse = NativeAdType.small1;

  static const fullScreen = NativeAdType.full1;
  static const languageSmall = NativeAdType.tiny1;
}

import 'dart:math' as math;

import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Bề ngang tối thiểu (dp) khi xin cỡ banner adaptive, như base Android
/// (`coerceAtLeast(320)` trong `BannerAds.kt`).
const int minAnchoredAdaptiveWidth = 320;

/// Cỡ banner `BannerAdSize.anchoredAdaptive` cho ô rộng [width] (dp), dùng
/// chung cho lúc tải banner (`GoogleAdsService`) và lúc tính chiều cao ô
/// (`BannerAdConfig.googleAnchoredAdaptiveHeightForWidth`).
///
/// Theo base Android (`BannerAds.kt`): bề ngang làm tròn xuống để banner không
/// rộng hơn ô, không dưới [minAnchoredAdaptiveWidth], rồi lấy cỡ adaptive
/// thường (`getCurrentOrientationAnchoredAdaptiveBannerAdSize`), khoảng 50–90dp
/// trên điện thoại. Không dùng bản "large": từ google_mobile_ads 9.2.0 bản
/// large tạo banner cao gấp đôi (128dp trên điện thoại); trước đó plugin lỡ
/// tạo banner thường. Plugin 9.3.0 đánh dấu deprecated hàm này (khuyên dùng
/// bản large); giữ bản thường như base (UPDATE_1.0.1.md mục 4).
Future<AnchoredAdaptiveBannerAdSize?> anchoredAdaptiveBannerAdSize(
  double width,
) {
  final widthDp = math.max(width.floor(), minAnchoredAdaptiveWidth);
  // ignore: deprecated_member_use
  return AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(widthDp);
}

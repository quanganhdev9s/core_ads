import 'dart:math' as math;

/// Tỉ lệ của một mẫu native theo ô chứa, như `TemplateScale` của base Android.
///
/// Mọi số đo của mẫu native (chiều cao ô Tiny / Small / Card, phần cố định
/// quanh media, chữ, nút, padding, style của config như `cta_height_dp`) là cỡ
/// ở ô chuẩn rộng [refWidth]; ô rộng / hẹp hơn thì cả mẫu to / nhỏ theo. Mẫu
/// vẽ ở Kotlin / Swift (`TemplateScale.kt`, `TemplateScale.swift`) dùng cùng
/// công thức; phía Dart dùng để tính chiều cao ô và cho khung chờ (shimmer)
/// cùng cỡ với ad sẽ hiện.
abstract final class TemplateScale {
  /// Chiều rộng ô chuẩn (logical pixel).
  static const double refWidth = 360;

  /// Chiều cao chuẩn của mẫu Full: màn thấp / máy ngang thì mẫu nhỏ theo.
  static const double refFullHeight = 640;

  static const double minScale = 0.7;
  static const double maxScale = 1.5;

  /// Cạnh ngắn chuẩn của thẻ cho padding viền thẻ.
  static const double refShortSide = 300;

  /// Padding viền thẻ không nhỏ hơn tỉ lệ này của cỡ thiết kế.
  static const double minSpacing = 0.5;

  /// Chữ không nhỏ hơn mức này dù tỉ lệ nhỏ.
  static const double minTextSize = 9;

  static const double _shrinkStep = 0.97;
  static const double _growBelow = 0.92;
  static const double _maxFixedShare = 0.9;

  /// Tỉ lệ cho ô rộng [width], không to hơn tỉ lệ theo cạnh ngắn của màn
  /// [screenShortestSide] (máy xoay ngang: dải native rộng cả màn vẫn giữ cỡ
  /// như máy dọc; tablet mới to hơn).
  ///
  /// - Mẫu Full ([full]): theo cả rộng lẫn [height] (lấy chiều nhỏ hơn).
  /// - Mẫu trong ô cao cố định ([height] khác null): đo ở tỉ lệ [current] mà
  ///   nội dung cao [contentHeight] hơn ô thì nhỏ thêm cho vừa, không to hơn
  ///   tỉ lệ theo chiều rộng. Phần cao [fixed] của nội dung không co theo tỉ
  ///   lệ (media ở mức sàn 120).
  ///
  /// Kết quả luôn trong [[minScale], [maxScale]].
  static double of(
    double width, {
    double screenShortestSide = double.infinity,
    double? height,
    bool full = false,
    double current = 1,
    double? contentHeight,
    double fixed = 0,
    double minScale = TemplateScale.minScale,
  }) {
    if (width <= 0 || !width.isFinite) {
      return current.clamp(minScale, maxScale).toDouble();
    }
    var scale = math.min(width, screenShortestSide) / refWidth;
    if (full && height != null && height > 0) {
      scale = math.min(scale, height / refFullHeight);
    }
    if (!full &&
        height != null &&
        height > 0 &&
        contentHeight != null &&
        contentHeight > 0) {
      final fixedPart = fixed
          .clamp(0, math.min(height, contentHeight) * _maxFixedShare)
          .toDouble();
      final fit = current * (height - fixedPart) / (contentHeight - fixedPart);
      if (contentHeight > height) {
        scale = math.min(math.min(scale, fit), current * _shrinkStep);
      } else if (contentHeight > height * _growBelow) {
        scale = math.min(scale, current);
      } else {
        scale = math.min(scale, fit);
      }
    }
    return scale.clamp(minScale, maxScale).toDouble();
  }

  /// Tỉ lệ cho padding viền thẻ: theo phần trăm cạnh ngắn [shortSide] của
  /// thẻ, không lớn hơn [scale], không nhỏ hơn [minSpacing]. Chưa biết cạnh
  /// ngắn (≤ 0) thì dùng [scale].
  static double spacing(double scale, double shortSide) {
    if (shortSide <= 0) return scale;
    return math.max(
      math.min(scale, shortSide / refShortSide),
      math.min(minSpacing, scale),
    );
  }

  /// Hai tỉ lệ coi như bằng nhau (khỏi đo lại vì sai số làm tròn).
  static bool same(double a, double b) => (a - b).abs() < 0.02 * math.max(a, b);

  /// Cỡ chữ sau khi nhân tỉ lệ, không nhỏ hơn [minTextSize] (chữ gốc nhỏ hơn
  /// mức đó thì giữ nguyên).
  static double textSize(double origin, double scale) =>
      math.max(origin * scale, math.min(origin, minTextSize));
}

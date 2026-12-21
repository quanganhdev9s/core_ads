import CoreGraphics

/// Tỉ lệ của một mẫu native theo ô chứa, chép từ `TemplateScale` của base
/// Android (cùng công thức với `TemplateScale.kt` và
/// `lib/src/ads/native/template_scale.dart`). Mọi số đo của mẫu (layout,
/// style của config như `cta_height_dp`) là cỡ ở ô chuẩn rộng `refWidth`; ô
/// rộng / hẹp hơn thì cả mẫu to / nhỏ theo. Hàm thuần — `TemplateScaler` áp
/// kết quả lên cây view.
enum TemplateScale {
  static let refWidth: CGFloat = 360
  /// Chiều cao chuẩn của mẫu Full: màn thấp / máy ngang thì mẫu nhỏ theo.
  static let refFullHeight: CGFloat = 640
  static let minScale: CGFloat = 0.7
  static let maxScale: CGFloat = 1.5
  /// Cạnh ngắn chuẩn của thẻ cho padding viền thẻ.
  static let refShortSide: CGFloat = 300
  /// Padding viền thẻ không nhỏ hơn tỉ lệ này của cỡ thiết kế.
  static let minSpacing: CGFloat = 0.5
  /// Chữ không nhỏ hơn mức này dù tỉ lệ nhỏ.
  static let minTextSize: CGFloat = 9

  private static let shrinkStep: CGFloat = 0.97
  private static let growBelow: CGFloat = 0.92
  private static let maxFixedShare: CGFloat = 0.9

  /// Tỉ lệ cho ô rộng [width], không to hơn tỉ lệ theo cạnh ngắn của màn
  /// [screenShortestSide] (máy ngang giữ cỡ như máy dọc; iPad mới to hơn).
  /// - Mẫu Full ([full]): theo cả rộng lẫn [height] (chiều nhỏ hơn).
  /// - Ô cao cố định ([height]): đo ở tỉ lệ [current] mà nội dung cao
  ///   [contentHeight] hơn ô thì nhỏ thêm cho vừa, không to hơn tỉ lệ theo
  ///   chiều rộng. Phần cao [fixed] của nội dung (media ở mức sàn 120) không
  ///   co theo tỉ lệ.
  static func of(
    width: CGFloat,
    screenShortestSide: CGFloat = .greatestFiniteMagnitude,
    height: CGFloat? = nil,
    full: Bool = false,
    current: CGFloat = 1,
    contentHeight: CGFloat? = nil,
    fixed: CGFloat = 0,
    minScale: CGFloat = TemplateScale.minScale
  ) -> CGFloat {
    guard width > 0 else { return clamp(current, minScale) }
    var scale = min(width, screenShortestSide) / refWidth
    if full, let height, height > 0 { scale = min(scale, height / refFullHeight) }
    if !full, let height, height > 0, let contentHeight, contentHeight > 0 {
      let fixedPart = max(0, min(fixed, min(height, contentHeight) * maxFixedShare))
      let fit = current * (height - fixedPart) / (contentHeight - fixedPart)
      if contentHeight > height {
        // Còn tràn: nhỏ đi ít nhất một bước (chữ tối thiểu, lề chừa AdChoices
        // không co làm phép chia ước thiếu).
        scale = min(scale, fit, current * shrinkStep)
      } else if contentHeight > height * growBelow {
        // Gần kín ô: giữ nguyên, không to lại rồi tràn rồi nhỏ lại mãi.
        scale = min(scale, current)
      } else {
        scale = min(scale, fit)
      }
    }
    return clamp(scale, minScale)
  }

  /// Tỉ lệ cho padding viền thẻ: theo phần trăm cạnh ngắn [shortSide] của
  /// thẻ, không lớn hơn [scale], không nhỏ hơn `minSpacing`.
  static func spacing(_ scale: CGFloat, shortSide: CGFloat) -> CGFloat {
    guard shortSide > 0 else { return scale }
    return max(min(scale, shortSide / refShortSide), min(minSpacing, scale))
  }

  /// Hai tỉ lệ coi như bằng nhau (khỏi đo lại vì sai số làm tròn).
  static func same(_ a: CGFloat, _ b: CGFloat) -> Bool {
    abs(a - b) < 0.02 * max(a, b)
  }

  /// Cỡ chữ sau khi nhân tỉ lệ, không nhỏ hơn `minTextSize` (chữ gốc nhỏ hơn
  /// mức đó thì giữ nguyên).
  static func textSize(_ origin: CGFloat, _ scale: CGFloat) -> CGFloat {
    max(origin * scale, min(origin, minTextSize))
  }

  private static func clamp(_ value: CGFloat, _ minScale: CGFloat) -> CGFloat {
    min(max(value, minScale), maxScale)
  }
}

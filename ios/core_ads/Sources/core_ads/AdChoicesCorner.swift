import GoogleMobileAds
import UIKit

/// Chỗ đặt biểu tượng AdChoices ("i") của một mẫu native.
enum AdChoicesSpot {
  /// Ô riêng trong hàng, cạnh nút CTA (dải compact có nút chữ): thẻ không
  /// phải chừa góc.
  case inline
  /// Góc trên trái của thẻ; phần tử đầu thẻ là media hoặc không chạm góc nên
  /// nội dung không lùi.
  case corner
  /// Góc trên trái của thẻ; nội dung lùi xuống để phần tử đầu thẻ không nằm
  /// dưới biểu tượng.
  case cornerReserve
}

/// Biểu tượng AdChoices như base Android: luôn ở góc trên trái, góc trên phải
/// để cho nút X / Next / thu gọn mà widget Flutter vẽ đè lên native. Mặc định
/// SDK đặt biểu tượng ở góc trên phải của `NativeAdView`; mẫu tự đặt
/// `AdChoicesView` (gán trước khi gắn ad) để SDK vẽ vào ô này.
///
/// - Mẫu có media ở đầu thẻ: biểu tượng đè lên góc media, nội dung không lùi.
/// - Mẫu khác: lề trên của nội dung tối thiểu `topInset` để phần tử đầu thẻ
///   không nằm dưới biểu tượng. Ô Flutter giữ nguyên chiều cao: mẫu cao cố
///   định thì phần lùi lấy vào lề dưới (trên 16, dưới 10), mẫu có media co
///   giãn thì media co lại.
/// - Dải compact có nút chữ (Tiny1, dải thu gọn của Collap): ô AdChoices cạnh
///   nút CTA.
enum AdChoicesCorner {
  /// Cỡ ô AdChoices; SDK vẽ biểu tượng khoảng 15pt.
  static let size: CGFloat = 16
  /// Lề trên tối thiểu của nội dung thẻ chừa góc AdChoices.
  static let topInset: CGFloat = 16

  static func spot(_ template: NativeAdTemplate) -> AdChoicesSpot {
    switch template {
    case .tiny1, .collap1Collapsed, .collap2Collapsed, .collap3Collapsed:
      return .inline
    // Phần tử đầu thẻ (hàng thông tin, chữ, nút CTA, tiêu đề) nằm ngay góc
    // trên trái.
    case .small1, .small2, .small4, .small5,
      .big1, .big2, .big3, .big4, .big6, .big7, .big8,
      .languageStart2, .collap2Expanded, .collap3Expanded:
      return .cornerReserve
    // Media ở đầu thẻ (Small3, Big5, Big9, LanguageStart1, Collap1Expanded),
    // media căn giữa nên góc trống (Card1), icon căn giữa hàng nên nằm dưới góc
    // (Tiny2), mẫu Full sát mép và nhãn "Ad" đã dời khỏi góc.
    default:
      return .corner
    }
  }

  static func view() -> AdChoicesView {
    let view = AdChoicesView()
    view.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      view.widthAnchor.constraint(equalToConstant: size),
      view.heightAnchor.constraint(equalToConstant: size),
    ])
    return view
  }

  /// Đặt [view] ở góc trên trái của [root], trên nội dung.
  static func addToCorner(_ view: AdChoicesView, in root: NativeAdView) {
    root.addSubview(view)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(
        equalTo: root.leadingAnchor, constant: NativeAdDesign.assetEdgeInset),
      view.topAnchor.constraint(
        equalTo: root.topAnchor, constant: NativeAdDesign.assetEdgeInset),
    ])
  }

  /// Lề dưới nhỏ nhất khi lấy bớt cho phần đã lùi (thẻ mặc định: trên 16,
  /// dưới 10).
  static let minBottomInset: CGFloat = 10

  /// Lùi [content] (view ghim vào [root]) xuống tối thiểu `topInset`. Gọi sau
  /// khi áp style (`card_padding_dp` đã vào ràng buộc). [fixedHeight]: nội dung
  /// cao cố định trong ô Flutter vừa khít (Small): phần lùi lấy vào
  /// lề dưới (không xuống dưới `minBottomInset` trừ khi vốn đã nhỏ hơn) để không
  /// tràn ô. Mẫu có media co giãn giữ lề dưới, media co lại.
  static func reserve(_ content: UIView, in root: NativeAdView, fixedHeight: Bool) {
    let pins = root.constraints.filter {
      $0.firstItem as? UIView === content && $0.secondItem as? UIView === root
    }
    guard let top = pins.first(where: { $0.firstAttribute == .top }) else { return }
    let extra = topInset - top.constant
    guard extra > 0 else { return }
    top.constant = topInset
    guard fixedHeight,
      let bottom = pins.first(where: { $0.firstAttribute == .bottom }) else { return }
    let inset = -bottom.constant
    bottom.constant = -max(inset - extra, min(inset, minBottomInset))
  }
}

/// `NativeAdView` của các mẫu package. Thẻ bo góc thường cắt nội dung theo góc
/// bo (`clipsToBounds`) và vẽ viền bằng `layer.border` (luôn nằm trên mọi view
/// con). Có ô AdChoices ở góc thì:
/// - cắt bằng mask: hình thẻ bo góc cộng ô AdChoices, nên biểu tượng đè lên góc
///   bo như base Android, phần nằm ngoài thẻ vẫn bị cắt như trước;
/// - viền vẽ ở lớp dưới cùng, nên biểu tượng nằm trên viền như Android.
final class CoreAdsNativeAdView: NativeAdView {
  /// Co giãn mẫu theo ô (`NativeAdLayouts.render` gán mỗi lần dựng mẫu).
  var scaler: TemplateScaler?

  /// Ô AdChoices đặt ở góc thẻ (`AdChoicesCorner.addToCorner`); nil khi mẫu
  /// không có ô ở góc (Tiny1: ô nằm cạnh nút CTA). Gán ở mỗi lần dựng mẫu,
  /// sau `NativeAdDesign.card`: viền lấy lại từ `layer.border` của lần dựng này.
  weak var cornerAdChoices: UIView? {
    didSet {
      outlineWidth = 0
      outlineColor = nil
      setNeedsLayout()
    }
  }

  private let outline = CAShapeLayer()
  private var outlineWidth: CGFloat = 0
  private var outlineColor: CGColor?

  override func layoutSubviews() {
    // Nhân cỡ mẫu theo ô trước lượt dựng: lượt dựng đầu đã đúng cỡ.
    scaler?.update(self)
    super.layoutSubviews()
    if scaler?.balanceChoicesTop(self) == true {
      setNeedsLayout()
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    let radius = layer.cornerRadius
    guard let box = cornerAdChoices, box.superview === self, radius > 0 else {
      // Giữ cách cắt và viền của NativeAdDesign.card / style.
      layer.mask = nil
      outline.removeFromSuperlayer()
      return
    }
    let path = UIBezierPath(roundedRect: bounds, cornerRadius: radius)
    path.append(UIBezierPath(rect: box.frame))
    let mask = layer.mask as? CAShapeLayer ?? CAShapeLayer()
    mask.frame = bounds
    mask.path = path.cgPath
    layer.mask = mask
    clipsToBounds = false

    // card() / style đặt viền vào layer.border ở mỗi lần dựng mẫu: chuyển sang
    // lớp dưới cùng.
    if layer.borderWidth > 0 {
      outlineWidth = layer.borderWidth
      outlineColor = layer.borderColor
      layer.borderWidth = 0
    }
    guard outlineWidth > 0, let outlineColor else {
      outline.removeFromSuperlayer()
      return
    }
    let inset = outlineWidth / 2
    outline.frame = bounds
    outline.path = UIBezierPath(
      roundedRect: bounds.insetBy(dx: inset, dy: inset),
      cornerRadius: max(radius - inset, 0)
    ).cgPath
    outline.fillColor = nil
    outline.strokeColor = outlineColor
    outline.lineWidth = outlineWidth
    if outline.superlayer !== layer { layer.insertSublayer(outline, at: 0) }
  }
}

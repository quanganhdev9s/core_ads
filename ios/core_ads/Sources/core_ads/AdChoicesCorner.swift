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

/// Biểu tượng AdChoices như base Android: ở góc trên trái, góc trên phải để cho
/// nút X / Next / thu gọn mà widget Flutter vẽ đè lên native (trái / phải tuyệt
/// đối, không lật theo ngôn ngữ RTL vì các nút đó cũng không lật). Riêng
/// Collap1Expanded có nút X ở góc trái nên biểu tượng ở góc phải. Mặc định
/// SDK đặt biểu tượng ở góc trên phải của `NativeAdView`; mẫu tự đặt
/// `AdChoicesView` (gán trước khi gắn ad). SDK chỉ vẽ vào ô này khi ad cho phép;
/// ad khác thì biểu tượng được dời về ô (xem `CoreAdsNativeAdView`).
///
/// - Thẻ bo góc: ô nằm sau phần bo, trên đoạn thẳng của mép trên, thẳng hàng
///   với nội dung thẻ. Mẫu Full không bo: ô ở sát góc.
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

  /// Đặt [view] ở góc trên của [root], trên nội dung. Trả về ràng buộc cạnh bên:
  /// `CoreAdsNativeAdView` dời ô qua khỏi phần bo góc của thẻ.
  static func addToCorner(
    _ view: AdChoicesView, in root: NativeAdView, template: NativeAdTemplate
  ) -> NSLayoutConstraint {
    root.addSubview(view)
    // Collap1Expanded: nút X (vùng bấm 40) nằm góc trái (AdsCollapsibleNative).
    let side = template == .collap1Expanded
      ? view.rightAnchor.constraint(equalTo: root.rightAnchor)
      : view.leftAnchor.constraint(equalTo: root.leftAnchor)
    NSLayoutConstraint.activate([
      side,
      view.topAnchor.constraint(
        equalTo: root.topAnchor, constant: NativeAdDesign.assetEdgeInset),
    ])
    return side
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

/// `NativeAdView` của các mẫu package, giữ biểu tượng AdChoices ở đúng ô của
/// mẫu:
/// - ô ở góc thẻ nằm sau phần bo góc (đổi theo tỉ lệ mẫu, `card_corner_dp`);
/// - biểu tượng SDK tự đặt ở góc trên phải được dời về ô.
///
/// Có ô ở góc thì viền thẻ vẽ ở lớp dưới cùng thay cho `layer.border` (luôn nằm
/// trên mọi view con), nên biểu tượng nằm trên viền như Android.
final class CoreAdsNativeAdView: NativeAdView {
  /// Co giãn mẫu theo ô (`NativeAdLayouts.render` gán mỗi lần dựng mẫu).
  var scaler: TemplateScaler?

  /// Cạnh bên của ô AdChoices ở góc thẻ (`AdChoicesCorner.addToCorner`); nil khi
  /// ô nằm cạnh nút CTA (Tiny1). Gán ở mỗi lần dựng mẫu, sau
  /// `NativeAdDesign.card`: viền lấy lại từ `layer.border` của lần dựng này.
  weak var cornerSide: NSLayoutConstraint? {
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
    avoidRoundedCorner()
    super.layoutSubviews()
    if scaler?.balanceChoicesTop(self) == true {
      setNeedsLayout()
    }
    moveSdkIcon()
    drawOutline()
  }

  /// Dời ô ở góc ra khỏi phần bo: nằm trên đoạn thẳng của mép trên, thẳng hàng
  /// với nội dung thẻ. Mẫu Full không bo góc: giữ ở sát góc.
  private func avoidRoundedCorner() {
    guard let side = cornerSide else { return }
    let radius = layer.cornerRadius
    var inset = NativeAdDesign.assetEdgeInset
    if radius > 0 {
      let content = constraints.first {
        $0.firstItem === subviews.first && $0.secondItem === self
          && $0.firstAttribute == .leading
      }
      inset = max(radius, content?.constant ?? 0)
    }
    side.constant = side.firstAttribute == .right ? -inset : inset
  }

  /// Dời biểu tượng SDK tự đặt về ô của mẫu. SDK chỉ vẽ vào `adChoicesView` khi
  /// ad cho phép (`allow_pub_rendered_attribution`); ad khác thì SDK gắn biểu
  /// tượng thẳng vào `NativeAdView`, ghim ở góc trên phải. Dời bằng `transform`
  /// (không đổi ràng buộc của SDK, vẫn bấm được). SDK đổi cấu trúc thì biểu
  /// tượng chỉ về lại góc mặc định.
  private func moveSdkIcon() {
    guard let box = adChoicesView, let parent = box.superview, let icon = sdkIcon(box) else {
      return
    }
    // Ô cạnh nút CTA nằm sâu trong hàng: dựng xong hàng mới biết vị trí.
    subviews.first?.layoutIfNeeded()
    let target = parent.convert(box.center, to: self)
    icon.transform = CGAffineTransform(
      translationX: target.x - icon.center.x, y: target.y - icon.center.y
    )
  }

  /// Biểu tượng SDK tự đặt: view SDK ghim vào đúng một góc (hai cạnh) của
  /// `NativeAdView`; các lớp phủ khác của SDK ghim cả bốn cạnh. nil khi SDK đã vẽ
  /// vào [box] hoặc ad không có biểu tượng (ad test).
  private func sdkIcon(_ box: UIView) -> UIView? {
    subviews.dropFirst().first { view in
      view !== box
        && constraints.filter { $0.firstItem === view || $0.secondItem === view }.count == 2
    }
  }

  private func drawOutline() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    let radius = layer.cornerRadius
    guard cornerSide != nil, radius > 0 else {
      // Giữ viền của NativeAdDesign.card / style.
      outline.removeFromSuperlayer()
      return
    }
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

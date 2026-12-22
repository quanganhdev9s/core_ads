import CoreText
import GoogleMobileAds
import UIKit

/// Shared, explicit WaveZ native ad tokens. They do not resolve through iOS appearance colors.
enum NativeAdDesign {
  static let background = UIColor(hex: 0xFFFFFF)
  static let outline = UIColor(hex: 0xEBEBEB)
  static let title = UIColor(hex: 0x202020)
  static let body = UIColor(hex: 0x585858)
  static let darkBackground = UIColor(hex: 0x1B1B1B)
  static let darkTitle = UIColor(hex: 0xFBFBFB)
  static let darkBody = UIColor(hex: 0xCACACA)
  static let cta = UIColor(hex: 0x017FE6)
  static let languageStartUnselectedCta = UIColor(hex: 0x7E2D96)
  static let badge = UIColor(hex: 0xF8C600)
  static let star = UIColor(hex: 0xEBBC00)

  static let cardRadius: CGFloat = 12
  static let cardInset: CGFloat = 13 // 1pt outline + 12pt design padding
  static let gap: CGFloat = 8
  static let iconSize: CGFloat = 48
  static let buttonHeight: CGFloat = 48
  static let ctaFontSize: CGFloat = 14
  static let ctaLineHeight: CGFloat = 20
  static let ctaPaddingHorizontal: CGFloat = 16
  // CTA thấp ôm theo chữ của Small5.
  static let smallButtonHeight: CGFloat = 40
  static let mediaRadius: CGFloat = 8

  /// Smallest gap between an asset view and the native ad view edge: one pixel.
  /// The AdMob validator checks each asset frame (in ad view coordinates)
  /// against the ad view frame converted to the window. While a Flutter route
  /// transition moves the platform view, that converted width can come out one
  /// ulp short (401.99999999999994 for 402), so an asset flush with the edge is
  /// reported as "Advertiser assets outside native ad view".
  static var assetEdgeInset: CGFloat { 1 / UIScreen.main.scale }

  static func card(_ view: UIView, dark: Bool = false, fullScreen: Bool = false) {
    view.backgroundColor = dark ? darkBackground : background
    view.layer.cornerRadius = fullScreen ? 0 : cardRadius
    view.layer.borderWidth = dark || fullScreen ? 0 : 1
    view.layer.borderColor = dark || fullScreen ? nil : outline.cgColor
    view.clipsToBounds = true
  }

  static func font(_ size: CGFloat, medium: Bool = false) -> UIFont {
    _ = registerFont
    return UIFont(name: medium ? "Roboto-Medium" : "Roboto-Regular", size: size)
      ?? UIFont.systemFont(ofSize: size, weight: medium ? .medium : .regular)
  }

  static func image(_ name: String) -> UIImage? {
    guard let path = resourceBundle.path(forResource: name, ofType: "png"),
      let image = UIImage(contentsOfFile: path), let cgImage = image.cgImage
    else { return nil }
    return UIImage(cgImage: cgImage, scale: 3, orientation: .up)
  }

  private static var resourceBundle: Bundle {
    #if SWIFT_PACKAGE
    Bundle.module
    #else
    let bundle = Bundle(for: CoreAdsNativeFactory.self)
    return bundle.url(forResource: "core_ads", withExtension: "bundle")
      .flatMap(Bundle.init(url:)) ?? bundle
    #endif
  }

  private static let registerFont: Void = {
    let url = resourceBundle.url(
      forResource: "Roboto-VariableFont_wdth_wght", withExtension: "ttf"
    )
    if let url {
      CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
  }()

  /// [topAligned]: chữ bám mép trên khi ô cao hơn số dòng chữ (như TextView
  /// Android); UILabel mặc định căn giữa theo chiều dọc.
  static func label(
    _ value: String?, size: CGFloat, medium: Bool, color: UIColor,
    lines: Int = 1, lineHeight: CGFloat, topAligned: Bool = false
  ) -> UILabel {
    let label = topAligned ? NativeAdTopAlignedLabel() : UILabel()
    label.font = font(size, medium: medium)
    label.textColor = color
    label.numberOfLines = lines
    label.lineBreakMode = .byTruncatingTail
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    label.adjustsFontForContentSizeCategory = false
    if let value {
      let paragraph = NSMutableParagraphStyle()
      paragraph.minimumLineHeight = lineHeight
      paragraph.maximumLineHeight = lineHeight
      paragraph.lineBreakMode = .byTruncatingTail
      label.attributedText = NSAttributedString(
        string: value,
        attributes: [.font: label.font as Any, .foregroundColor: color, .paragraphStyle: paragraph]
      )
    }
    return label
  }

  static func badgeLabel() -> UILabel {
    let label = NativeAdInsetLabel(insets: UIEdgeInsets(top: 2, left: 4, bottom: 2, right: 4))
    label.font = font(10, medium: true)
    label.text = "Ad"
    label.textColor = background
    label.textAlignment = .center
    label.backgroundColor = badge
    label.layer.cornerRadius = 4
    label.clipsToBounds = true
    label.setContentHuggingPriority(.required, for: .horizontal)
    label.setContentCompressionResistancePriority(.required, for: .horizontal)
    return label
  }

  static func stack(_ axis: NSLayoutConstraint.Axis, spacing: CGFloat = 0) -> UIStackView {
    let stack = UIStackView()
    stack.axis = axis
    stack.spacing = spacing
    stack.alignment = .fill
    stack.distribution = .fill
    stack.translatesAutoresizingMaskIntoConstraints = false
    return stack
  }

  static func pin(_ child: UIView, to parent: UIView, inset: CGFloat = 0) {
    child.translatesAutoresizingMaskIntoConstraints = false
    parent.addSubview(child)
    NSLayoutConstraint.activate([
      child.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: inset),
      child.trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -inset),
      child.topAnchor.constraint(equalTo: parent.topAnchor, constant: inset),
      child.bottomAnchor.constraint(equalTo: parent.bottomAnchor, constant: -inset),
    ])
  }

  static func height(_ view: UIView, _ value: CGFloat) {
    view.translatesAutoresizingMaskIntoConstraints = false
    view.heightAnchor.constraint(equalToConstant: value).isActive = true
  }
}

private extension UIColor {
  convenience init(hex: UInt32) {
    self.init(
      red: CGFloat((hex >> 16) & 0xFF) / 255,
      green: CGFloat((hex >> 8) & 0xFF) / 255,
      blue: CGFloat(hex & 0xFF) / 255,
      alpha: 1
    )
  }
}

/// Nhãn có lề trong (nhãn "Ad"); `TemplateScaler` nhân [insets] theo tỉ lệ.
final class NativeAdInsetLabel: UILabel {
  var insets: UIEdgeInsets {
    didSet { invalidateIntrinsicContentSize() }
  }

  init(insets: UIEdgeInsets) {
    self.insets = insets
    super.init(frame: .zero)
  }

  required init?(coder: NSCoder) { return nil }

  override var intrinsicContentSize: CGSize {
    let size = super.intrinsicContentSize
    return CGSize(
      width: size.width + insets.left + insets.right,
      height: size.height + insets.top + insets.bottom
    )
  }

  override func drawText(in rect: CGRect) {
    super.drawText(in: rect.inset(by: insets))
  }
}

/// A single set of ad asset views, composed by the selected layout.
final class NativeAdElements {
  let ad: NativeAd
  let headline: UILabel
  let body: UILabel
  private(set) var iconView: UIImageView?
  private(set) var mediaView: MediaView?
  private(set) var callToActionView: UIView?
  private(set) var callToActionHeightConstraint: NSLayoutConstraint?
  private(set) var starRatingView: UIView?
  private(set) var adChoicesView: AdChoicesView?

  init(ad: NativeAd, dark: Bool) {
    self.ad = ad
    headline = NativeAdDesign.label(
      ad.headline, size: 14, medium: true,
      color: dark ? NativeAdDesign.darkTitle : NativeAdDesign.title,
      lineHeight: 20
    )
    body = NativeAdDesign.label(
      ad.body, size: 12, medium: false,
      color: dark ? NativeAdDesign.darkBody : NativeAdDesign.body,
      lines: 2, lineHeight: 16, topAligned: true
    )
    body.isHidden = ad.body?.isEmpty ?? true
  }

  func icon(size: CGFloat = NativeAdDesign.iconSize) -> UIImageView {
    let view = UIImageView(image: ad.icon?.image)
    view.contentMode = .scaleAspectFill
    view.layer.cornerRadius = size == 96 ? 16 : 8
    view.clipsToBounds = true
    view.isHidden = ad.icon?.image == nil
    NativeAdDesign.height(view, size)
    view.widthAnchor.constraint(equalToConstant: size).isActive = true
    iconView = view
    return view
  }

  func media() -> MediaView {
    let view = NativeAdMediaView()
    view.mediaContent = ad.mediaContent
    // Match Android FIT_CENTER so the full ad image stays visible in every slot.
    view.contentMode = .scaleAspectFit
    view.isOpaque = false
    view.clipsToBounds = true
    mediaView = view
    return view
  }

  /// Ô SDK vẽ biểu tượng AdChoices; mẫu đặt nó ở góc trên trái hoặc cạnh CTA
  /// (xem `AdChoicesCorner`).
  func adChoices() -> AdChoicesView {
    if let adChoicesView { return adChoicesView }
    let view = AdChoicesCorner.view()
    adChoicesView = view
    return view
  }

  /// [height]: chiều cao nút (mặc định 48; Small5 dùng 40).
  func button(
    circle: Bool = false, height: CGFloat = NativeAdDesign.buttonHeight
  ) -> UIButton {
    let button = NativeAdCtaButton(type: .custom)
    if !circle {
      button.contentEdgeInsets = UIEdgeInsets(
        top: 0, left: NativeAdDesign.ctaPaddingHorizontal,
        bottom: 0, right: NativeAdDesign.ctaPaddingHorizontal
      )
    }
    button.backgroundColor = NativeAdDesign.cta
    // Bo hai đầu; CALayer không tự kẹp bán kính về nửa chiều cao như Android.
    button.layer.cornerRadius = min(24, height / 2)
    button.clipsToBounds = true
    button.isUserInteractionEnabled = false // Google Mobile Ads handles clicks on registered asset views.
    button.isHidden = ad.callToAction?.isEmpty ?? true
    button.accessibilityLabel = ad.callToAction
    button.contentHorizontalAlignment = .center
    button.contentVerticalAlignment = .center
    button.titleLabel?.numberOfLines = 1
    button.titleLabel?.lineBreakMode = .byTruncatingTail
    button.titleLabel?.adjustsFontSizeToFitWidth = false
    if circle {
      button.setImage(NativeAdDesign.image("ad_arrow_3x"), for: .normal)
    } else {
      let paragraph = NSMutableParagraphStyle()
      paragraph.minimumLineHeight = NativeAdDesign.ctaLineHeight
      paragraph.maximumLineHeight = NativeAdDesign.ctaLineHeight
      paragraph.alignment = .center
      paragraph.lineBreakMode = .byTruncatingTail
      button.setAttributedTitle(NSAttributedString(
        string: ad.callToAction ?? "",
        attributes: [
          .font: NativeAdDesign.font(NativeAdDesign.ctaFontSize, medium: true),
          .foregroundColor: NativeAdDesign.background,
          .paragraphStyle: paragraph,
        ]
      ), for: .normal)
    }
    button.translatesAutoresizingMaskIntoConstraints = false
    let heightConstraint = button.heightAnchor.constraint(equalToConstant: height)
    heightConstraint.isActive = true
    callToActionHeightConstraint = heightConstraint
    callToActionView = button
    return button
  }

  func textColumn(
    badgeInTitle: Bool = true, meta: NativeAdMeta = .none,
    showBody: Bool = true, bodyLines: Int = 1
  ) -> UIStackView {
    let column = NativeAdDesign.stack(.vertical, spacing: 2)
    body.numberOfLines = bodyLines
    let titleRow = NativeAdDesign.stack(.horizontal, spacing: 4)
    titleRow.alignment = .center
    if badgeInTitle { titleRow.addArrangedSubview(NativeAdDesign.badgeLabel()) }
    titleRow.addArrangedSubview(headline)
    NativeAdDesign.height(titleRow, 20)
    column.addArrangedSubview(titleRow)
    if meta != .none { column.addArrangedSubview(metaRow(meta)) }
    if showBody {
      NativeAdDesign.height(body, CGFloat(bodyLines) * 16)
      column.addArrangedSubview(body)
    }
    return column
  }

  func infoRow(
    iconSize: CGFloat = NativeAdDesign.iconSize,
    badgeInTitle: Bool = true, meta: NativeAdMeta = .none,
    showBody: Bool = true, bodyLines: Int = 1
  ) -> UIStackView {
    let row = NativeAdDesign.stack(.horizontal, spacing: NativeAdDesign.gap)
    row.alignment = .top
    row.addArrangedSubview(icon(size: iconSize))
    row.addArrangedSubview(textColumn(
      badgeInTitle: badgeInTitle, meta: meta,
      showBody: showBody, bodyLines: bodyLines
    ))
    return row
  }

  private func metaRow(_ style: NativeAdMeta) -> UIStackView {
    let row = NativeAdDesign.stack(.horizontal, spacing: 6)
    row.alignment = .center
    if style == .badge || style == .badgeStarsFree {
      row.addArrangedSubview(NativeAdDesign.badgeLabel())
    }
    if style == .stars || style == .badgeStarsFree {
      let rating = ad.starRating?.intValue ?? 0
      let stars = NativeAdDesign.stack(.horizontal)
      stars.isHidden = rating == 0
      for _ in 0..<max(0, min(rating, 5)) {
        let star = UIImageView(image: NativeAdDesign.image("ad_star_3x"))
        star.contentMode = .scaleAspectFit
        stars.addArrangedSubview(star)
        star.widthAnchor.constraint(equalToConstant: 14).isActive = true
      }
      NativeAdDesign.height(stars, 14)
      row.addArrangedSubview(stars)
      starRatingView = stars
    }
    // Chữ FREE theo Figma chỉ hiện khi app trong ad miễn phí (AdPrice); app
    // trả phí / ad không phải app thì ẩn.
    if style == .badgeStarsFree && AdPrice.isFree(ad.price) {
      row.addArrangedSubview(NativeAdDesign.label(
        "FREE", size: 10, medium: true,
        color: NativeAdDesign.body, lineHeight: 12
      ))
    }
    row.addArrangedSubview(UIView())
    NativeAdDesign.height(row, style == .stars ? 14 : 16)
    return row
  }

  func bind(to view: NativeAdView) {
    view.headlineView = headline
    view.bodyView = body.superview == nil ? nil : body
    view.iconView = iconView
    view.mediaView = mediaView
    view.callToActionView = callToActionView
    view.starRatingView = starRatingView
    view.adChoicesView = adChoicesView
    view.nativeAd = ad
  }
}

enum NativeAdMeta { case none, stars, badge, badgeStarsFree }

/// Giá app trong native ad (`NativeAd.price`), cùng quy tắc với `AdPrice.kt`.
enum AdPrice {
  /// App trong ad có miễn phí không, đọc từ chữ giá SDK trả về. SDK dịch chữ
  /// này theo ngôn ngữ máy ("FREE", "MIỄN PHÍ", "Gratis") hoặc ghi số
  /// ("$0.00", "4,99 €"), nên coi là miễn phí khi có giá mà không có chữ số
  /// nào khác 0. Không có giá (ad không phải app) hoặc có số khác 0 thì không.
  static func isFree(_ price: String?) -> Bool {
    guard let text = price?.trimmingCharacters(in: .whitespacesAndNewlines),
      !text.isEmpty
    else { return false }
    return !text.unicodeScalars.contains {
      CharacterSet.decimalDigits.contains($0) && $0.properties.numericValue != 0
    }
  }
}

/// Nhãn vẽ chữ sát mép trên. Ô mô tả cao sẵn đủ số dòng (vd 2 dòng = 32) mà
/// mô tả chỉ có 1 dòng thì chữ nằm trên, phần trống ở dưới, giống Android.
final class NativeAdTopAlignedLabel: UILabel {
  override func drawText(in rect: CGRect) {
    let fitted = textRect(forBounds: rect, limitedToNumberOfLines: numberOfLines)
    super.drawText(in: CGRect(
      x: rect.minX, y: rect.minY,
      width: rect.width, height: min(fitted.height, rect.height)
    ))
  }
}

/// Nút CTA; giữ lớp gradient của `cta_bg` (nếu có) vừa khít nút khi đổi cỡ.
final class NativeAdCtaButton: UIButton {
  private var gradientLayer: CAGradientLayer?
  private var gradientAngle = 0

  /// Nền gradient: [colors] tại [locations] (0–1), góc [angle] độ (0 = trái →
  /// phải, 90 = dưới → lên), như base Android.
  func setGradient(colors: [UIColor], locations: [CGFloat], angle: Int) {
    let layer = gradientLayer ?? CAGradientLayer()
    layer.colors = colors.map(\.cgColor)
    layer.locations = locations.map { NSNumber(value: Double($0)) }
    if gradientLayer == nil {
      self.layer.insertSublayer(layer, at: 0)
      gradientLayer = layer
    }
    gradientAngle = angle
    backgroundColor = .clear
    setNeedsLayout()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard let gradientLayer else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    gradientLayer.frame = bounds
    // Đường gradient đi qua tâm theo góc, dài vừa đủ để điểm 0% / 100% nằm
    // đúng mép nút (giống CtaFill.line của base Android).
    let width = max(bounds.width, 1)
    let height = max(bounds.height, 1)
    let radians = Double(gradientAngle) * .pi / 180
    let dx = CGFloat(cos(radians))
    let dy = CGFloat(-sin(radians))
    let half = width / 2 * abs(dx) + height / 2 * abs(dy)
    gradientLayer.startPoint = CGPoint(x: 0.5 - dx * half / width, y: 0.5 - dy * half / height)
    gradientLayer.endPoint = CGPoint(x: 0.5 + dx * half / width, y: 0.5 + dy * half / height)
    CATransaction.commit()
  }
}

/// MediaView bo góc đúng phần ảnh / video đang hiện. Media vừa khung
/// (`scaleAspectFit`) nên ảnh thường nhỏ hơn khung: bo góc khung thì góc ảnh
/// vẫn vuông. Bán kính `NativeAdDesign.mediaRadius` (8), giữ nguyên dù mẫu co
/// giãn theo ô (`TemplateScaler` chỉ nhân `layer.cornerRadius`).
final class NativeAdMediaView: MediaView {
  private let corners = CAShapeLayer()

  override func layoutSubviews() {
    super.layoutSubviews()
    let size = bounds.size
    guard size.width > 0, size.height > 0 else { return }
    // Phần ảnh hiện trong khung: theo tỉ lệ của media, căn giữa.
    let ratio = mediaContent?.aspectRatio ?? 0
    var shown = CGRect(origin: .zero, size: size)
    if ratio > 0 {
      if size.width / size.height > ratio {
        shown.size.width = size.height * ratio
      } else {
        shown.size.height = size.width / ratio
      }
      shown.origin = CGPoint(
        x: (size.width - shown.width) / 2, y: (size.height - shown.height) / 2
      )
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    corners.frame = CGRect(origin: .zero, size: size)
    corners.path = UIBezierPath(
      roundedRect: shown, cornerRadius: NativeAdDesign.mediaRadius
    ).cgPath
    CATransaction.commit()
    layer.mask = corners
  }
}

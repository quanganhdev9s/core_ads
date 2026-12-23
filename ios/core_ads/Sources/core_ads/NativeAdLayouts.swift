import GoogleMobileAds
import UIKit

/// Factory IDs shared with Android, plus the Card1 layout in the iOS design.
enum NativeAdTemplate: String, CaseIterable {
  case tiny1 = "Tiny1", tiny2 = "Tiny2"
  case small1 = "Small1", small2 = "Small2", small3 = "Small3", small4 = "Small4"
  case small5 = "Small5"
  case big1 = "Big1", big2 = "Big2", big3 = "Big3", big4 = "Big4", big5 = "Big5"
  case big6 = "Big6", big7 = "Big7", big8 = "Big8", big9 = "Big9"
  case languageStart1 = "LanguageStart1", languageStart2 = "LanguageStart2"
  case full1 = "Full1", full2 = "Full2", full3 = "Full3", full4 = "Full4", full5 = "Full5"
  case collap1Expanded = "Collap1Expanded", collap1Collapsed = "Collap1Collapsed"
  case collap2Expanded = "Collap2Expanded", collap2Collapsed = "Collap2Collapsed"
  case collap3Expanded = "Collap3Expanded", collap3Collapsed = "Collap3Collapsed"
  case card1 = "Card1"
}

/// Composes one set of SDK asset views into a native layout. Số đo là cỡ ở ô
/// rộng 360; iPad và ô hẹp do `TemplateScaler` nhân theo chiều rộng ô (thay
/// cho cỡ iPad riêng trước đây).
final class NativeAdLayouts {
  /// Media co giãn không co dưới mức này trước khi thu nhỏ cả mẫu: cỡ tối
  /// thiểu AdMob đòi cho video.
  static let minMediaHeight: CGFloat = 120

  func build(
    _ template: NativeAdTemplate, ad: NativeAd, placementKey: String? = nil,
    style: NativeAdStyle? = nil
  ) -> NativeAdView {
    let root = CoreAdsNativeAdView()
    render(template, in: root, ad: ad, placementKey: placementKey, style: style)
    return root
  }

  func render(
    _ template: NativeAdTemplate, in root: NativeAdView,
    ad: NativeAd, placementKey: String? = nil, style: NativeAdStyle? = nil
  ) {
    root.subviews.forEach { $0.removeFromSuperview() }
    let dark = template == .full4
    let elements = NativeAdElements(ad: ad, dark: dark)
    NativeAdDesign.card(
      root,
      dark: dark,
      fullScreen: template.rawValue.hasPrefix("Full")
    )

    switch template {
    case .tiny1:
      compact(root, elements: elements, circle: false)
    case .tiny2:
      compact(root, elements: elements, circle: true)
    case .collap1Collapsed:
      collap1Collapsed(root, elements: elements)
    case .collap2Collapsed:
      collap2Collapsed(root, elements: elements)
    case .collap3Collapsed:
      collap3Collapsed(root, elements: elements)
    case .small1:
      small(root, elements: elements, variant: 1)
    case .small2:
      small(root, elements: elements, variant: 2)
    case .small3:
      small(root, elements: elements, variant: 3)
    case .small4:
      small(root, elements: elements, variant: 4)
    case .small5:
      small5(root, elements: elements)
    case .big1:
      big(root, elements: elements, variant: 1)
    case .collap1Expanded:
      collap1Expanded(root, elements: elements)
    case .big2, .big6:
      big(root, elements: elements, variant: 2)
    case .big3, .big7:
      big(root, elements: elements, variant: 3)
    case .big4, .big8:
      big(root, elements: elements, variant: 4)
    case .big5, .big9:
      big(root, elements: elements, variant: 5)
    case .languageStart1:
      languageStart(root, elements: elements, variant: 1)
    case .languageStart2:
      languageStart(root, elements: elements, variant: 2)
    case .full1:
      full(root, elements: elements, variant: 1)
    case .full2, .full4:
      full(root, elements: elements, variant: 2)
    case .full3, .full5:
      full(root, elements: elements, variant: 3)
    case .collap2Expanded, .collap3Expanded:
      collapsible(root, elements: elements)
    case .card1:
      card(root, elements: elements)
    }
    // AdChoices ở góc trên trái (xem AdChoicesCorner); dải compact có nút chữ
    // đã có ô riêng cạnh CTA (compact). Ô phải gán trước khi gắn ad (bind).
    let content = root.subviews.first
    let spot = AdChoicesCorner.spot(template)
    if spot != .inline {
      AdChoicesCorner.addToCorner(elements.adChoices(), in: root)
    }
    (root as? CoreAdsNativeAdView)?.cornerAdChoices =
      spot == .inline ? nil : elements.adChoicesView
    elements.bind(to: root)
    style?.apply(to: root, elements: elements, template: template)
    // Sau style: card_padding_dp đã vào ràng buộc, chừa góc không bị ghi đè.
    if spot == .cornerReserve, let content {
      AdChoicesCorner.reserve(
        content, in: root, fixedHeight: template.rawValue.hasPrefix("Small")
      )
    }
    // Cuối cùng: cả mẫu (kể cả cỡ của style) co giãn theo ô. Mỗi lần dựng là
    // cây view mới ở tỉ lệ 1.
    (root as? CoreAdsNativeAdView)?.scaler = TemplateScaler(
      fit: TemplateFit(template),
      reservedContent: spot == .cornerReserve ? content : nil
    )
    root.setNeedsLayout()
  }

  private func column(in root: NativeAdView) -> UIStackView {
    let stack = NativeAdDesign.stack(.vertical, spacing: NativeAdDesign.gap)
    NativeAdDesign.pin(stack, to: root, inset: NativeAdDesign.cardInset)
    return stack
  }

  private func media(
    _ elements: NativeAdElements,
    height: CGFloat,
    flexible: Bool = false
  ) -> MediaView {
    let view = elements.media()
    view.translatesAutoresizingMaskIntoConstraints = false
    let heightConstraint = view.heightAnchor.constraint(equalToConstant: height)
    heightConstraint.priority = flexible ? .defaultLow : .required
    heightConstraint.isActive = true
    return view
  }

  /// Ảnh vuông cạnh [size] trong hàng cao cố định (Small2, Small3, Card1).
  /// `TemplateScaler` không nhân cạnh này xuống dưới `minMediaHeight` (AdMob
  /// đòi media tối thiểu 120×120 cho video): ô hẹp hơn 360 thì phần chữ, nút,
  /// lề nhỏ đi, ảnh giữ 120 (Dart đã cho ô cao thêm phần đó, xem
  /// `iosUnscaledHeight` của `NativeAdType`). Ưu tiên ngay dưới `required`:
  /// ô thấp hơn cả mẫu đã thu nhỏ hết mức (app tự đặt chiều cao) thì ảnh co
  /// thay vì đẩy nút ra ngoài ô hay vỡ ràng buộc.
  private func squareMedia(_ elements: NativeAdElements, size: CGFloat) -> MediaView {
    let view = elements.media()
    view.translatesAutoresizingMaskIntoConstraints = false
    let height = view.heightAnchor.constraint(equalToConstant: size)
    height.priority = .required - 1
    NSLayoutConstraint.activate([
      height,
      view.widthAnchor.constraint(equalTo: view.heightAnchor),
    ])
    return view
  }

  private func compact(_ root: NativeAdView, elements: NativeAdElements, circle: Bool) {
    let row = NativeAdDesign.stack(.horizontal, spacing: NativeAdDesign.gap)
    row.alignment = .center
    NativeAdDesign.pin(row, to: root, inset: NativeAdDesign.cardInset)
    row.addArrangedSubview(elements.icon(size: 40))
    row.addArrangedSubview(elements.textColumn(bodyLines: circle ? 1 : 2))
    if !circle {
      // Dải Tiny1 (cả dải thu gọn của Collap): ô AdChoices cạnh nút CTA, sát
      // mép trên như base Android.
      let slot = AdChoicesSlot()
      slot.translatesAutoresizingMaskIntoConstraints = false
      let adChoices = elements.adChoices()
      slot.addSubview(adChoices)
      row.addArrangedSubview(slot)
      NSLayoutConstraint.activate([
        slot.widthAnchor.constraint(equalToConstant: AdChoicesCorner.size),
        slot.heightAnchor.constraint(equalTo: row.heightAnchor),
        adChoices.leadingAnchor.constraint(equalTo: slot.leadingAnchor),
        adChoices.topAnchor.constraint(equalTo: slot.topAnchor),
      ])
      row.setCustomSpacing(4, after: slot)
    }
    let button = elements.button(circle: circle)
    if circle {
      row.addArrangedSubview(button)
      button.widthAnchor.constraint(equalToConstant: 48).isActive = true
    } else {
      addConstrainedTextButton(button, to: row)
    }
    NativeAdDesign.height(row, circle ? 48 : 54)
  }

  private func small(_ root: NativeAdView, elements: NativeAdElements, variant: Int) {
    let stack = column(in: root)
    switch variant {
    case 1:
      let info = elements.infoRow(badgeInTitle: false, meta: .badgeStarsFree)
      NativeAdDesign.height(info, 56)
      stack.addArrangedSubview(info)
      stack.addArrangedSubview(elements.button())
    case 2:
      let row = NativeAdDesign.stack(.horizontal, spacing: NativeAdDesign.gap)
      let details = NativeAdDesign.stack(.vertical, spacing: NativeAdDesign.gap)
      details.addArrangedSubview(elements.textColumn(bodyLines: 2))
      details.addArrangedSubview(UIView())
      details.addArrangedSubview(elements.button())
      row.addArrangedSubview(details)
      let image = squareMedia(elements, size: 120)
      row.addArrangedSubview(image)
      // Hàng cao theo ảnh (ảnh giữ tối thiểu 120 khi mẫu nhỏ đi).
      row.heightAnchor.constraint(equalTo: image.heightAnchor).isActive = true
      stack.addArrangedSubview(row)
    case 3:
      let row = NativeAdDesign.stack(.horizontal, spacing: NativeAdDesign.gap)
      row.alignment = .top
      let image = squareMedia(elements, size: 120)
      row.addArrangedSubview(image)
      let details = NativeAdDesign.stack(.vertical, spacing: NativeAdDesign.gap)
      let text = elements.textColumn(bodyLines: 2)
      details.addArrangedSubview(text)
      let spacer = UIView()
      details.addArrangedSubview(spacer)
      details.addArrangedSubview(elements.button())
      row.addArrangedSubview(details)
      row.heightAnchor.constraint(equalTo: image.heightAnchor).isActive = true
      stack.addArrangedSubview(row)
    default:
      stack.addArrangedSubview(elements.button())
      let info = elements.infoRow()
      NativeAdDesign.height(info, 48)
      stack.addArrangedSubview(info)
    }
  }

  /// Small5: phần tử như Small3 của Android (icon 96, chữ, CTA) nhưng icon bên
  /// phải và CTA cao 40 ôm theo chữ. Nội dung cao 13 + (54 + 8 + 40) + 13 = 128,
  /// căn trên; ô 130 (bằng Small4) thì phần dư nằm dưới CTA.
  ///
  /// TODO(small5-ios): iOS chưa có thiết kế Small5 riêng. Layout này tạm chép
  /// theo bản Android; khi có thiết kế iOS thì sửa ở đây và chiều cao iOS của
  /// `NativeAdType.small5` bên Dart.
  private func small5(_ root: NativeAdView, elements: NativeAdElements) {
    let stack = column(in: root)
    let row = NativeAdDesign.stack(.horizontal, spacing: NativeAdDesign.gap)
    row.alignment = .top
    let details = NativeAdDesign.stack(.vertical, spacing: NativeAdDesign.gap)
    details.addArrangedSubview(elements.textColumn(bodyLines: 2))
    let buttonRow = NativeAdDesign.stack(.horizontal)
    let button = elements.button(height: NativeAdDesign.smallButtonHeight)
    button.setContentHuggingPriority(.required, for: .horizontal)
    buttonRow.addArrangedSubview(button)
    buttonRow.addArrangedSubview(UIView())
    details.addArrangedSubview(buttonRow)
    row.addArrangedSubview(details)
    row.addArrangedSubview(elements.icon(size: 96))
    stack.addArrangedSubview(row)
  }

  private func big(_ root: NativeAdView, elements: NativeAdElements, variant: Int) {
    let stack = column(in: root)
    switch variant {
    case 1:
      let info = elements.infoRow()
      NativeAdDesign.height(info, 48)
      stack.addArrangedSubview(info)
      stack.addArrangedSubview(media(elements, height: 218, flexible: true))
      stack.addArrangedSubview(elements.button())
    case 2:
      let info = elements.infoRow()
      NativeAdDesign.height(info, 48)
      stack.addArrangedSubview(info)
      stack.addArrangedSubview(media(elements, height: 218, flexible: true))
      stack.addArrangedSubview(trailingButton(elements))
    case 3:
      let title = elements.textColumn(showBody: false)
      NativeAdDesign.height(title, 20)
      stack.addArrangedSubview(title)
      stack.addArrangedSubview(media(elements, height: 218, flexible: true))
      stack.addArrangedSubview(elements.button())
    case 4:
      stack.addArrangedSubview(elements.button())
      stack.addArrangedSubview(media(elements, height: 218, flexible: true))
      let title = elements.textColumn(showBody: false)
      NativeAdDesign.height(title, 20)
      stack.addArrangedSubview(title)
    default:
      stack.addArrangedSubview(media(elements, height: 218, flexible: true))
      stack.addArrangedSubview(titleAndButton(elements))
    }
  }

  private func languageStart(
    _ root: NativeAdView,
    elements: NativeAdElements,
    variant: Int
  ) {
    let stack = column(in: root)
    let button = elements.button()
    if variant == 2 {
      button.backgroundColor = NativeAdDesign.languageStartUnselectedCta
      stack.addArrangedSubview(button)
    }
    stack.addArrangedSubview(media(elements, height: 218, flexible: true))
    let info = elements.infoRow(
      iconSize: 40, badgeInTitle: false, meta: .badgeStarsFree
    )
    NativeAdDesign.height(info, 56)
    stack.addArrangedSubview(info)
    if variant == 1 {
      let area = UIView()
      NativeAdDesign.height(area, NativeAdDesign.buttonHeight)
      stack.addArrangedSubview(area)
      button.translatesAutoresizingMaskIntoConstraints = false
      area.addSubview(button)
      NSLayoutConstraint.activate([
        button.trailingAnchor.constraint(equalTo: area.trailingAnchor),
        button.centerYAnchor.constraint(equalTo: area.centerYAnchor),
        button.widthAnchor.constraint(equalTo: area.widthAnchor),
      ])
    }
  }

  private func collapsible(_ root: NativeAdView, elements: NativeAdElements) {
    let stack = column(in: root)
    let header = elements.textColumn(showBody: false)
    NativeAdDesign.height(header, 28)
    stack.addArrangedSubview(header)
    stack.addArrangedSubview(media(elements, height: 218, flexible: true))
    stack.addArrangedSubview(elements.button())
    // AdsCollapsibleNative overlays the close control and owns the collapse action.
  }

  // Collap1 uses the same assets as Big1, with media above the app details.
  private func collap1Expanded(_ root: NativeAdView, elements: NativeAdElements) {
    let stack = column(in: root)
    stack.addArrangedSubview(media(elements, height: 218, flexible: true))
    let info = elements.infoRow()
    NativeAdDesign.height(info, 48)
    stack.addArrangedSubview(info)
    stack.addArrangedSubview(elements.button())
  }

  private func collap1Collapsed(_ root: NativeAdView, elements: NativeAdElements) {
    compact(root, elements: elements, circle: false)
  }

  private func collap2Collapsed(_ root: NativeAdView, elements: NativeAdElements) {
    compact(root, elements: elements, circle: false)
  }

  private func collap3Collapsed(_ root: NativeAdView, elements: NativeAdElements) {
    compact(root, elements: elements, circle: false)
  }

  private func full(_ root: NativeAdView, elements: NativeAdElements, variant: Int) {
    let stack = NativeAdDesign.stack(.vertical)
    // The media spans the full width; keep it inside the ad view frame.
    NativeAdDesign.pin(stack, to: root, inset: NativeAdDesign.assetEdgeInset)
    if variant == 2 {
      let header = UIView()
      let badge = NativeAdDesign.badgeLabel()
      badge.translatesAutoresizingMaskIntoConstraints = false
      header.addSubview(badge)
      NSLayoutConstraint.activate([
        // Chừa góc trên trái cho AdChoices như Full2 của base (cách trái 32).
        badge.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 32),
        badge.topAnchor.constraint(equalTo: header.topAnchor, constant: 12),
        badge.heightAnchor.constraint(equalToConstant: 16),
      ])
      NativeAdDesign.height(header, 40)
      stack.addArrangedSubview(header)
    }
    let mediaArea = UIView()
    mediaArea.clipsToBounds = true
    let adMedia = elements.media()
    adMedia.translatesAutoresizingMaskIntoConstraints = false
    mediaArea.addSubview(adMedia)
    if variant == 2 {
      NSLayoutConstraint.activate([
        adMedia.leadingAnchor.constraint(equalTo: mediaArea.leadingAnchor),
        adMedia.trailingAnchor.constraint(equalTo: mediaArea.trailingAnchor),
        adMedia.topAnchor.constraint(equalTo: mediaArea.topAnchor),
        adMedia.bottomAnchor.constraint(equalTo: mediaArea.bottomAnchor),
      ])
    } else {
      let mediaHeight: CGFloat = variant == 1 ? 412 : 232
      // Media cao 412 / 232 căn giữa vùng media nhưng không cao hơn vùng đó
      // (máy ngang, màn thấp): không tràn ra ngoài NativeAdView.
      let preferred = adMedia.heightAnchor.constraint(equalToConstant: mediaHeight)
      preferred.priority = .defaultHigh
      NSLayoutConstraint.activate([
        adMedia.leadingAnchor.constraint(equalTo: mediaArea.leadingAnchor),
        adMedia.trailingAnchor.constraint(equalTo: mediaArea.trailingAnchor),
        adMedia.centerYAnchor.constraint(equalTo: mediaArea.centerYAnchor),
        adMedia.heightAnchor.constraint(lessThanOrEqualTo: mediaArea.heightAnchor),
        preferred,
      ])
    }
    if variant != 2 {
      let badge = NativeAdDesign.badgeLabel()
      badge.translatesAutoresizingMaskIntoConstraints = false
      mediaArea.addSubview(badge)
      NSLayoutConstraint.activate([
        badge.leadingAnchor.constraint(equalTo: mediaArea.leadingAnchor, constant: 32),
        badge.topAnchor.constraint(equalTo: mediaArea.topAnchor, constant: 12),
        badge.heightAnchor.constraint(equalToConstant: 16),
      ])
    }
    stack.addArrangedSubview(mediaArea)

    let panel = UIView()
    let content = NativeAdDesign.stack(.vertical, spacing: 12)
    NativeAdDesign.pin(content, to: panel, inset: 16)
    let info = elements.infoRow(
      badgeInTitle: false,
      meta: variant == 1 ? .stars : .none
    )
    NativeAdDesign.height(info, variant == 1 ? 56 : 48)
    content.addArrangedSubview(info)
    content.addArrangedSubview(elements.button())
    NativeAdDesign.height(panel, variant == 1 ? 148 : 140)
    stack.addArrangedSubview(panel)
    // The full-screen Flutter widget owns Close and Next navigation controls.
  }

  private func card(_ root: NativeAdView, elements: NativeAdElements) {
    let stack = NativeAdDesign.stack(.vertical, spacing: NativeAdDesign.gap)
    NativeAdDesign.pin(stack, to: root, inset: 12)
    let mediaRow = UIView()
    mediaRow.translatesAutoresizingMaskIntoConstraints = false
    let image = squareMedia(elements, size: 120)
    mediaRow.addSubview(image)
    NSLayoutConstraint.activate([
      image.centerXAnchor.constraint(equalTo: mediaRow.centerXAnchor),
      image.centerYAnchor.constraint(equalTo: mediaRow.centerYAnchor),
      mediaRow.heightAnchor.constraint(equalTo: image.heightAnchor),
    ])
    stack.addArrangedSubview(mediaRow)
    stack.setCustomSpacing(0, after: mediaRow)
    // Phần dư của ô nằm dưới ảnh; ô thiếu chỗ thì ảnh co (ưu tiên dưới
    // required), khoảng trống không âm để chữ không đè lên ảnh.
    let spacer = UIView()
    spacer.translatesAutoresizingMaskIntoConstraints = false
    spacer.heightAnchor.constraint(greaterThanOrEqualToConstant: 0).isActive = true
    stack.addArrangedSubview(spacer)
    let title = elements.textColumn(showBody: false)
    NativeAdDesign.height(title, 20)
    stack.addArrangedSubview(title)
    stack.addArrangedSubview(elements.button())
  }

  private func trailingButton(_ elements: NativeAdElements) -> UIStackView {
    let row = NativeAdDesign.stack(.horizontal)
    row.addArrangedSubview(UIView())
    let button = elements.button()
    addConstrainedTextButton(button, to: row)
    NativeAdDesign.height(row, NativeAdDesign.buttonHeight)
    return row
  }

  private func titleAndButton(_ elements: NativeAdElements) -> UIStackView {
    let row = NativeAdDesign.stack(.horizontal, spacing: NativeAdDesign.gap)
    row.alignment = .center
    row.addArrangedSubview(elements.textColumn(showBody: false))
    let button = elements.button()
    addConstrainedTextButton(button, to: row)
    NativeAdDesign.height(row, NativeAdDesign.buttonHeight)
    return row
  }

  private func addConstrainedTextButton(_ button: UIView, to row: UIStackView) {
    row.addArrangedSubview(button)
    button.setContentHuggingPriority(.required, for: .horizontal)
    button.widthAnchor.constraint(
      lessThanOrEqualTo: row.widthAnchor, multiplier: 1.0 / 3.0
    ).isActive = true
  }
}

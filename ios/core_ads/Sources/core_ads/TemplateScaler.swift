import GoogleMobileAds
import UIKit

/// Cách mẫu chiếm ô Flutter, quyết định `TemplateScaler` co giãn ra sao.
enum TemplateFit {
  /// Mẫu cao cố định (Tiny, Small, Card, dải thu gọn): Dart đã nhân chiều
  /// cao ô theo cùng tỉ lệ, lề viền thẻ theo tỉ lệ chung để nội dung khít ô.
  case fixed
  /// Media co giãn theo phần còn lại của ô (Big, LanguageStart, Collap mở
  /// rộng).
  case fill
  /// Toàn màn (Full): theo cả chiều rộng lẫn chiều cao.
  case full

  init(_ template: NativeAdTemplate) {
    let name = template.rawValue
    if name.hasPrefix("Full") {
      self = .full
    } else if name.hasPrefix("Big") || name.hasPrefix("LanguageStart")
      || name.hasSuffix("Expanded")
    {
      self = .fill
    } else {
      self = .fixed
    }
  }
}

/// Ô AdChoices trong hàng (dải Tiny1): giữ cỡ của biểu tượng SDK, không co
/// giãn theo mẫu.
final class AdChoicesSlot: UIView {}

/// Cho một mẫu native co giãn theo ô Flutter, như `TemplateScaler` của base
/// Android (bản Kotlin: `TemplateScaler.kt`). Mẫu iOS dựng bằng Auto Layout:
/// lần đầu có cỡ thì ghi lại giá trị gốc (ở tỉ lệ 1) của hằng số ràng buộc,
/// khoảng cách stack, cỡ chữ và chiều cao dòng, lề trong nút / nhãn "Ad", bo
/// góc; mỗi khi ô đổi cỡ thì nhân lại từ giá trị gốc (không nhân chồng), ngay
/// trong `layoutSubviews` trước lượt dựng — lượt dựng đầu (bộ kiểm tra AdMob
/// xét) đã đúng cỡ.
///
/// Ô cao cố định: mẫu cao hơn ô thì nhỏ thêm cho vừa (media co giãn giữ tối
/// thiểu 120, phần còn lại nhỏ tới `TemplateScale.minScale`; media có
/// `media_height_dp` của style cũng là media co giãn, thêm trần bắt buộc nhân
/// theo tỉ lệ nhưng không dưới 120).
/// Ảnh vuông 120 của mẫu cao cố định (Small2, Small3, Card1) không nhỏ dưới
/// 120 (cỡ tối thiểu AdMob đòi cho video), chỉ to theo tỉ lệ > 1. Media cao
/// cố định của Full và ảnh vuông có ưu tiên thấp hơn `required`, nên vẫn
/// thiếu chỗ thì media co tiếp thay vì đẩy nút ra ngoài ô. Biểu tượng
/// AdChoices giữ cỡ (SDK vẽ cỡ cố định).
final class TemplateScaler {
  private let fit: TemplateFit
  /// Nội dung chừa góc AdChoices (`AdChoicesCorner.reserve`): lề trên không
  /// nhỏ hơn `AdChoicesCorner.topInset`.
  private weak var reservedContent: UIView?

  /// Tỉ lệ nhỏ nhất của mẫu cao cố định (Tiny, Small, Card, dải thu gọn).
  /// Dart đặt chiều cao ô = chiều cao thiết kế × tỉ lệ theo chiều rộng, nhưng
  /// chữ không nhỏ dưới 9 và lề chừa AdChoices không co, nên ô hẹp (tỉ lệ
  /// ~0.7) thì nội dung vẫn cao hơn ô: cho nhỏ tiếp tới mức này thay vì cắt
  /// đáy (nút CTA).
  private static let fixedMinScale: CGFloat = 0.5
  /// Chiều rộng ứng với tỉ lệ `TemplateScale.minScale`.
  private static let fixedFloorWidth = TemplateScale.minScale * TemplateScale.refWidth

  private(set) var scale: CGFloat = 1
  private var spacing: CGFloat = 1
  private var captured = false
  private var checkedSize: CGSize?
  /// Phần lề trên đã hạ về phía lề dưới (0…1) vì góc AdChoices còn trống;
  /// nil khi chưa xét.
  private var choicesFree: CGFloat?

  private var constraints: [ConstraintOrigin] = []
  private var stacks: [StackOrigin] = []
  private var labels: [LabelOrigin] = []
  private var buttons: [ButtonOrigin] = []
  private var insetLabels: [InsetOrigin] = []
  private var corners: [CornerOrigin] = []
  private weak var flexibleMedia: NSLayoutConstraint?

  init(fit: TemplateFit, reservedContent: UIView?) {
    self.fit = fit
    self.reservedContent = reservedContent
  }

  // MARK: - Cập nhật trong layoutSubviews

  /// So ô với tỉ lệ đang áp; khác thì nhân lại cả mẫu. Gọi trước
  /// `super.layoutSubviews()`.
  func update(_ root: UIView) {
    let size = root.bounds.size
    guard size.width > 0, size.height > 0, size != checkedSize else { return }
    if !captured {
      capture(root)
      captured = true
    }
    let screen = root.window?.screen.bounds.size ?? UIScreen.main.bounds.size
    let shortest = min(screen.width, screen.height)
    // Mỗi vòng đo lại theo tỉ lệ vừa áp (ràng buộc đổi là đo được ngay), tới
    // khi tỉ lệ đứng yên.
    for _ in 0..<8 {
      let need = fit == .full ? nil : neededHeight(root, width: size.width)
      let target = TemplateScale.of(
        // Mẫu cao cố định: ô hẹp hơn mức 0.7 vẫn tính như ô ở mức đó (Dart
        // cũng kẹp tỉ lệ chiều cao ô ở 0.7), chỉ nhỏ dưới 0.7 khi còn tràn.
        width: fit == .fixed ? max(size.width, Self.fixedFloorWidth) : size.width,
        screenShortestSide: shortest, height: size.height,
        full: fit == .full, current: scale, contentHeight: need?.height,
        fixed: need?.fixed ?? 0,
        minScale: fit == .fixed ? Self.fixedMinScale : TemplateScale.minScale
      )
      let targetSpacing = fit == .fill
        ? TemplateScale.spacing(target, shortSide: min(size.width, size.height))
        : target
      if TemplateScale.same(target, scale), TemplateScale.same(targetSpacing, spacing) { break }
      apply(scale: target, spacing: targetSpacing)
    }
    checkedSize = size
  }

  /// Sau lượt dựng đã đứng tỉ lệ: lề trên chừa góc AdChoices dày hơn lề dưới
  /// thì hạ về phía lề dưới, chừng nào góc trên trái cỡ `topInset` vẫn chưa
  /// chạm phần tử nào (như `balanceChoicesTop` của base). Mẫu cao cố định giữ
  /// chiều cao: phần hạ dời xuống lề dưới, chỉ hạ tới khi hai bên bằng nhau.
  /// Quyết một lần cho mỗi lần dựng mẫu. true = vừa đổi lề, cần dựng lại.
  func balanceChoicesTop(_ root: NativeAdView) -> Bool {
    guard choicesFree == nil, checkedSize != nil, let content = reservedContent,
      let box = root.adChoicesView?.frame,
      let top = pin(.choicesTop)?.constraint, let bottom = pin(.choicesBottom)?.constraint
    else { return false }
    let extra = top.constant - (-bottom.constant)
    guard extra > 0 else {
      choicesFree = 0
      return false
    }
    // Khung của phần tử nằm sâu trong thẻ chỉ có sau khi dựng xong các hàng.
    content.layoutIfNeeded()
    let room = roomAboveCorner(root, view: content, box: box)
    let limit = fit == .fixed ? extra / 2 : extra
    let shift = max(0, min(limit, room))
    choicesFree = shift / extra
    guard shift > 0 else { return false }
    applyChoicesPins()
    return true
  }

  // MARK: - Đo

  /// Chiều cao nội dung cần ở tỉ lệ hiện tại; [fixed]: phần không co theo tỉ
  /// lệ (media co giãn ở mức sàn 120, ảnh vuông đang giữ 120).
  private func neededHeight(_ root: UIView, width: CGFloat) -> (height: CGFloat, fixed: CGFloat)? {
    guard let content = root.subviews.first(where: { !($0 is AdChoicesView) }) else { return nil }
    var top: CGFloat = 0, bottom: CGFloat = 0, leading: CGFloat = 0, trailing: CGFloat = 0
    for constraint in root.constraints where
      constraint.firstItem as? UIView === content && constraint.secondItem as? UIView === root
    {
      switch constraint.firstAttribute {
      case .top: top = constraint.constant
      case .bottom: bottom = -constraint.constant
      case .leading: leading = constraint.constant
      case .trailing: trailing = -constraint.constant
      default: break
      }
    }
    // MediaView có cỡ tự nhiên theo ảnh / video (ảnh vuông thì cao bằng
    // rộng): lúc đo ép mỗi media về chiều cao của mẫu, media co giãn về mức
    // sàn 120 - phần đó không co theo tỉ lệ.
    var fixed: CGFloat = 0
    var pins: [NSLayoutConstraint] = []
    for media in mediaViews(in: content) where !media.isHidden {
      let value: CGFloat
      if fit == .fill, let flexible = flexibleMedia, flexible.firstItem as? UIView === media {
        value = min(NativeAdLayouts.minMediaHeight, flexible.constant)
        fixed = value
      } else if let own = media.constraints.first(where: {
        // Ràng buộc mẫu tự tạo (SDK có thể thêm ràng buộc riêng cho MediaView).
        type(of: $0) == NSLayoutConstraint.self && $0.identifier == nil
          && $0.firstItem as? UIView === media && $0.secondItem == nil
          && $0.firstAttribute == .height
      }) {
        value = own.constant
        // Ảnh vuông đang ở mức sàn 120: thu nhỏ mẫu không làm nó thấp đi.
        if constraints.contains(where: { $0.kind == .media && $0.constraint === own }),
          own.constant <= NativeAdLayouts.minMediaHeight + 0.5
        {
          fixed = value
        }
      } else {
        continue
      }
      let pin = media.heightAnchor.constraint(equalToConstant: value)
      pin.identifier = "core_ads.measure"
      pins.append(pin)
    }
    NSLayoutConstraint.activate(pins)
    let fitting = content.systemLayoutSizeFitting(
      CGSize(width: max(0, width - leading - trailing),
             height: UIView.layoutFittingCompressedSize.height),
      withHorizontalFittingPriority: .required,
      verticalFittingPriority: .fittingSizeLevel
    )
    NSLayoutConstraint.deactivate(pins)
    return (top + fitting.height + bottom, fixed)
  }

  private func mediaViews(in view: UIView) -> [MediaView] {
    if let media = view as? MediaView { return [media] }
    return view.subviews.flatMap { mediaViews(in: $0) }
  }

  /// Nội dung của [view] dời lên được bao nhiêu mà chưa phần tử nào vào ô
  /// AdChoices [box] ở đầu [root] (chỉ xét phần tử trong cột của ô đó).
  private func roomAboveCorner(_ root: UIView, view: UIView, box: CGRect) -> CGFloat {
    if view.isHidden || view.alpha == 0 { return .greatestFiniteMagnitude }
    let leaf = view is UILabel || view is UIButton || view is UIImageView || view is MediaView
      || view.subviews.isEmpty
    if !leaf {
      return view.subviews.map { roomAboveCorner(root, view: $0, box: box) }.min()
        ?? .greatestFiniteMagnitude
    }
    guard view.bounds.width > 0, view.bounds.height > 0 else { return .greatestFiniteMagnitude }
    let frame = view.convert(view.bounds, to: root)
    return frame.minX < box.maxX && frame.maxX > box.minX
      ? frame.minY - AdChoicesCorner.topInset : .greatestFiniteMagnitude
  }

  // MARK: - Ghi giá trị gốc

  /// [media]: cạnh ảnh vuông của mẫu cao cố định, trần `media_height_dp` của
  /// media co giãn: nhân theo tỉ lệ nhưng không nhỏ dưới
  /// `NativeAdLayouts.minMediaHeight`.
  private enum PinKind { case inner, outer, choicesTop, choicesBottom, media }

  private struct ConstraintOrigin {
    weak var constraint: NSLayoutConstraint?
    let constant: CGFloat
    let kind: PinKind
  }

  private struct StackOrigin {
    weak var stack: UIStackView?
    let spacing: CGFloat
    let custom: [(view: Weak<UIView>, spacing: CGFloat)]
  }

  private struct LabelOrigin {
    weak var label: UILabel?
    let text: NSAttributedString?
    let font: UIFont
  }

  private struct ButtonOrigin {
    weak var button: UIButton?
    let title: NSAttributedString?
    let insets: UIEdgeInsets
  }

  private struct InsetOrigin {
    weak var label: NativeAdInsetLabel?
    let insets: UIEdgeInsets
  }

  private struct CornerOrigin {
    weak var view: UIView?
    let radius: CGFloat
  }

  private func pin(_ kind: PinKind) -> ConstraintOrigin? {
    constraints.first { $0.kind == kind }
  }

  private func capture(_ root: UIView) {
    // Chỉ thẻ và nội dung của mẫu: view SDK gắn thẳng vào `NativeAdView` (biểu
    // tượng AdChoices, lớp phủ) giữ cỡ.
    var views: [UIView] = [root]
    let content = root.subviews.first { !($0 is AdChoicesView) }
    if let content { collect(content, into: &views) }
    for view in views {
      for constraint in view.constraints {
        // View của SDK / UIKit (MediaView, nút): chỉ lấy cỡ của chính nó, không
        // đụng ràng buộc bên trong.
        if view is MediaView || view is UIButton,
          !(constraint.firstItem as? UIView === view && constraint.secondItem == nil)
        {
          continue
        }
        record(constraint, root: root, content: content)
      }
      if let stack = view as? UIStackView {
        let custom = stack.arrangedSubviews.compactMap { child -> (Weak<UIView>, CGFloat)? in
          let value = stack.customSpacing(after: child)
          guard value != UIStackView.spacingUseDefault, value != UIStackView.spacingUseSystem
          else { return nil }
          return (Weak(child), value)
        }
        stacks.append(StackOrigin(stack: stack, spacing: stack.spacing, custom: custom))
      }
      if let label = view as? NativeAdInsetLabel {
        insetLabels.append(InsetOrigin(label: label, insets: label.insets))
        labels.append(LabelOrigin(label: label, text: nil, font: label.font))
      } else if let label = view as? UILabel {
        let text = label.attributedText.flatMap { $0.length > 0 ? $0 : nil }
        labels.append(LabelOrigin(label: label, text: text, font: label.font))
      }
      if let button = view as? UIButton {
        buttons.append(ButtonOrigin(
          button: button, title: button.attributedTitle(for: .normal),
          insets: button.contentEdgeInsets
        ))
      }
      if view.layer.cornerRadius > 0 {
        corners.append(CornerOrigin(view: view, radius: view.layer.cornerRadius))
      }
    }
  }

  private func collect(_ view: UIView, into views: inout [UIView]) {
    views.append(view)
    // Cây con của SDK (MediaView, AdChoicesView) và của UIButton không thuộc
    // mẫu.
    guard !(view is MediaView), !(view is AdChoicesView), !(view is UIButton) else { return }
    for child in view.subviews { collect(child, into: &views) }
  }

  private func record(_ constraint: NSLayoutConstraint, root: UIView, content: UIView?) {
    // Chỉ ràng buộc mẫu tự tạo: ràng buộc của UIKit (stack view, cỡ nội dung,
    // autoresizing) có identifier hoặc là lớp con.
    guard type(of: constraint) == NSLayoutConstraint.self, constraint.identifier == nil,
      constraint.constant != 0
    else { return }
    let first = constraint.firstItem as? UIView
    let second = constraint.secondItem as? UIView
    let skipped: (UIView?) -> Bool = { $0 is AdChoicesView || $0 is AdChoicesSlot }
    if skipped(first) || skipped(second) { return }
    // Lề 1px giữ phần tử trong khung ad (NativeAdDesign.assetEdgeInset).
    if abs(constraint.constant) <= NativeAdDesign.assetEdgeInset + 0.001 { return }
    var kind = PinKind.inner
    if let content, first === content, second === root {
      switch constraint.firstAttribute {
      case .top: kind = content === reservedContent ? .choicesTop : .outer
      case .bottom: kind = content === reservedContent ? .choicesBottom : .outer
      case .leading, .trailing, .left, .right: kind = .outer
      default: break
      }
    }
    if first is MediaView, constraint.firstAttribute == .height, second == nil,
      constraint.priority < .defaultHigh
    {
      flexibleMedia = constraint
    }
    // Media co giãn có trần (`media_height_dp` của style, xem
    // `NativeAdStyle`): trần và chiều cao ưu tiên thấp nhân theo tỉ lệ nhưng
    // không dưới 120 - AdMob không phân phát ad video vào MediaView nhỏ hơn.
    if let media = first as? MediaView, constraint.firstAttribute == .height, second == nil,
      constraint.relation == .lessThanOrEqual
        || constraint.priority < .defaultHigh && Self.hasHeightCap(media)
    {
      kind = .media
    }
    // Ảnh vuông của Small2 / Small3 / Card1 (`NativeAdLayouts.squareMedia`):
    // chiều rộng theo chiều cao nên chỉ cần giữ chiều cao.
    if fit == .fixed, first is MediaView, constraint.firstAttribute == .height, second == nil,
      constraint.relation == .equal, constraint.priority >= .defaultHigh
    {
      kind = .media
    }
    constraints.append(ConstraintOrigin(constraint: constraint, constant: constraint.constant, kind: kind))
  }

  /// [media] có trần chiều cao (`media_height_dp`).
  private static func hasHeightCap(_ media: UIView) -> Bool {
    media.constraints.contains {
      $0.firstItem as? UIView === media && $0.firstAttribute == .height
        && $0.secondItem == nil && $0.relation == .lessThanOrEqual
    }
  }

  // MARK: - Áp tỉ lệ

  private func apply(scale: CGFloat, spacing: CGFloat) {
    self.scale = scale
    self.spacing = spacing
    for origin in constraints {
      guard let constraint = origin.constraint else { continue }
      switch origin.kind {
      case .inner: constraint.constant = origin.constant * scale
      case .outer: constraint.constant = origin.constant * spacing
      case .media:
        constraint.constant = max(
          origin.constant * scale, min(origin.constant, NativeAdLayouts.minMediaHeight)
        )
      case .choicesTop, .choicesBottom: break
      }
    }
    applyChoicesPins()
    for origin in stacks {
      guard let stack = origin.stack else { continue }
      stack.spacing = origin.spacing * scale
      for (view, value) in origin.custom {
        if let view = view.value { stack.setCustomSpacing(value * scale, after: view) }
      }
    }
    for origin in labels {
      guard let label = origin.label else { continue }
      if let text = origin.text {
        label.attributedText = Self.scaled(text, scale)
      } else {
        label.font = origin.font.withSize(TemplateScale.textSize(origin.font.pointSize, scale))
      }
    }
    for origin in insetLabels {
      origin.label?.insets = Self.scaled(origin.insets, scale)
    }
    for origin in buttons {
      guard let button = origin.button else { continue }
      if let title = origin.title, title.length > 0 {
        button.setAttributedTitle(Self.scaled(title, scale), for: .normal)
      }
      button.contentEdgeInsets = Self.scaled(origin.insets, scale)
    }
    for origin in corners {
      origin.view?.layer.cornerRadius = origin.radius * scale
    }
  }

  /// Lề trên / dưới của nội dung chừa góc AdChoices: lề trên giữ đủ chỗ cho
  /// biểu tượng (SDK vẽ cỡ cố định), rồi hạ bớt phần chênh với lề dưới đúng
  /// tỉ lệ đã xét ở `balanceChoicesTop`.
  private func applyChoicesPins() {
    guard let topOrigin = pin(.choicesTop), let top = topOrigin.constraint,
      let bottomOrigin = pin(.choicesBottom), let bottom = bottomOrigin.constraint
    else {
      if let topOrigin = pin(.choicesTop), let top = topOrigin.constraint {
        top.constant = max(topOrigin.constant * spacing, AdChoicesCorner.topInset)
      }
      return
    }
    var topValue = max(topOrigin.constant * spacing, AdChoicesCorner.topInset)
    var bottomValue = -bottomOrigin.constant * spacing
    let shift = max(0, topValue - bottomValue) * (choicesFree ?? 0)
    topValue -= shift
    if fit == .fixed { bottomValue += shift }
    top.constant = topValue
    bottom.constant = -bottomValue
  }

  private static func scaled(_ insets: UIEdgeInsets, _ scale: CGFloat) -> UIEdgeInsets {
    UIEdgeInsets(
      top: insets.top * scale, left: insets.left * scale,
      bottom: insets.bottom * scale, right: insets.right * scale
    )
  }

  /// Chữ có thuộc tính: cỡ chữ nhân tỉ lệ (không dưới 9), chiều cao dòng nhân
  /// theo cỡ chữ.
  private static func scaled(_ text: NSAttributedString, _ scale: CGFloat) -> NSAttributedString {
    let result = NSMutableAttributedString(attributedString: text)
    let range = NSRange(location: 0, length: result.length)
    var ratio = scale
    text.enumerateAttribute(.font, in: range) { value, subrange, _ in
      guard let font = value as? UIFont else { return }
      let size = TemplateScale.textSize(font.pointSize, scale)
      ratio = size / font.pointSize
      result.addAttribute(.font, value: font.withSize(size), range: subrange)
    }
    text.enumerateAttribute(.paragraphStyle, in: range) { value, subrange, _ in
      guard let style = value as? NSParagraphStyle,
        let copy = style.mutableCopy() as? NSMutableParagraphStyle else { return }
      copy.minimumLineHeight = style.minimumLineHeight * ratio
      copy.maximumLineHeight = style.maximumLineHeight * ratio
      result.addAttribute(.paragraphStyle, value: copy, range: subrange)
    }
    return result
  }
}

/// Tham chiếu yếu dùng trong mảng.
final class Weak<T: AnyObject> {
  weak var value: T?
  init(_ value: T) { self.value = value }
}

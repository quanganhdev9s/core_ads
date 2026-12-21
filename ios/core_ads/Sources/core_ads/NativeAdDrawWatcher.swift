import QuartzCore
import UIKit

/// Báo một lần khi view của native được vẽ trên màn: đã nằm trong cửa sổ, có
/// kích thước và không bị ẩn.
///
/// `AdWidget` của google_mobile_ads là platform view: lúc Flutter đã thấy ô
/// native trong vùng nhìn thấy, view UIKit có thể chưa vào cửa sổ. Dart chờ báo
/// này rồi mới coi native là `shown`. UIKit không có sự kiện "đã vẽ" nên đếm
/// khung hình bằng `CADisplayLink`: khung đầu view đã ở trên màn thì lượt
/// commit của Core Animation đưa nó lên, báo ở khung kế tiếp.
///
/// Kết quả: true = đã vẽ; false = view mất trước khi vẽ, hoặc quá
/// `timeout` chưa vẽ.
final class NativeAdDrawWatcher: NSObject {
  /// Chờ lâu nhất; bên Dart còn tự hết giờ sớm hơn.
  private static let timeout: CFTimeInterval = 5

  private weak var view: UIView?
  private let onResult: (Bool) -> Void
  private var link: CADisplayLink?
  private var startedAt: CFTimeInterval = 0
  private var framesOnScreen = 0

  private init(view: UIView, onResult: @escaping (Bool) -> Void) {
    self.view = view
    self.onResult = onResult
  }

  /// Gọi `onResult` đúng một lần, trên main thread.
  static func await(_ view: UIView, onResult: @escaping (Bool) -> Void) {
    // CADisplayLink giữ watcher sống tới khi `finish` huỷ nó.
    NativeAdDrawWatcher(view: view, onResult: onResult).start()
  }

  private func start() {
    startedAt = CACurrentMediaTime()
    let link = CADisplayLink(target: self, selector: #selector(tick))
    link.add(to: .main, forMode: .common)
    self.link = link
  }

  @objc private func tick() {
    guard let view else {
      finish(false)
      return
    }
    if CACurrentMediaTime() - startedAt > Self.timeout {
      finish(false)
      return
    }
    framesOnScreen = Self.isOnScreen(view) ? framesOnScreen + 1 : 0
    if framesOnScreen >= 2 { finish(true) }
  }

  private static func isOnScreen(_ view: UIView) -> Bool {
    guard view.window != nil, !view.bounds.isEmpty else { return false }
    var current: UIView? = view
    while let item = current {
      if item.isHidden || item.alpha <= 0 { return false }
      current = item.superview
    }
    return true
  }

  private func finish(_ drawn: Bool) {
    guard let link else { return }
    link.invalidate()
    self.link = nil
    onResult(drawn)
  }
}

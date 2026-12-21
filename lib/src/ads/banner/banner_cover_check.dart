import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Vùng của banner dùng cho [readBannerCovered].
///
/// Translucent: điểm nằm trong vùng này mà không có gì phía trên chặn lại thì
/// nó luôn có mặt trong kết quả hit test, kể cả khi ô chỉ là khoảng trống
/// (không nhận chạm). Kết quả trả về cho widget cha giống hệt khi không có
/// nó, nên chạm vẫn đi như cũ.
class BannerCoverProbe extends SingleChildRenderObjectWidget {
  const BannerCoverProbe({super.key, super.child});

  @override
  RenderBannerCoverProbe createRenderObject(BuildContext context) =>
      RenderBannerCoverProbe();
}

class RenderBannerCoverProbe extends RenderProxyBoxWithHitTestBehavior {
  RenderBannerCoverProbe() : super(behavior: HitTestBehavior.translucent);
}

/// Vị trí ngang của các điểm thử, theo bề rộng banner (ở giữa chiều cao).
const _pointFractions = [0.25, 0.5, 0.75];

/// Đọc sau frame: dải banner (phần nằm trong Flutter) có bị UI Flutter khác
/// nằm trên không, như dialog / barrier / màn của Navigator khác.
///
/// Hit test 3 điểm trên dải banner: điểm bị che khi thứ trúng trên cùng không
/// thuộc banner và không phải cha của banner. Bị che khi cả 3 điểm (trong màn)
/// bị che, nên toast hay nút nổi đè lên một góc không tính.
///
/// Trả null khi chưa đọc được: banner chưa layout, đang vuốt back (route bị
/// `IgnorePointer` nên điểm trúng màn dưới). Banner rỗng hay nằm hẳn ngoài màn
/// thì không bị che.
bool? readBannerCovered(BuildContext context, RenderBannerCoverProbe probe) {
  if (!probe.attached || !probe.hasSize) return null;
  if (probe.size.isEmpty) return false;
  for (final navigator in [
    Navigator.maybeOf(context),
    Navigator.maybeOf(context, rootNavigator: true),
  ]) {
    if (navigator?.userGestureInProgress ?? false) return null;
  }
  final view = View.maybeOf(context);
  if (view == null) return null;
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);

  var tested = 0;
  for (final fraction in _pointFractions) {
    final point = probe.localToGlobal(
      Offset(probe.size.width * fraction, probe.size.height / 2),
    );
    if (!screen.contains(point)) continue;
    tested++;
    if (!_coveredAt(point, view.viewId, probe)) return false;
  }
  return tested > 0;
}

bool _coveredAt(Offset position, int viewId, RenderObject probe) {
  final result = HitTestResult();
  WidgetsBinding.instance.hitTestInView(result, position, viewId);
  // Thứ tự trong path: thứ nằm trên cùng (sâu nhất) trước, cha sau.
  for (final entry in result.path) {
    final target = entry.target;
    if (identical(target, probe)) return false;
    // TextSpan, binding...: xét entry kế tiếp.
    if (target is! RenderObject) continue;
    // Nội dung của banner (AdWidget, ô chờ).
    if (_isAncestor(probe, of: target)) continue;
    // Trúng cha của banner trước banner: không có gì nằm trên (banner bị
    // IgnorePointer / AbsorbPointer của cha chặn chạm).
    if (_isAncestor(target, of: probe)) return false;
    return true;
  }
  return false;
}

bool _isAncestor(RenderObject ancestor, {required RenderObject of}) {
  for (var node = of.parent; node != null; node = node.parent) {
    if (identical(node, ancestor)) return true;
  }
  return false;
}

import 'package:flutter/widgets.dart';

/// Màn chứa [context] đang hiện với người dùng: app đang mở (`resumed`) và màn
/// không bị che (xem [isAdHostCovered]).
///
/// Gọi trong [State.didChangeDependencies] (hoặc build) với context của chính
/// widget để đăng ký nghe route và ticker: route trở lại trên cùng hay ticker
/// bật lại thì Flutter gọi lại `didChangeDependencies`. App quay lại `resumed`
/// thì phải tự nghe qua [WidgetsBindingObserver].
bool isAdHostShowing(BuildContext context) {
  final lifecycle = WidgetsBinding.instance.lifecycleState;
  if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
    return false;
  }
  return !isAdHostCovered(context);
}

/// Màn chứa [context] đang bị che trong app: bị route khác đè lên hoặc ticker
/// tắt (xem [isAdRouteCovered]), hoặc nằm trong [Offstage]. Không xét app ở
/// nền.
bool isAdHostCovered(BuildContext context) {
  if (isAdRouteCovered(context)) return true;

  var offstage = false;
  context.visitAncestorElements((element) {
    if (element.widget case Offstage(offstage: true)) {
      offstage = true;
      return false;
    }
    return true;
  });
  return offstage;
}

/// Route của [context] không ở trên cùng (màn khác, dialog, bottom sheet, menu
/// đè lên, hoặc route đang bị pop) hoặc ticker tắt (route bị che kín, tab đang
/// ẩn). Không xét app ở nền, không xét [Offstage].
///
/// Khác [isAdHostCovered]: route / ticker đổi thì Flutter báo lại (gọi trong
/// [State.didChangeDependencies] hay build là đăng ký nghe); riêng lúc route
/// bắt đầu pop thì không, ai cần theo dõi phải nghe `ModalRoute.animation`
/// hoặc gọi lại sau mỗi frame (như `AdsBanner` collapsible). [Offstage] đổi
/// thì không có thông báo; Navigator còn dựng route mới trong [Offstage] ở
/// frame đầu (để đo Hero), nên xét nó ở đây thì banner kẹt ở trạng thái bị
/// che.
///
/// Chỉ xét route gần nhất: màn nằm trong Navigator lồng (vd mỗi tab một
/// Navigator) mà dialog mở ở Navigator gốc thì route của màn vẫn là route trên
/// cùng của Navigator lồng, nên không tính là bị che (`AdsBanner` collapsible
/// bắt case này bằng hit test).
bool isAdRouteCovered(BuildContext context) =>
    !TickerMode.valuesOf(context).enabled ||
    ModalRoute.of(context)?.isCurrent == false;

import '../core/config/ad_placement.dart';

/// Service biết lúc native của một placement thật sự được vẽ trên màn.
///
/// Native vẽ bằng platform view (`AdWidget`): lúc Flutter thấy ô trong vùng
/// nhìn thấy, view nền tảng có thể chưa vẽ khung đầu. `AdsNative` chờ báo này
/// rồi mới gọi `onVisible` (ô báo `shown`). Service không có interface này thì
/// `onVisible` gọi ngay như trước.
abstract interface class NativeAdDrawn {
  /// Chờ native đang giữ cho [placement] vẽ khung đầu trên màn.
  ///
  /// - true: đã vẽ.
  /// - false: view rời màn trước khi vẽ, hoặc quá lâu chưa vẽ.
  /// - null: không biết (không có ad, ad không vẽ bằng factory của package,
  ///   hoặc nền tảng không hỗ trợ).
  Future<bool?> nativeDrawn(AdPlacement placement);
}

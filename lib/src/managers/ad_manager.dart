import '../core/enums/ad_load_status.dart';
import '../core/results/ad_result.dart';

/// Base contract for ad lifecycle managers.
abstract interface class AdManager {
  /// Current lifecycle status managed by this manager.
  AdLoadStatus get status;

  /// Whether this manager currently has an ad that can be shown.
  bool get canShow;

  /// Loads or preloads the ad managed by this manager.
  Future<AdResult<void>> load();

  /// Releases resources owned by this manager.
  Future<void> dispose();
}

/// Manager ad toàn màn (inter, App Open, reward) cho placement khác cùng loại,
/// cùng chuỗi ID lấy ad đã tải mà chưa hiện (như kho ad theo ID của base
/// Android). Service chuyển ad thật; manager chỉ chuyển trạng thái theo.
abstract interface class LendableAdManager<M extends LendableAdManager<M>>
    implements AdManager {
  /// Có ad đã tải, còn hạn, không đang hiện.
  bool get hasFreshAd;

  /// Ad đang giữ cho placement khác lấy được: [hasFreshAd] và không có lượt
  /// tải nào đang chạy.
  bool get canLend;

  /// Nhận được ad của placement khác: không đang tải, không đang hiện.
  bool get canReceive;

  /// Giờ tải ad đang giữ khi [hasFreshAd]; null khi không có.
  DateTime? get loadedAt;

  /// Bỏ ad đã tải mà quá hạn (giải phóng ad của SDK) trước khi nhận ad khác.
  void dropExpiredAd();

  /// Service vừa đổi ad của [other] với ad của placement này: nhận trạng thái
  /// và giờ tải gốc ad của [other]; ad đang có của placement này (nếu còn
  /// dùng được) sang [other], không thì [other] thành chưa có ad.
  void takeAdOf(M other);
}

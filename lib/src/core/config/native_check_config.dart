import 'ad_placement.dart';

/// Lượt tải `native_check` (nhận diện máy test, `ads_profile = 3`) của cấu hình
/// đang chạy. `AdScenarioController` tự đặt vào [AdsConfig]; app không tự tạo.
final class NativeCheckConfig {
  /// [placement]: placement của lượt tải check. [reuseKey]: tên placement
  /// trong JSON được lấy ad check trước khi tự tải (như `native_home_feed` của
  /// base Android); null = không ai dùng lại.
  const NativeCheckConfig({required this.placement, this.reuseKey});

  /// Placement của lượt tải check.
  final AdPlacement placement;

  /// Tên placement (key trong JSON) dùng lại ad check, vẽ bằng template của
  /// chính nó.
  final String? reuseKey;

  /// [candidate] có phải slot native của [reuseKey] không (kể cả template
  /// theo màn `key.native@tên`).
  bool reusesFor(AdPlacement candidate) {
    final key = reuseKey;
    return key != null &&
        candidate.type == placement.type &&
        candidate != placement &&
        candidate.key.startsWith('$key.');
  }
}

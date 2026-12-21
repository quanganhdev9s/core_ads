/// Hạn dùng của 1 ad đã tải mà chưa dùng (native, inter, reward, reward inter).
///
/// Ad giữ lâu sau khi tải có thể không còn được trả tiền khi hiện, nên quá
/// [ttl] thì manager bỏ ad và tải lại ở lần gọi sau. App Open có hạn riêng
/// trong `AppOpenManager`.
final class AdExpiry {
  /// Tạo bộ đếm hạn dùng; [now] thay đồng hồ trong test.
  AdExpiry({this.ttl = defaultTtl, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  /// Hạn mặc định: 1 giờ kể từ lúc tải xong.
  static const defaultTtl = Duration(hours: 1);

  /// Thời gian ad được giữ kể từ lúc tải xong.
  final Duration ttl;
  final DateTime Function() _now;
  DateTime? _loadedAt;

  /// Ghi mốc ad vừa tải xong.
  void markLoaded() => _loadedAt = _now();

  /// Ghi mốc tải của ad nhận lại từ chỗ khác (giữ giờ tải gốc).
  void markLoadedAt(DateTime loadedAt) => _loadedAt = loadedAt;

  /// Lúc ad đang giữ tải xong; null khi không giữ ad.
  DateTime? get loadedAt => _loadedAt;

  /// Bỏ mốc: ad đã dùng, đã bỏ hoặc tải lỗi.
  void reset() => _loadedAt = null;

  /// Ad đang giữ đã quá hạn. Không có mốc thì không tính là quá hạn.
  bool get isExpired {
    final loadedAt = _loadedAt;
    return loadedAt != null && _now().difference(loadedAt) >= ttl;
  }
}

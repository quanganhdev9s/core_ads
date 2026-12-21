/// A typed failure returned by ads operations.
class AdFailure {
  /// Creates an ads failure.
  const AdFailure({required this.code, required this.message, this.cause});

  /// No ad is ready to be shown.
  const AdFailure.notReady([String message = 'Ad is not ready'])
    : this(code: 'not_ready', message: message);

  /// Consent does not allow requesting ads.
  const AdFailure.consentDenied([String message = 'Consent denied'])
    : this(code: 'consent_denied', message: message);

  /// The ad network returned no fill.
  const AdFailure.noFill([String message = 'No ad fill'])
    : this(code: 'no_fill', message: message);

  /// A network error prevented the operation.
  const AdFailure.network([String message = 'Network error'])
    : this(code: 'network_error', message: message);

  /// Máy chắc chắn mất mạng (chế độ máy bay, tắt Wi-Fi và dữ liệu): không gửi
  /// request. Cũng dùng khi thôi chờ ad vì mạng chưa ra được internet. Không
  /// tính vào khoảng nghỉ sau no-fill: có mạng lại là tải được ngay.
  const AdFailure.offline([String message = 'No network connection'])
    : this(code: 'offline', message: message);

  /// Chuỗi ID của placement vừa tải không ra ad (no-fill) và đang nghỉ trước
  /// khi tải lại (30 → 60 → 120 → 300 giây): không gửi request. Reward và
  /// rewarded interstitial không nghỉ.
  const AdFailure.backingOff([
    String message = 'No ad: backing off after a no-fill',
  ]) : this(code: 'backing_off', message: message);

  /// Production config is using a Google sample ad unit ID.
  const AdFailure.testAdUnitInProduction([
    String message = 'Test ad unit ID cannot be used in production',
  ]) : this(code: 'test_ad_unit_in_production', message: message);

  /// Native ad factory is not registered on the host platform.
  const AdFailure.missingNativeAdFactory([
    String message = 'Missing native ad factory',
    Object? cause,
  ]) : this(code: 'missing_native_ad_factory', message: message, cause: cause);

  /// Đã gọi show quảng cáo toàn màn mà sau 5 giây vẫn không có gì phủ lên
  /// app (adapter lỗi, không báo hiện / đóng); luồng coi như không hiện được.
  const AdFailure.notCovered([
    String message = 'Fullscreen ad did not cover the app within 5 seconds',
  ]) : this(code: 'fullscreen_not_covered', message: message);

  /// User bấm nút đóng của màn loading toàn màn (hoặc Không thử lại ở màn
  /// báo lỗi tải): thôi chờ quảng cáo. Lượt tải đang chạy vẫn tiếp tục để
  /// dùng cho lần sau.
  const AdFailure.userCancelled([
    String message = 'The user closed the ad loading screen',
  ]) : this(code: 'user_cancelled', message: message);

  /// An unknown error occurred.
  const AdFailure.unknown([String message = 'Unknown ads error', Object? cause])
    : this(code: 'unknown', message: message, cause: cause);

  /// Stable failure code for branching and analytics.
  final String code;

  /// Human-readable debug message.
  final String message;

  /// Optional original error object.
  final Object? cause;
}

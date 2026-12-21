import 'package:flutter/foundation.dart';

import '../core/results/ad_failure.dart';

/// Đổi mã lỗi tải của SDK sang [AdFailure.code].
///
/// Plugin `google_mobile_ads` trả nguyên mã của SDK từng nền tảng, và hai bên
/// đánh số khác nhau:
///
/// | Mã | Android (`LoadAdError.ErrorCode`) | iOS (`GADErrorCode`) |
/// |---|---|---|
/// | 0 | `internal_error` | `invalid_request` |
/// | 1 | `invalid_request` | `no_fill` |
/// | 2 | `network_error` | `network_error` |
/// | 3 | `no_fill` | `internal_error` (lỗi máy chủ) |
/// | 9 | (không dùng) | `no_fill` (mediation không có ad) |
/// | 11 | (khác) | `internal_error` |
///
/// Mã khác giữ nguyên dạng số.
String adLoadErrorCode(int code, TargetPlatform platform) {
  if (platform == TargetPlatform.iOS) {
    return switch (code) {
      0 => 'invalid_request',
      1 || 9 => 'no_fill',
      2 => 'network_error',
      3 || 11 => 'internal_error',
      _ => '$code',
    };
  }
  return switch (code) {
    0 => 'internal_error',
    1 => 'invalid_request',
    2 => 'network_error',
    3 => 'no_fill',
    _ => '$code',
  };
}

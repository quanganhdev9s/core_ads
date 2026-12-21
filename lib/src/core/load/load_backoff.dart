import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../config/ad_unit_ids.dart';
import '../enums/ad_type.dart';
import '../results/ad_failure.dart';

/// Nghỉ sau một lượt tải không ra ad của cả chuỗi ID, như `LoadBackoff` của
/// base Android.
///
/// Mỗi lần gọi lại (mở lại màn, tải sẵn, hẹn giờ tải lại của ô) mà chạy lại
/// cả chuỗi ngay thì là thêm vài request không khớp, kéo match rate xuống khi
/// fill thấp. Lỗi liên tiếp nghỉ lâu dần theo [delays] (mốc cuối lặp lại);
/// tải được ad thì về 0.
final class LoadBackoff {
  /// Đếm giờ bằng [now] (đồng hồ không lùi).
  LoadBackoff({required this.now, this.delays = defaultDelays})
    : assert(delays.isNotEmpty, 'delays must not be empty');

  /// 30 → 60 → 120 → 300 giây, như base Android.
  static const defaultDelays = <Duration>[
    Duration(seconds: 30),
    Duration(seconds: 60),
    Duration(seconds: 120),
    Duration(seconds: 300),
  ];

  /// Khoảng nghỉ sau lần lỗi thứ 1, 2, ...; mốc cuối lặp lại.
  final List<Duration> delays;

  /// Đồng hồ không lùi (thời gian đã trôi).
  final Duration Function() now;

  int _failures = 0;
  Duration _blockedUntil = Duration.zero;

  /// Số lần lỗi liên tiếp.
  int get failures => _failures;

  /// Lượt tải mới phải chờ: lượt trước lỗi chưa đủ khoảng nghỉ.
  bool get isBlocked => now() < _blockedUntil;

  /// Còn bao lâu nữa mới được tải lại; [Duration.zero] là tải được ngay.
  Duration get remaining {
    final left = _blockedUntil - now();
    return left > Duration.zero ? left : Duration.zero;
  }

  /// Ghi một lượt tải không ra ad: nghỉ theo mốc kế tiếp.
  void onFailure() {
    final delay = delays[math.min(_failures, delays.length - 1)];
    _failures++;
    _blockedUntil = now() + delay;
  }

  /// Tải được ad: hết nghỉ, đếm lại từ đầu.
  void onSuccess() {
    _failures = 0;
    _blockedUntil = Duration.zero;
  }
}

/// Khoảng nghỉ của mọi chuỗi ID trong app.
///
/// - Khoá theo loại ad và danh sách ID: các placement cùng chuỗi ID dùng chung
///   một khoảng nghỉ (như `AdIdPool` của base Android).
/// - Giữ qua các lần `CoreAds.initialize` (JSON mới, đổi FULL / BASIC); chuỗi
///   không còn trong cấu hình mới thì bị bỏ ([retainChainsOf]).
/// - Reward và rewarded interstitial không nghỉ: user tự bấm xem.
/// - Chỉ tính lượt AdMob đã nhận request mà không trả ad ([countsAsNoAd]); mất
///   mạng, lỗi mạng không tính, nên có mạng lại là tải được ngay.
final class AdsLoadBackoff {
  AdsLoadBackoff._();

  /// Bảng dùng chung của package.
  static final AdsLoadBackoff instance = AdsLoadBackoff._();

  /// Đồng hồ không lùi: chỉnh giờ máy không ảnh hưởng khoảng nghỉ.
  static final Stopwatch _clock = Stopwatch()..start();

  /// Test thay đồng hồ để tua giờ.
  @visibleForTesting
  Duration Function()? debugNow;

  final Map<String, LoadBackoff> _chains = {};

  /// Mã lỗi tính vào khoảng nghỉ: AdMob nhận request mà không có ad
  /// (`no_fill`), hoặc từ chối request / lỗi phía máy chủ (`invalid_request`,
  /// `internal_error`); gửi lại ngay cũng ra như cũ.
  static const _noAdCodes = {'no_fill', 'invalid_request', 'internal_error'};

  /// [failure] có tính vào khoảng nghỉ không.
  static bool countsAsNoAd(AdFailure failure) =>
      _noAdCodes.contains(failure.code);

  /// Loại ad [type] có nghỉ sau no-fill không (reward thì không).
  static bool appliesTo(AdType type) =>
      type != AdType.rewarded && type != AdType.rewardedInterstitial;

  Duration _now() => debugNow?.call() ?? _clock.elapsed;

  static String _key(AdType type, List<String> ids) =>
      '${type.name}|${ids.join('|')}';

  /// Còn bao lâu nữa chuỗi [ids] của [type] mới được tải lại.
  Duration remaining(AdType type, List<String> ids) {
    if (!appliesTo(type) || ids.isEmpty) return Duration.zero;
    return _chains[_key(type, ids)]?.remaining ?? Duration.zero;
  }

  /// Chuỗi [ids] vừa tải được ad: hết nghỉ.
  void onLoaded(AdType type, List<String> ids) {
    _chains.remove(_key(type, ids));
  }

  /// Chuỗi [ids] tải lỗi với [failure]. Trả khoảng nghỉ vừa đặt, hoặc null
  /// khi lỗi này không tính.
  Duration? onFailed(AdType type, List<String> ids, AdFailure failure) {
    if (!appliesTo(type) || ids.isEmpty || !countsAsNoAd(failure)) {
      return null;
    }
    final backoff = _chains.putIfAbsent(
      _key(type, ids),
      () => LoadBackoff(now: _now),
    )..onFailure();
    return backoff.remaining;
  }

  /// Bỏ khoảng nghỉ của các chuỗi không còn trong [adUnitIds].
  void retainChainsOf(AdUnitIds adUnitIds) {
    final used = {
      for (final entry in adUnitIds.typedValues.entries)
        _key(entry.key.type, entry.value.ids),
    };
    _chains.removeWhere((key, _) => !used.contains(key));
  }

  /// Bỏ mọi khoảng nghỉ (`CoreAds.dispose`).
  void clear() => _chains.clear();

  /// Bỏ mọi khoảng nghỉ và đồng hồ giả của test.
  @visibleForTesting
  void reset() {
    clear();
    debugNow = null;
  }
}

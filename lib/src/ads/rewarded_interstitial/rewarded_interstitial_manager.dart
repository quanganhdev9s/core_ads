import 'dart:async';

import '../../core/cache/ad_expiry.dart';
import '../../core/config/ad_placement.dart';
import '../../core/enums/ad_load_status.dart';
import '../../core/fullscreen/fullscreen_ad_controller.dart';
import '../../core/results/ad_failure.dart';
import '../../core/results/ad_result.dart';
import '../../services/ads_service.dart';
import '../../managers/ad_manager.dart';
import '../../consent/consent_manager.dart';

/// Manages rewarded interstitial ad preload, show, reward callback, and reload flow.
class RewardedInterstitialManager
    implements LendableAdManager<RewardedInterstitialManager> {
  /// Creates a rewarded interstitial manager.
  RewardedInterstitialManager({
    required this.service,
    required this.consentManager,
    required this.placement,
    required this.fullscreenAdController,
    required this.preloadAfterShow,
    Duration expiration = AdExpiry.defaultTtl,
    DateTime Function()? now,
    this.takeLoaded,
  }) : _expiry = AdExpiry(ttl: expiration, now: now);

  final AdsService service;
  final ConsentManager consentManager;
  final AdPlacement placement;
  final FullscreenAdController fullscreenAdController;
  final bool preloadAfterShow;

  /// Lấy ad đã tải mà chưa hiện của placement khác cùng chuỗi ID trước khi
  /// gửi request; true = đã lấy được, không tải nữa.
  final bool Function()? takeLoaded;

  final AdExpiry _expiry;

  AdLoadStatus _status = AdLoadStatus.idle;
  Future<AdResult<void>>? _loadFuture;

  /// Ad của manager này đang hiện.
  bool _showing = false;

  /// Ad quá hạn dùng được báo là `idle` để luồng hiện tải lại ad mới.
  @override
  AdLoadStatus get status => isExpired ? AdLoadStatus.idle : _status;

  /// Ad đã tải mà chưa hiện đã quá hạn dùng ([AdExpiry]).
  bool get isExpired => _status == AdLoadStatus.ready && _expiry.isExpired;

  @override
  bool get canShow =>
      _status == AdLoadStatus.ready &&
      !isExpired &&
      !fullscreenAdController.isShowing;

  @override
  Future<AdResult<void>> load() async {
    if (_status == AdLoadStatus.ready) {
      if (!isExpired) return const AdResult.success(null);
      _discardExpired();
    }

    final existingLoad = _loadFuture;
    if (existingLoad != null) {
      return existingLoad;
    }

    final loadFuture = _load();
    _loadFuture = loadFuture;

    try {
      return await loadFuture;
    } finally {
      if (identical(_loadFuture, loadFuture)) {
        _loadFuture = null;
      }
    }
  }

  Future<AdResult<void>> _load() async {
    if (!consentManager.canRequestAds) {
      _status = AdLoadStatus.failed;
      return const AdResult.failure(AdFailure.consentDenied());
    }

    if (takeLoaded?.call() ?? false) return const AdResult.success(null);

    _status = AdLoadStatus.loading;
    final result = await service.load(placement);
    _status = result.isSuccess ? AdLoadStatus.ready : AdLoadStatus.failed;
    if (result.isSuccess) {
      _expiry.markLoaded();
    } else {
      _expiry.reset();
    }

    return result;
  }

  /// Còn gì để chuyển sang manager của lần khởi tạo sau ([adopt]): ad đã tải
  /// còn hạn, hoặc lượt tải đang chạy.
  bool get canHandOver =>
      (_status == AdLoadStatus.ready && !isExpired) || _loadFuture != null;

  @override
  bool get hasFreshAd =>
      _status == AdLoadStatus.ready && !isExpired && !_showing;

  @override
  bool get canLend => hasFreshAd && _loadFuture == null;

  @override
  bool get canReceive =>
      !_showing && _loadFuture == null && _status != AdLoadStatus.loading;

  @override
  DateTime? get loadedAt => hasFreshAd ? _expiry.loadedAt : null;

  @override
  void dropExpiredAd() {
    if (isExpired) _discardExpired();
  }

  @override
  void takeAdOf(RewardedInterstitialManager other) {
    final kept = hasFreshAd ? _expiry.loadedAt : null;
    _status = AdLoadStatus.ready;
    _expiry.markLoadedAt(other._expiry.loadedAt!);
    if (kept == null) {
      other._status = AdLoadStatus.idle;
      other._expiry.reset();
    } else {
      other._expiry.markLoadedAt(kept);
    }
  }

  /// Nhận ad đã tải, hoặc lượt tải đang chạy, của [previous]: manager cùng
  /// placement, cùng chuỗi ID của lần khởi tạo trước (CoreAds khởi tạo lại
  /// với cùng service). Giữ giờ tải gốc của ad.
  void adopt(RewardedInterstitialManager previous) {
    void copy() {
      _status = previous._status;
      final loadedAt = previous._expiry.loadedAt;
      loadedAt == null ? _expiry.reset() : _expiry.markLoadedAt(loadedAt);
    }

    final pending = previous._loadFuture;
    if (pending == null) return copy();
    _status = AdLoadStatus.loading;
    late final Future<AdResult<void>> adopted;
    Future<AdResult<void>> follow() async {
      try {
        return await pending;
      } finally {
        if (identical(_loadFuture, adopted)) {
          _loadFuture = null;
          copy();
        }
      }
    }

    adopted = follow();
    _loadFuture = adopted;
  }

  /// Bỏ ad quá hạn (giải phóng ad của SDK) để lần tải sau lấy ad mới.
  void _discardExpired() {
    _status = AdLoadStatus.idle;
    _expiry.reset();
    unawaited(service.clear(placement));
  }

  /// Shows the preloaded rewarded interstitial ad.
  Future<AdResult<void>> show({required void Function() onRewardEarned}) async {
    if (_status != AdLoadStatus.ready) {
      return const AdResult.failure(AdFailure.notReady());
    }

    if (isExpired) {
      _discardExpired();
      return const AdResult.failure(
        AdFailure(code: 'expired', message: 'Loaded ad has expired.'),
      );
    }

    final lockResult = fullscreenAdController.tryAcquire(placement);
    if (lockResult.isFailure) {
      return lockResult;
    }

    final AdResult<void> result;
    _showing = true;
    try {
      result = await service.showRewardedInterstitial(
        placement: placement,
        onRewardEarned: onRewardEarned,
      );
    } finally {
      _showing = false;
      fullscreenAdController.release(placement);
    }
    _status = result.isSuccess ? AdLoadStatus.idle : AdLoadStatus.failed;
    _expiry.reset();

    if (result.isSuccess) {
      // Tính vào khoảng cách như Interstitial, từ lúc user đóng ad; hiện lỗi
      // thì không ghi (như base Android).
      fullscreenAdController.markShown(placement);
      if (preloadAfterShow) {
        unawaited(load());
      }
    }

    return result;
  }

  @override
  Future<void> dispose() async {
    _loadFuture = null;
    _status = AdLoadStatus.idle;
    _expiry.reset();
  }
}

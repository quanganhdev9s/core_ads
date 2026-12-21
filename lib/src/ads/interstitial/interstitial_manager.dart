import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import '../../core/cache/ad_expiry.dart';
import '../../core/config/ad_placement.dart';
import '../../core/enums/ad_load_status.dart';
import '../../core/fullscreen/fullscreen_ad_controller.dart';
import '../../core/results/ad_failure.dart';
import '../../core/results/ad_result.dart';
import '../../services/ads_service.dart';
import '../../managers/ad_manager.dart';
import '../../consent/consent_manager.dart';

/// Manages interstitial ad preload, show, and reload flow.
class InterstitialManager implements LendableAdManager<InterstitialManager> {
  /// Creates an interstitial manager.
  InterstitialManager({
    required this.service,
    required this.consentManager,
    required this.placement,
    required this.fullscreenAdController,
    required this.preloadAfterShow,
    Duration expiration = AdExpiry.defaultTtl,
    DateTime Function()? now,
    bool? Function()? screenIsLandscape,
    this.takeLoaded,
  }) : _expiry = AdExpiry(ttl: expiration, now: now),
       _screenIsLandscape = screenIsLandscape ?? _implicitViewIsLandscape;

  final AdsService service;
  final ConsentManager consentManager;
  final AdPlacement placement;
  final FullscreenAdController fullscreenAdController;
  final bool preloadAfterShow;

  /// Lấy ad đã tải mà chưa hiện của placement khác cùng chuỗi ID trước khi
  /// gửi request; true = đã lấy được, không tải nữa.
  final bool Function()? takeLoaded;

  final AdExpiry _expiry;
  final bool? Function() _screenIsLandscape;
  bool? _loadedInLandscape;

  /// Màn hình nằm ngang lúc ad đang chờ được tải xong; null khi chưa có ad
  /// hoặc không biết. SDK hiện inter theo chiều lúc tải, bất kể màn bên dưới,
  /// nên native toàn màn sau inter khoá theo chiều này.
  bool? get loadedInLandscape =>
      _status == AdLoadStatus.ready ? _loadedInLandscape : null;

  static bool? _implicitViewIsLandscape() {
    final size = PlatformDispatcher.instance.implicitView?.physicalSize;
    if (size == null || size.isEmpty) return null;
    return size.width > size.height;
  }

  AdLoadStatus _status = AdLoadStatus.idle;
  Future<AdResult<void>>? _loadFuture;

  /// Ad của manager này đang hiện.
  bool _showing = false;

  /// Ad của manager này đang hiện.
  bool get isShowing => _showing;

  /// Ad quá hạn dùng được báo là `idle` để luồng hiện tải lại ad mới.
  @override
  AdLoadStatus get status => isExpired ? AdLoadStatus.idle : _status;

  /// Ad đã tải mà chưa hiện đã quá hạn dùng ([AdExpiry]).
  bool get isExpired => _status == AdLoadStatus.ready && _expiry.isExpired;

  @override
  bool get canShow {
    if (_status != AdLoadStatus.ready ||
        isExpired ||
        fullscreenAdController.isShowing) {
      return false;
    }

    return fullscreenAdController.canShow(placement).isSuccess;
  }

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
      _loadedInLandscape = _screenIsLandscape();
    } else {
      _expiry.reset();
    }

    return result;
  }

  /// Còn gì để chuyển sang manager của lần khởi tạo sau ([adopt]): ad đã tải
  /// còn hạn, hoặc lượt tải đang chạy.
  bool get canHandOver =>
      !_showing &&
      ((_status == AdLoadStatus.ready && !isExpired) || _loadFuture != null);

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
  void takeAdOf(InterstitialManager other) {
    final kept = hasFreshAd
        ? (loadedAt: _expiry.loadedAt!, landscape: _loadedInLandscape)
        : null;
    _status = AdLoadStatus.ready;
    _expiry.markLoadedAt(other._expiry.loadedAt!);
    _loadedInLandscape = other._loadedInLandscape;
    if (kept == null) {
      other._status = AdLoadStatus.idle;
      other._expiry.reset();
      other._loadedInLandscape = null;
    } else {
      other._expiry.markLoadedAt(kept.loadedAt);
      other._loadedInLandscape = kept.landscape;
    }
  }

  /// Nhận ad đã tải, hoặc lượt tải đang chạy, của [previous]: manager cùng
  /// placement, cùng chuỗi ID của lần khởi tạo trước (CoreAds khởi tạo lại
  /// với cùng service). Giữ giờ tải gốc của ad.
  void adopt(InterstitialManager previous) {
    void copy() {
      _status = previous._status;
      final loadedAt = previous._expiry.loadedAt;
      loadedAt == null ? _expiry.reset() : _expiry.markLoadedAt(loadedAt);
      _loadedInLandscape = previous._loadedInLandscape;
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

  /// Shows the preloaded interstitial ad.
  Future<AdResult<void>> show({
    void Function()? onShown,
    bool ignoreCooldown = false,
  }) async {
    if (_status != AdLoadStatus.ready) {
      return const AdResult.failure(AdFailure.notReady());
    }

    if (isExpired) {
      _discardExpired();
      return const AdResult.failure(
        AdFailure(code: 'expired', message: 'Loaded ad has expired.'),
      );
    }

    if (!ignoreCooldown) {
      final cooldownResult = fullscreenAdController.canShow(placement);
      if (cooldownResult.isFailure) {
        return cooldownResult;
      }
    }

    final lockResult = fullscreenAdController.tryAcquire(placement);
    if (lockResult.isFailure) {
      return lockResult;
    }

    final AdResult<void> result;
    _showing = true;
    try {
      result = await service.show(placement, onShown: onShown);
    } finally {
      _showing = false;
      fullscreenAdController.release(placement);
    }
    _status = result.isSuccess ? AdLoadStatus.idle : AdLoadStatus.failed;
    _expiry.reset();

    if (result.isSuccess) {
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

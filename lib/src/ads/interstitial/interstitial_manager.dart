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
class InterstitialManager implements AdManager {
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
  }) : _expiry = AdExpiry(ttl: expiration, now: now),
       _screenIsLandscape = screenIsLandscape ?? _implicitViewIsLandscape;

  final AdsService service;
  final ConsentManager consentManager;
  final AdPlacement placement;
  final FullscreenAdController fullscreenAdController;
  final bool preloadAfterShow;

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
    try {
      result = await service.show(placement, onShown: onShown);
    } finally {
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

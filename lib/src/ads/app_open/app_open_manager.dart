import 'dart:async';

import '../../core/config/ad_placement.dart';
import '../../core/enums/ad_load_status.dart';
import '../../core/fullscreen/fullscreen_ad_controller.dart';
import '../../core/results/ad_failure.dart';
import '../../core/results/ad_result.dart';
import '../../services/ads_service.dart';
import '../../managers/ad_manager.dart';
import '../../consent/consent_manager.dart';

/// Manages app open ad cache, expiration, and show flow.
class AppOpenManager implements LendableAdManager<AppOpenManager> {
  /// Creates an app open manager.
  AppOpenManager({
    required this.service,
    required this.consentManager,
    required this.placement,
    required this.fullscreenAdController,
    required this.preloadAfterShow,
    this.expiration = const Duration(minutes: 60),
    DateTime Function()? now,
    this.takeLoaded,
  }) : _now = now ?? DateTime.now;

  final AdsService service;
  final ConsentManager consentManager;
  final AdPlacement placement;
  final FullscreenAdController fullscreenAdController;
  final bool preloadAfterShow;
  final Duration expiration;
  final DateTime Function() _now;

  /// Lấy ad đã tải mà chưa hiện của placement khác cùng chuỗi ID trước khi
  /// gửi request; true = đã lấy được, không tải nữa.
  final bool Function()? takeLoaded;

  AdLoadStatus _status = AdLoadStatus.idle;
  DateTime? _loadedAt;
  bool _isShowing = false;
  Future<AdResult<void>>? _loadFuture;

  @override
  AdLoadStatus get status => _status;

  @override
  bool get canShow {
    if (_isShowing ||
        _status != AdLoadStatus.ready ||
        isExpired ||
        fullscreenAdController.isShowing) {
      return false;
    }

    return fullscreenAdController.canShow(placement).isSuccess;
  }

  /// Whether the cached app open ad has expired.
  bool get isExpired {
    final loadedAt = _loadedAt;
    if (loadedAt == null) {
      return true;
    }

    return _now().difference(loadedAt) >= expiration;
  }

  /// Còn gì để chuyển sang manager của lần khởi tạo sau ([adopt]): ad đã tải
  /// còn hạn, hoặc lượt tải đang chạy.
  bool get canHandOver => hasFreshAd || _loadFuture != null;

  @override
  bool get hasFreshAd =>
      _status == AdLoadStatus.ready && !isExpired && !_isShowing;

  @override
  bool get canLend => hasFreshAd && _loadFuture == null;

  @override
  bool get canReceive =>
      !_isShowing && _loadFuture == null && _status != AdLoadStatus.loading;

  @override
  DateTime? get loadedAt => hasFreshAd ? _loadedAt : null;

  @override
  void dropExpiredAd() {
    if (_status != AdLoadStatus.ready || !isExpired) return;
    _status = AdLoadStatus.idle;
    _loadedAt = null;
    unawaited(service.clear(placement));
  }

  @override
  void takeAdOf(AppOpenManager other) {
    final kept = hasFreshAd ? _loadedAt : null;
    _status = AdLoadStatus.ready;
    _loadedAt = other._loadedAt;
    other._loadedAt = kept;
    if (kept == null) other._status = AdLoadStatus.idle;
  }

  /// Nhận ad đã tải, hoặc lượt tải đang chạy, của [previous]: manager cùng
  /// placement, cùng chuỗi ID của lần khởi tạo trước (CoreAds khởi tạo lại
  /// với cùng service). Giữ giờ tải gốc của ad.
  void adopt(AppOpenManager previous) {
    void copy() {
      _status = previous._status;
      _loadedAt = previous._loadedAt;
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

  @override
  Future<AdResult<void>> load() async {
    if (_status == AdLoadStatus.ready) {
      return const AdResult.success(null);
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
    if (result.isSuccess) {
      _status = AdLoadStatus.ready;
      _loadedAt = _now();
    } else {
      _status = AdLoadStatus.failed;
      _loadedAt = null;
    }

    return result;
  }

  /// Shows the app open ad only when it is ready and not expired.
  Future<AdResult<void>> show({void Function()? onShown}) async {
    if (_isShowing) {
      return const AdResult.failure(
        AdFailure(
          code: 'already_showing',
          message: 'App open ad is already showing.',
        ),
      );
    }

    if (_status != AdLoadStatus.ready) {
      return const AdResult.failure(AdFailure.notReady());
    }

    if (isExpired) {
      _status = AdLoadStatus.failed;
      _loadedAt = null;
      return const AdResult.failure(
        AdFailure(code: 'expired', message: 'App open ad has expired.'),
      );
    }

    final cooldownResult = fullscreenAdController.canShow(placement);
    if (cooldownResult.isFailure) {
      return cooldownResult;
    }

    final lockResult = fullscreenAdController.tryAcquire(placement);
    if (lockResult.isFailure) {
      return lockResult;
    }

    _isShowing = true;
    final AdResult<void> result;
    try {
      result = await service.show(placement, onShown: onShown);
    } finally {
      _isShowing = false;
      fullscreenAdController.release(placement);
    }
    _status = result.isSuccess ? AdLoadStatus.idle : AdLoadStatus.failed;

    if (result.isSuccess) {
      fullscreenAdController.markShown(placement);
      if (preloadAfterShow) {
        unawaited(load());
      }
    }

    return result;
  }

  /// Handles an app resume event.
  ///
  /// Shows a valid cached app open ad. If none is ready, or the cached ad is
  /// expired, this method loads a fresh ad instead.
  Future<AdResult<void>> handleAppResume() async {
    if (_isShowing || _status == AdLoadStatus.loading) {
      return const AdResult.success(null);
    }

    if (_status != AdLoadStatus.ready) {
      return load();
    }

    if (isExpired) {
      _status = AdLoadStatus.failed;
      _loadedAt = null;
      return load();
    }

    return show();
  }

  @override
  Future<void> dispose() async {
    _status = AdLoadStatus.idle;
    _loadedAt = null;
    _isShowing = false;
    _loadFuture = null;
  }
}

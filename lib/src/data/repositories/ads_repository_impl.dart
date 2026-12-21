import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/config/ad_placement.dart';
import '../../core/config/ads_config.dart';
import '../../core/consent/ads_consent_notifier.dart';
import '../../core/enums/ad_type.dart';
import '../../core/events/ads_consent_event.dart';
import '../../core/events/ads_failure_event.dart';
import '../../core/fullscreen/fullscreen_ad_controller.dart';
import '../../core/fullscreen/fullscreen_ad_cooldown_config.dart';
import '../../core/load/ads_load_notifier.dart';
import '../../core/logging/ads_logger.dart';
import '../../core/network/network_gated_ads_service.dart';
import '../../core/results/ad_failure.dart';
import '../../core/results/ad_result.dart';
import '../../core/enums/ad_load_status.dart';
import '../../domain/repositories/ads_repository.dart';
import '../../ads/app_open/app_open_manager.dart';
import '../../ads/banner/banner_ad_config.dart';
import '../../ads/banner/banner_manager.dart';
import '../../ads/interstitial/interstitial_manager.dart';
import '../../ads/native/native_manager.dart';
import '../../ads/rewarded/reward_manager.dart';
import '../../ads/rewarded_interstitial/rewarded_interstitial_manager.dart';
import '../../consent/consent_manager.dart';
import '../../services/ads_service.dart';
import '../../services/native_ad_drawn.dart';
import '../../services/native_ad_transfer.dart';

/// Default repository that coordinates app calls with ad managers.
class AdsRepositoryImpl implements AdsRepository {
  /// Creates an ads repository.
  AdsRepositoryImpl({
    required this.config,
    required this.service,
    ConsentManager? consentManager,
    FullscreenAdController? fullscreenAdController,
  }) : consentManager = consentManager ?? ConsentManager(),
       fullscreenAdController =
           fullscreenAdController ??
           FullscreenAdController(cooldown: config.fullscreenCooldown),
       _managerService = NetworkGatedAdsService(
         service,
         adUnitIdsFor: config.adUnitIds.idsFor,
         logger: AdsLogger(enabled: config.enableDebugLogs),
       ) {
    this.fullscreenAdController.updateCooldown(config.fullscreenCooldown);
  }

  /// Runtime ads configuration.
  final AdsConfig config;

  /// SDK-facing ads service.
  final AdsService service;

  /// [service] cho các manager: chặn request khi mất mạng hoặc khi chuỗi ID
  /// đang nghỉ sau no-fill.
  final AdsService _managerService;

  /// Consent lifecycle manager.
  final ConsentManager consentManager;

  /// Shared fullscreen ad controller.
  final FullscreenAdController fullscreenAdController;

  final Map<AdPlacement, BannerManager> _bannerManagers = {};
  final Map<AdPlacement, InterstitialManager> _interstitialManagers = {};
  final Map<AdPlacement, RewardManager> _rewardManagers = {};
  final Map<AdPlacement, RewardedInterstitialManager>
  _rewardedInterstitialManagers = {};
  final Map<AdPlacement, AppOpenManager> _appOpenManagers = {};
  final Map<AdPlacement, NativeManager> _nativeManagers = {};

  late final AdsLogger _logger = AdsLogger(enabled: config.enableDebugLogs);

  @override
  Future<AdResult<void>> initialize() async {
    final consentResult = await consentManager.requestConsent(config);
    AdsConsentNotifier.instance.notify(
      AdsConsentEvent(
        result: consentResult,
        canRequestAds: consentManager.canRequestAds,
      ),
    );

    if (consentResult.isFailure) {
      return consentResult;
    }

    if (!consentManager.canRequestAds) {
      return const AdResult.success(null);
    }

    final initializeResult = await service.initialize(config);
    if (initializeResult.isFailure) {
      return initializeResult;
    }

    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    AdsLoadNotifier.instance.notify(placement, AdLoadStatus.loading);

    NativeManager? nativeManager;
    final result = await switch (placement.type) {
      AdType.banner => _bannerManager(placement).load(config: bannerConfig),
      AdType.interstitial => _interstitialManager(placement).load(),
      AdType.rewarded => _rewardManager(placement).load(),
      AdType.rewardedInterstitial => _rewardedInterstitialManager(
        placement,
      ).load(),
      AdType.native => (nativeManager = _nativeManager(placement)).load(),
      AdType.appOpen => _appOpenManager(placement).load(),
    };

    if (nativeManager != null &&
        !identical(nativeManager, _nativeManagers[placement])) {
      return const AdResult.failure(
        AdFailure(code: 'load_cancelled', message: 'Native ad load cancelled'),
      );
    }

    switch (result) {
      case AdSuccess<void>():
        AdsLoadNotifier.instance.notify(placement, AdLoadStatus.ready);
      case AdFailed<void>(failure: final failure):
        AdsLoadNotifier.instance.notify(
          placement,
          AdLoadStatus.failed,
          failure: failure,
        );
    }

    _emitLoadFailure(placement, result);
    return result;
  }

  @override
  AdLoadStatus getStatus(AdPlacement placement) {
    return switch (placement.type) {
      AdType.banner => _bannerManagers[placement]?.status ?? AdLoadStatus.idle,
      AdType.interstitial =>
        _interstitialManagers[placement]?.status ?? AdLoadStatus.idle,
      AdType.rewarded =>
        _rewardManagers[placement]?.status ?? AdLoadStatus.idle,
      AdType.rewardedInterstitial =>
        _rewardedInterstitialManagers[placement]?.status ?? AdLoadStatus.idle,
      AdType.native => _nativeManagers[placement]?.status ?? AdLoadStatus.idle,
      AdType.appOpen =>
        _appOpenManagers[placement]?.status ?? AdLoadStatus.idle,
    };
  }

  @override
  bool canAttemptShow(AdPlacement placement) {
    if (placement.type == AdType.banner || placement.type == AdType.native) {
      return false;
    }
    return consentManager.canRequestAds &&
        !fullscreenAdController.isShowing &&
        fullscreenAdController.canShow(placement).isSuccess;
  }

  /// Inter của [placement] được tải lúc màn hình nằm ngang hay không (xem
  /// [InterstitialManager.loadedInLandscape]).
  bool? interstitialLoadedInLandscape(AdPlacement placement) =>
      _interstitialManagers[placement]?.loadedInLandscape;

  @override
  bool canShow(AdPlacement placement) {
    return switch (placement.type) {
      AdType.banner => false,
      AdType.interstitial => _interstitialManagers[placement]?.canShow ?? false,
      AdType.rewarded => _rewardManagers[placement]?.canShow ?? false,
      AdType.rewardedInterstitial =>
        _rewardedInterstitialManagers[placement]?.canShow ?? false,
      AdType.native => false,
      AdType.appOpen => _appOpenManagers[placement]?.canShow ?? false,
    };
  }

  @override
  void updateFullscreenCooldown(FullscreenAdCooldownConfig cooldown) {
    fullscreenAdController.updateCooldown(cooldown);
  }

  @override
  void markFullscreenShown(AdPlacement placement) {
    fullscreenAdController.markShown(placement);
  }

  @override
  Widget banner(AdPlacement placement) {
    if (placement.type != AdType.banner) {
      return const SizedBox.shrink();
    }

    _bannerManager(placement);
    return service.banner(placement);
  }

  @override
  Widget nativeAd(AdPlacement placement) {
    if (placement.type != AdType.native) {
      return const SizedBox.shrink();
    }

    // Ad đã gắn vào widget thì không còn tính hạn dùng.
    _nativeManager(placement).markRendered();
    return service.nativeAd(placement);
  }

  @override
  Future<AdResult<void>> showInterstitial(
    AdPlacement placement, {
    void Function()? onShown,
    bool ignoreCooldown = false,
  }) {
    if (placement.type != AdType.interstitial) {
      return Future.value(_invalidPlacement(placement, AdType.interstitial));
    }

    return _interstitialManager(
      placement,
    ).show(onShown: onShown, ignoreCooldown: ignoreCooldown);
  }

  @override
  Future<AdResult<void>> showRewarded({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) {
    if (placement.type != AdType.rewarded) {
      return Future.value(_invalidPlacement(placement, AdType.rewarded));
    }

    return _rewardManager(placement).show(onRewardEarned: onRewardEarned);
  }

  @override
  Future<AdResult<void>> showRewardedInterstitial({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) {
    if (placement.type != AdType.rewardedInterstitial) {
      return Future.value(
        _invalidPlacement(placement, AdType.rewardedInterstitial),
      );
    }

    return _rewardedInterstitialManager(
      placement,
    ).show(onRewardEarned: onRewardEarned);
  }

  @override
  Future<AdResult<void>> showAppOpen(
    AdPlacement placement, {
    void Function()? onShown,
  }) {
    if (placement.type != AdType.appOpen) {
      return Future.value(_invalidPlacement(placement, AdType.appOpen));
    }

    return _appOpenManager(placement).show(onShown: onShown);
  }

  @override
  Future<AdResult<void>> handleAppResume(AdPlacement placement) {
    if (placement.type != AdType.appOpen) {
      return Future.value(_invalidPlacement(placement, AdType.appOpen));
    }

    return _appOpenManager(placement).handleAppResume();
  }

  @override
  Future<void> clear(AdPlacement placement) async {
    switch (placement.type) {
      case AdType.banner:
        await _bannerManagers.remove(placement)?.dispose();
      case AdType.interstitial:
        await _interstitialManagers.remove(placement)?.dispose();
      case AdType.rewarded:
        await _rewardManagers.remove(placement)?.dispose();
      case AdType.rewardedInterstitial:
        await _rewardedInterstitialManagers.remove(placement)?.dispose();
      case AdType.appOpen:
        await _appOpenManagers.remove(placement)?.dispose();
      case AdType.native:
        final manager = _nativeManagers.remove(placement);
        final clearing = service.clear(placement);
        await manager?.dispose();
        await clearing;
        return;
    }

    await service.clear(placement);
  }

  @override
  Future<void> clearType(AdType type) async {
    final placements = <AdPlacement>{
      ..._bannerManagers.keys,
      ..._interstitialManagers.keys,
      ..._rewardManagers.keys,
      ..._rewardedInterstitialManagers.keys,
      ..._appOpenManagers.keys,
      ..._nativeManagers.keys,
    }.where((placement) => placement.type == type).toList();

    for (final placement in placements) {
      await clear(placement);
    }

    await service.clearType(type);
  }

  BannerManager _bannerManager(AdPlacement placement) {
    return _bannerManagers.putIfAbsent(
      placement,
      () => BannerManager(
        service: _managerService,
        consentManager: consentManager,
        placement: placement,
      ),
    );
  }

  InterstitialManager _interstitialManager(AdPlacement placement) {
    return _interstitialManagers.putIfAbsent(
      placement,
      () => InterstitialManager(
        service: _managerService,
        consentManager: consentManager,
        placement: placement,
        fullscreenAdController: fullscreenAdController,
        preloadAfterShow: placement.preloadAfterShow,
      ),
    );
  }

  RewardManager _rewardManager(AdPlacement placement) {
    return _rewardManagers.putIfAbsent(
      placement,
      () => RewardManager(
        service: _managerService,
        consentManager: consentManager,
        placement: placement,
        fullscreenAdController: fullscreenAdController,
        preloadAfterShow: placement.preloadAfterShow,
      ),
    );
  }

  RewardedInterstitialManager _rewardedInterstitialManager(
    AdPlacement placement,
  ) {
    return _rewardedInterstitialManagers.putIfAbsent(
      placement,
      () => RewardedInterstitialManager(
        service: _managerService,
        consentManager: consentManager,
        placement: placement,
        fullscreenAdController: fullscreenAdController,
        preloadAfterShow: placement.preloadAfterShow,
      ),
    );
  }

  AppOpenManager _appOpenManager(AdPlacement placement) {
    return _appOpenManagers.putIfAbsent(
      placement,
      () => AppOpenManager(
        service: _managerService,
        consentManager: consentManager,
        placement: placement,
        fullscreenAdController: fullscreenAdController,
        preloadAfterShow: placement.preloadAfterShow,
      ),
    );
  }

  NativeManager _nativeManager(AdPlacement placement) {
    return _nativeManagers.putIfAbsent(
      placement,
      () => NativeManager(
        service: _managerService,
        consentManager: consentManager,
        placement: placement,
        takeReusable: config.nativeCheck?.reusesFor(placement) ?? false
            ? () => _takeNativeCheck(placement)
            : null,
      ),
    );
  }

  /// Chờ native của [placement] vẽ khung đầu trên màn ([NativeAdDrawn]); null
  /// khi service không báo được.
  Future<bool?> nativeDrawn(AdPlacement placement) async {
    final Object drawn = service;
    if (drawn is! NativeAdDrawn) return null;
    return drawn.nativeDrawn(placement);
  }

  /// Headline của native đang giữ cho [placement] (dùng cho `native_check`).
  Future<String?> nativeHeadline(AdPlacement placement) async {
    final Object transfer = service;
    if (transfer is! NativeAdTransfer) return null;
    if (!(_nativeManagers[placement]?.hasCachedNativeAd ?? false)) return null;
    return transfer.nativeHeadline(placement);
  }

  /// [to] lấy ad của `native_check` nếu còn sẵn, chưa quá hạn và chưa ai
  /// lấy, như `native_home_feed` của base Android. Trả giờ tải gốc, null =
  /// không lấy được (tự tải như thường).
  Future<DateTime?> _takeNativeCheck(AdPlacement to) async {
    final check = config.nativeCheck;
    final Object transfer = service;
    if (check == null || transfer is! NativeAdTransfer) return null;
    final from = check.placement;
    final manager = _nativeManagers[from];
    final loadedAt = manager?.loadedAt;
    if (manager == null || loadedAt == null) return null;
    // Giữ chỗ trước khi chờ chuyển, để hai slot cùng lúc không lấy cùng ad.
    manager.markTransferred();
    final moved = await transfer.transferNative(from: from, to: to);
    if (!moved) {
      unawaited(service.clear(from));
      return null;
    }
    _logger.log('${to.key}: reused native_check ad');
    return loadedAt;
  }

  AdResult<void> _invalidPlacement(AdPlacement placement, AdType expectedType) {
    return AdResult.failure(
      AdFailure(
        code: 'invalid_placement_type',
        message:
            'Placement ${placement.key} uses ${placement.type.name}, expected ${expectedType.name}.',
      ),
    );
  }

  void _emitLoadFailure(AdPlacement placement, AdResult<void> result) {
    if (result case AdFailed<void>(failure: final failure)) {
      config.callbacks.onFailed?.call(
        AdsFailureEvent(
          placement: placement,
          network: config.network,
          failure: failure,
        ),
      );
    }
  }

  @override
  Future<void> dispose() async {
    final managers = [
      ..._bannerManagers.values,
      ..._interstitialManagers.values,
      ..._rewardManagers.values,
      ..._rewardedInterstitialManagers.values,
      ..._appOpenManagers.values,
      ..._nativeManagers.values,
    ];

    for (final manager in managers) {
      await manager.dispose();
    }

    _bannerManagers.clear();
    _interstitialManagers.clear();
    _rewardManagers.clear();
    _rewardedInterstitialManagers.clear();
    _appOpenManagers.clear();
    _nativeManagers.clear();
    fullscreenAdController.reset();

    await service.dispose();
  }
}

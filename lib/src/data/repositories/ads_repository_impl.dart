import 'dart:async';

import 'package:flutter/foundation.dart';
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
import '../../ads/banner/banner_refresh_notifier.dart';
import '../../ads/interstitial/interstitial_manager.dart';
import '../../ads/native/native_manager.dart';
import '../../ads/rewarded/reward_manager.dart';
import '../../ads/rewarded_interstitial/rewarded_interstitial_manager.dart';
import '../../consent/consent_manager.dart';
import '../../managers/ad_manager.dart';
import '../../services/ads_service.dart';
import '../../services/full_screen_ad_transfer.dart';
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

  /// [config] gửi cho [service]: như [config], thêm việc ghi nhận impression
  /// của native cho manager (xem [releaseNative]) và kết quả SDK tự refresh
  /// banner (xem [bannerRefreshFailure]) trước khi gọi callback của app.
  late final AdsConfig _serviceConfig = config.withCallbacks(
    config.callbacks.copyWith(
      onImpression: (event) {
        if (event.placement.type == AdType.native) {
          _nativeManagers[event.placement]?.markImpressed();
        }
        config.callbacks.onImpression?.call(event);
      },
      onLoaded: (event) {
        if (event.isRefresh) _markBannerRefreshed(event.placement, null);
        config.callbacks.onLoaded?.call(event);
      },
      onFailed: (event) {
        if (event.isRefresh) {
          _markBannerRefreshed(event.placement, event.failure);
        }
        config.callbacks.onFailed?.call(event);
      },
    ),
  );

  /// Lỗi của lượt SDK tự refresh gần nhất của banner [placement]; null khi
  /// lượt refresh gần nhất thành công hoặc chưa refresh. Refresh lỗi không đổi
  /// [getStatus] (banner cũ vẫn hiện, vẫn [AdLoadStatus.ready]).
  AdFailure? bannerRefreshFailure(AdPlacement placement) =>
      _bannerManagers[placement]?.refreshFailure;

  void _markBannerRefreshed(AdPlacement placement, AdFailure? failure) {
    if (placement.type != AdType.banner) return;
    _bannerManagers[placement]?.markRefreshed(failure);
    BannerRefreshNotifier.instance.notify(placement, failure);
  }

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

    final initializeResult = await service.initialize(_serviceConfig);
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

    final manager = _interstitialManager(placement);
    takeLoadedAd(placement);
    return manager.show(onShown: onShown, ignoreCooldown: ignoreCooldown);
  }

  /// [placement] (inter) có ad đã tải, còn hạn, chưa hiện.
  bool hasInterstitialAd(AdPlacement placement) =>
      _interstitialManagers[placement]?.hasFreshAd ?? false;

  /// [placement] (inter, App Open, reward, reward inter) chưa có ad sẵn thì
  /// lấy ad đã tải, còn hạn, chưa hiện của placement khác cùng loại, cùng
  /// chuỗi ID (ad tải sớm nhất trước), như kho ad theo ID của base Android;
  /// không gửi request. [preferAdOf] (cùng loại, vd inter Splash về muộn) có
  /// ad thì lấy ad đó trước kể cả khi [placement] đã có ad; ad của [placement]
  /// khi đó sang [preferAdOf]. Không lấy khi [placement] đang tải hoặc đang
  /// hiện. Sự kiện của ad sau đó tính cho [placement]. Trả true khi đã lấy.
  bool takeLoadedAd(AdPlacement placement, {AdPlacement? preferAdOf}) {
    if (preferAdOf != null && preferAdOf.type != placement.type) {
      preferAdOf = null;
    }
    return switch (placement.type) {
      AdType.interstitial => _takeLoaded(
        _interstitialManagers,
        _interstitialManager(placement),
        placement,
        preferAdOf: preferAdOf,
      ),
      AdType.rewarded => _takeLoaded(
        _rewardManagers,
        _rewardManager(placement),
        placement,
        preferAdOf: preferAdOf,
      ),
      AdType.rewardedInterstitial => _takeLoaded(
        _rewardedInterstitialManagers,
        _rewardedInterstitialManager(placement),
        placement,
        preferAdOf: preferAdOf,
      ),
      AdType.appOpen => _takeLoaded(
        _appOpenManagers,
        _appOpenManager(placement),
        placement,
        preferAdOf: preferAdOf,
      ),
      AdType.banner || AdType.native => false,
    };
  }

  bool _takeLoaded<M extends LendableAdManager<M>>(
    Map<AdPlacement, M> managers,
    M receiver,
    AdPlacement to, {
    AdPlacement? preferAdOf,
  }) {
    final Object transfer = service;
    if (transfer is! FullScreenAdTransfer ||
        !consentManager.canRequestAds ||
        !receiver.canReceive) {
      return false;
    }
    final preferred = preferAdOf == null || preferAdOf == to
        ? null
        : managers[preferAdOf];
    final MapEntry<AdPlacement, M>? lender;
    if (preferred != null && preferred.canLend) {
      lender = MapEntry(preferAdOf!, preferred);
    } else if (receiver.hasFreshAd) {
      return false;
    } else {
      lender = _oldestLender(
        managers,
        to,
        (_, manager) => manager.canLend,
        (manager) => manager.loadedAt,
      );
    }
    if (lender == null) return false;
    receiver.dropExpiredAd();
    final from = lender.key;
    if (!transfer.swapFullScreenAd(from: from, to: to)) return false;
    receiver.takeAdOf(lender.value);
    _logger.log('${to.key}: took unused ad of ${from.key}');
    AdsLoadNotifier.instance.notify(from, lender.value.status);
    return true;
  }

  /// Placement khác [to] cùng chuỗi ID có ad cho lấy ([canLend]); ad tải sớm
  /// nhất (hết hạn trước) trước. null khi không có, hoặc [to] chưa có ID.
  MapEntry<AdPlacement, M>? _oldestLender<M>(
    Map<AdPlacement, M> managers,
    AdPlacement to,
    bool Function(AdPlacement placement, M manager) canLend,
    DateTime? Function(M manager) loadedAt,
  ) {
    final ids = config.adUnitIds.idsFor(to);
    if (ids.isEmpty) return null;
    MapEntry<AdPlacement, M>? oldest;
    for (final entry in managers.entries) {
      if (entry.key == to ||
          !canLend(entry.key, entry.value) ||
          !listEquals(config.adUnitIds.idsFor(entry.key), ids)) {
        continue;
      }
      final at = loadedAt(entry.value);
      final best = oldest == null ? null : loadedAt(oldest.value);
      if (at != null && (best == null || at.isBefore(best))) oldest = entry;
    }
    return oldest;
  }

  @override
  Future<AdResult<void>> showRewarded({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) {
    if (placement.type != AdType.rewarded) {
      return Future.value(_invalidPlacement(placement, AdType.rewarded));
    }

    final manager = _rewardManager(placement);
    takeLoadedAd(placement);
    return manager.show(onRewardEarned: onRewardEarned);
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

    final manager = _rewardedInterstitialManager(placement);
    takeLoadedAd(placement);
    return manager.show(onRewardEarned: onRewardEarned);
  }

  @override
  Future<AdResult<void>> showAppOpen(
    AdPlacement placement, {
    void Function()? onShown,
  }) {
    if (placement.type != AdType.appOpen) {
      return Future.value(_invalidPlacement(placement, AdType.appOpen));
    }

    final manager = _appOpenManager(placement);
    takeLoadedAd(placement);
    return manager.show(onShown: onShown);
  }

  @override
  Future<AdResult<void>> handleAppResume(AdPlacement placement) {
    if (placement.type != AdType.appOpen) {
      return Future.value(_invalidPlacement(placement, AdType.appOpen));
    }

    final manager = _appOpenManager(placement);
    takeLoadedAd(placement);
    return manager.handleAppResume();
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
        takeLoaded: () => takeLoadedAd(placement),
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
        takeLoaded: () => takeLoadedAd(placement),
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
        takeLoaded: () => takeLoadedAd(placement),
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
        takeLoaded: () => takeLoadedAd(placement),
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
        takeReusable: () => _takeLoadedNative(placement),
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

  /// CoreAds khởi tạo lại với cùng [service] (JSON mới, đổi FULL / BASIC):
  /// chuyển ad đã tải và lượt tải đang chạy sang [next], như kho ad theo ID của
  /// base Android sống suốt process. Placement còn trong cấu hình của [next]
  /// với cùng chuỗi ID (native: cùng template và style) được [next] giữ, kể cả
  /// giờ tải gốc; placement đã tắt hoặc đổi ID thì bỏ ad. Banner luôn bỏ (ô
  /// banner tải lại khi dựng lại). Ad toàn màn đang hiện để nguyên cho lượt
  /// hiện đó tự xong. Không huỷ [service]; repository này không dùng nữa.
  ///
  /// Gọi đồng bộ ngay khi [next] bắt đầu được dùng, trước khi [next] tải gì.
  void handOverTo(AdsRepositoryImpl next) {
    assert(identical(service, next.service));
    // Ad toàn màn hiện trong lúc [next] khởi tạo vẫn tính khoảng nghỉ.
    next.fullscreenAdController.restoreHistory(fullscreenAdController);
    final keepAds = next.consentManager.canRequestAds;
    final showing = fullscreenAdController.activePlacement;

    void handOver<M extends AdManager>(
      Map<AdPlacement, M> managers, {
      required bool Function(M manager) canHandOver,
      required M Function(AdPlacement placement) create,
      required void Function(M next, M previous) adopt,
    }) {
      for (final MapEntry(key: placement, value: manager) in managers.entries) {
        // Ad đang hiện: để nguyên.
        if (placement == showing ||
            manager is InterstitialManager && manager.isShowing) {
          continue;
        }
        final kept = keepAds && canHandOver(manager)
            ? next._keptPlacement(placement, config.adUnitIds.idsFor(placement))
            : null;
        if (kept != null) {
          adopt(create(kept), manager);
          _logger.log('${placement.key}: loaded ad kept after re-init');
          continue;
        }
        unawaited(manager.dispose());
        unawaited(service.clear(placement));
      }
    }

    handOver(
      _bannerManagers,
      canHandOver: (_) => false,
      create: next._bannerManager,
      adopt: (_, _) {},
    );
    handOver(
      _interstitialManagers,
      canHandOver: (manager) => manager.canHandOver,
      create: next._interstitialManager,
      adopt: (next, previous) => next.adopt(previous),
    );
    handOver(
      _rewardManagers,
      canHandOver: (manager) => manager.canHandOver,
      create: next._rewardManager,
      adopt: (next, previous) => next.adopt(previous),
    );
    handOver(
      _rewardedInterstitialManagers,
      canHandOver: (manager) => manager.canHandOver,
      create: next._rewardedInterstitialManager,
      adopt: (next, previous) => next.adopt(previous),
    );
    handOver(
      _appOpenManagers,
      canHandOver: (manager) => manager.canHandOver,
      create: next._appOpenManager,
      adopt: (next, previous) => next.adopt(previous),
    );
    handOver(
      _nativeManagers,
      canHandOver: (manager) => manager.canHandOver,
      create: next._nativeManager,
      adopt: (next, previous) => next.adopt(previous),
    );
  }

  /// Placement của cấu hình này trùng [previous] (cùng key, loại), cùng chuỗi
  /// ID [previousIds], native thì cùng template và style; null = không trùng.
  AdPlacement? _keptPlacement(AdPlacement previous, List<String> previousIds) {
    for (final MapEntry(key: placement, value: id)
        in config.adUnitIds.typedValues.entries) {
      if (placement != previous) continue;
      if (previousIds.isEmpty || !listEquals(id.ids, previousIds)) return null;
      if (placement.nativeFactoryId != previous.nativeFactoryId ||
          !_sameValue(
            placement.nativeStyle?.values,
            previous.nativeStyle?.values,
          )) {
        return null;
      }
      return placement;
    }
    return null;
  }

  /// So sánh giá trị dạng JSON (map, list, số, chuỗi) theo nội dung.
  static bool _sameValue(Object? a, Object? b) => switch ((a, b)) {
    (final Map<Object?, Object?> a, final Map<Object?, Object?> b) =>
      a.length == b.length &&
          a.entries.every(
            (entry) =>
                b.containsKey(entry.key) &&
                _sameValue(entry.value, b[entry.key]),
          ),
    (final List<Object?> a, final List<Object?> b) =>
      a.length == b.length &&
          Iterable<int>.generate(a.length).every((i) => _sameValue(a[i], b[i])),
    _ => a == b,
  };

  /// Widget cuối cùng hiện native [placement] đã rời đi (xem
  /// [NativeManager.release]). Trả true khi ad đang giữ đã có impression: nên
  /// bỏ để lần sau tải ad mới.
  bool releaseNative(AdPlacement placement) =>
      _nativeManagers[placement]?.release() ?? false;

  /// Headline của native đang giữ cho [placement] (dùng cho `native_check`).
  Future<String?> nativeHeadline(AdPlacement placement) async {
    final Object transfer = service;
    if (transfer is! NativeAdTransfer) return null;
    if (!(_nativeManagers[placement]?.hasCachedNativeAd ?? false)) return null;
    return transfer.nativeHeadline(placement);
  }

  /// [to] lấy native đã tải trước khi gửi request: ad của `native_check` (nếu
  /// [to] là placement dùng lại nó), rồi ad bị trả về (màn đã đóng mà chưa có
  /// impression, [NativeManager.canLend]) của placement khác cùng chuỗi ID, ad
  /// tải sớm nhất trước. Ad được vẽ lại bằng template / style của [to]; sự
  /// kiện sau đó tính cho [to]. Trả giờ tải gốc, null = không lấy được.
  Future<DateTime?> _takeLoadedNative(AdPlacement to) async {
    if (config.nativeCheck?.reusesFor(to) ?? false) {
      final loadedAt = await _takeNativeCheck(to);
      if (loadedAt != null) return loadedAt;
    }
    final Object transfer = service;
    if (transfer is! NativeAdTransfer || !consentManager.canRequestAds) {
      return null;
    }
    final tried = <AdPlacement>{};
    while (true) {
      final lender = _oldestLender(
        _nativeManagers,
        to,
        (placement, manager) => !tried.contains(placement) && manager.canLend,
        (manager) => manager.loadedAt,
      );
      if (lender == null) return null;
      final from = lender.key;
      tried.add(from);
      final loadedAt = await lender.value.lend(
        () => transfer.transferNative(from: from, to: to),
      );
      if (loadedAt == null) continue;
      _logger.log('${to.key}: took unused native of ${from.key}');
      AdsLoadNotifier.instance.notify(from, AdLoadStatus.idle);
      return loadedAt;
    }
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

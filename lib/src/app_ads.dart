import 'package:flutter/widgets.dart';

import 'core/config/ads_config.dart';
import 'core/config/ad_placement.dart';
import 'core/config/ad_unit_ids.dart';
import 'core/consent/ads_consent_notifier.dart';
import 'core/enums/ad_load_status.dart';
import 'core/enums/ad_type.dart';
import 'core/fullscreen/fullscreen_ad_controller.dart';
import 'core/fullscreen/fullscreen_ad_cooldown_config.dart';
import 'core/load/ads_load_notifier.dart';
import 'core/load/load_backoff.dart';
import 'core/logging/ads_logger.dart';
import 'core/network/ads_network.dart';
import 'core/reload/ads_reload_notifier.dart';
import 'core/results/ad_failure.dart';
import 'core/results/ad_result.dart';
import 'ads/banner/banner_ad_config.dart';
import 'ads/exclusive_ad_mount.dart';
import 'data/repositories/ads_repository_impl.dart';
import 'domain/repositories/ads_repository.dart';
import 'services/ads_service.dart';
import 'services/google_ads_service.dart';
import 'consent/google_consent_manager.dart';

/// Public entry-point used by applications to interact with ads.
class CoreAds {
  CoreAds._();

  static AdsRepository? _repository;

  /// ID quảng cáo của cấu hình đang dùng, để tra khoảng nghỉ sau no-fill.
  static AdUnitIds? _adUnitIds;

  /// Service của repository đang dùng do CoreAds tự tạo (app không truyền
  /// `repository` / `service`): khởi tạo lại thì dùng tiếp để giữ ad đã tải.
  static bool _ownsService = false;

  /// Adds a listener for placement load operation progress.
  ///
  /// Use [getStatus] when the app needs the current placement cache status.
  static void addLoadListener(AdsLoadListener listener) {
    AdsLoadNotifier.instance.addListener(listener);
  }

  /// Removes a listener for placement load operation progress.
  static void removeLoadListener(AdsLoadListener listener) {
    AdsLoadNotifier.instance.removeListener(listener);
  }

  /// Adds a listener called when the consent request flow completes.
  static void addConsentListener(AdsConsentListener listener) {
    AdsConsentNotifier.instance.addListener(listener);
  }

  /// Removes a consent completion listener.
  static void removeConsentListener(AdsConsentListener listener) {
    AdsConsentNotifier.instance.removeListener(listener);
  }

  /// Whether the app must show an entry point to the privacy options form.
  ///
  /// True once a user has seen a GDPR message that allows changing the choice
  /// later. Use it to show or hide a settings row that calls
  /// [showPrivacyOptionsForm].
  static Future<bool> isPrivacyOptionsRequired() =>
      GoogleConsentManager.isPrivacyOptionsRequired();

  /// Reopens the privacy options form configured in the AdMob UI.
  static Future<AdResult<void>> showPrivacyOptionsForm() =>
      GoogleConsentManager.showPrivacyOptionsForm();

  /// Initializes the ads package.
  ///
  /// A custom [repository] can be provided by advanced integrations. Most apps
  /// should pass [config] and let the package create its internal repository.
  static Future<AdResult<void>> initialize(
    AdsConfig config, {
    AdsRepository? repository,
    AdsService? service,
  }) async {
    // Theo dõi mạng thật chỉ khi dùng SDK thật: repository / service tự cấp
    // (test) thì để nguyên trạng thái mạng của [AdsNetwork].
    if (repository == null && service == null) {
      AdsNetwork.instance.start(
        logger: AdsLogger(enabled: config.enableDebugLogs),
      );
    }
    final previousRepository = _repository;
    final ownsService = repository == null && service == null;
    // Khởi tạo lại giữa phiên (JSON mới, đổi FULL/BASIC) dùng tiếp service
    // cũ: ad đã tải và lượt tải đang chạy chuyển sang repository mới
    // ([AdsRepositoryImpl.handOverTo]) thay vì bị bỏ.
    final reusedService = ownsService && _ownsService
        ? switch (previousRepository) {
            AdsRepositoryImpl(:final service) => service,
            _ => null,
          }
        : null;
    final nextRepository =
        repository ??
        AdsRepositoryImpl(
          config: config,
          service: service ?? reusedService ?? GoogleAdsService(),
          consentManager: service == null ? GoogleConsentManager() : null,
          // Khởi tạo lại giữa phiên (JSON mới, đổi FULL/BASIC): khoảng cách
          // giữa các ad toàn màn hình vẫn tính tiếp từ lần hiện trước.
          fullscreenAdController: switch (previousRepository) {
            AdsRepositoryImpl(:final fullscreenAdController) =>
              FullscreenAdController(cooldown: config.fullscreenCooldown)
                ..restoreHistory(fullscreenAdController),
            _ => null,
          },
        );
    final result = await nextRepository.initialize();
    // Hai repository cùng một service (CoreAds dùng tiếp service cũ, hoặc app
    // truyền lại cùng service): bỏ repository nào cũng không được huỷ service.
    final sharesService =
        previousRepository is AdsRepositoryImpl &&
        nextRepository is AdsRepositoryImpl &&
        !identical(previousRepository, nextRepository) &&
        identical(previousRepository.service, nextRepository.service);

    if (result.isFailure) {
      // Repository mới chưa tải gì; service dùng chung còn phục vụ cái cũ.
      if (!identical(nextRepository, previousRepository) && !sharesService) {
        await nextRepository.dispose();
      }
      return result;
    }

    _repository = nextRepository;
    _ownsService = ownsService || (sharesService && _ownsService);
    _adUnitIds = config.adUnitIds;
    // Khoảng nghỉ sau no-fill giữ qua lần khởi tạo lại; chuỗi ID không còn
    // dùng thì bỏ.
    AdsLoadBackoff.instance.retainChainsOf(config.adUnitIds);
    if (sharesService) {
      // Đồng bộ, trước khi repository mới tải gì.
      previousRepository.handOverTo(nextRepository);
    } else if (!identical(previousRepository, nextRepository)) {
      await previousRepository?.dispose();
    }

    return result;
  }

  /// Giả lập mạng cho bản debug, như `debug.ads.ad_sim` của base Android:
  /// [AdsNetworkSimulation.offline] như chế độ máy bay,
  /// [AdsNetworkSimulation.noInternet] như Wi-Fi không ra internet (lượt tải
  /// treo 20 giây rồi lỗi). Bản release luôn là [AdsNetworkSimulation.off].
  static AdsNetworkSimulation get debugNetworkSimulation =>
      AdsNetwork.instance.simulation;

  static set debugNetworkSimulation(AdsNetworkSimulation value) =>
      AdsNetwork.instance.simulation = value;

  /// Mạng có ra được internet không, như `NetworkState.isOnline` của base
  /// Android. Để app ghi log / hiển thị (vd log thời gian chờ ở Splash,
  /// Onboarding); việc có chờ ad hay gửi request không thì package tự quyết
  /// theo mạng, app không cần kiểm trước khi gọi.
  static bool get isOnline => AdsNetwork.instance.isOnline;

  /// Shows an interstitial ad for [placement] if one is ready.
  /// [onShown] runs for this show when the SDK confirms the ad is visible.
  /// [ignoreCooldown] skips the fullscreen gaps for this show only (the
  /// splash fallback does); the show still counts toward later gaps.
  ///
  /// [placement] chưa có ad sẵn thì lấy ad chưa hiện của placement inter khác
  /// cùng chuỗi ID trước ([takeLoadedAd]).
  static Future<AdResult<void>> showInterstitial(
    AdPlacement placement, {
    void Function()? onShown,
    bool ignoreCooldown = false,
  }) {
    final repository = _repository;
    if (repository == null) {
      return Future.value(const AdResult.failure(AdFailure.notReady()));
    }

    return repository.showInterstitial(
      placement,
      onShown: onShown,
      ignoreCooldown: ignoreCooldown,
    );
  }

  /// [placement] (inter) có ad đã tải, còn hạn, chưa hiện, để placement khác
  /// lấy ([takeLoadedAd] với `preferAdOf`, inter Splash về muộn). Luôn false
  /// với repository tự cấp.
  static bool hasInterstitialAd(AdPlacement placement) => switch (_repository) {
    AdsRepositoryImpl repository => repository.hasInterstitialAd(placement),
    _ => false,
  };

  /// [placement] toàn màn (inter, App Open, reward, reward inter) chưa có ad
  /// sẵn thì lấy ad đã tải, còn hạn, chưa hiện của placement khác **cùng loại,
  /// cùng chuỗi ID**, không gửi request (như kho ad theo ID của base Android).
  /// Trả true khi đã lấy; placement cho đi thành chưa có ad.
  ///
  /// [preferAdOf] (cùng loại) có ad thì lấy ad đó trước, kể cả khi
  /// [placement] đã có ad: ad của [placement] khi đó sang [preferAdOf] (inter
  /// lặp lại lấy inter Splash về muộn).
  ///
  /// Lượt tải và lần hiện của package đã tự lấy trước khi gửi request / khi
  /// chưa có ad; app gọi hàm này khi muốn biết có ad để hiện ngay trước khi
  /// mở màn chờ. Sự kiện impression, click, doanh thu sau đó tính cho
  /// [placement]. Luôn false với repository tự cấp.
  static bool takeLoadedAd(AdPlacement placement, {AdPlacement? preferAdOf}) =>
      switch (_repository) {
        AdsRepositoryImpl repository => repository.takeLoadedAd(
          placement,
          preferAdOf: preferAdOf,
        ),
        _ => false,
      };

  /// Shows a rewarded ad for [placement] if one is ready.
  ///
  /// [onRewardEarned] is called only after the underlying ad network confirms
  /// the user earned the reward.
  static Future<AdResult<void>> showRewarded({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) {
    final repository = _repository;
    if (repository == null) {
      return Future.value(const AdResult.failure(AdFailure.notReady()));
    }

    return repository.showRewarded(
      placement: placement,
      onRewardEarned: onRewardEarned,
    );
  }

  /// Shows a rewarded interstitial ad for [placement] if one is ready.
  ///
  /// [onRewardEarned] is called only after the underlying ad network confirms
  /// the user earned the reward.
  static Future<AdResult<void>> showRewardedInterstitial({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) {
    final repository = _repository;
    if (repository == null) {
      return Future.value(const AdResult.failure(AdFailure.notReady()));
    }

    return repository.showRewardedInterstitial(
      placement: placement,
      onRewardEarned: onRewardEarned,
    );
  }

  /// Shows an app open ad for [placement] if one is ready and valid.
  /// [onShown] runs for this show when the SDK confirms the ad is visible.
  static Future<AdResult<void>> showAppOpen(
    AdPlacement placement, {
    void Function()? onShown,
  }) {
    final repository = _repository;
    if (repository == null) {
      return Future.value(const AdResult.failure(AdFailure.notReady()));
    }

    return repository.showAppOpen(placement, onShown: onShown);
  }

  /// Handles an app resume event for an app open ad [placement].
  static Future<AdResult<void>> handleAppResume(AdPlacement placement) {
    final repository = _repository;
    if (repository == null) {
      return Future.value(const AdResult.failure(AdFailure.notReady()));
    }

    return repository.handleAppResume(placement);
  }

  /// Chờ native của [placement] vẽ khung đầu trên màn: view nền tảng của
  /// `AdWidget` đã vào cửa sổ và vẽ. true = đã vẽ; false = view rời màn hoặc
  /// quá lâu chưa vẽ; null = không biết (ad không vẽ bằng factory native của
  /// package, hoặc service không báo được). `AdsNative` chờ báo này rồi mới
  /// gọi `onVisible`.
  static Future<bool?> nativeDrawn(AdPlacement placement) async {
    final repository = _repository;
    return repository is AdsRepositoryImpl
        ? repository.nativeDrawn(placement)
        : null;
  }

  /// Widget cuối cùng hiện native [placement] đã rời đi (màn đóng, ô đổi
  /// placement), như `NativeAds.release` của base Android: ad đã có impression
  /// thì bỏ để lần sau tải ad mới; chưa có impression (user rời màn trước khi
  /// ad kịp hiện) thì giữ cho lần sau, hạn dùng tính tiếp từ giờ tải gốc.
  /// [AdsNative] tự gọi; repository tự cấp thì không làm gì.
  static Future<void> releaseNative(AdPlacement placement) async {
    final repository = _repository;
    if (repository is AdsRepositoryImpl &&
        repository.releaseNative(placement)) {
      await clear(placement);
    }
  }

  /// Headline của native đã tải cho [placement] (đọc ở factory native của
  /// package). Dùng cho `native_check`; null khi không có ad hoặc service
  /// không đọc được.
  static Future<String?> nativeHeadline(AdPlacement placement) async {
    final repository = _repository;
    return repository is AdsRepositoryImpl
        ? repository.nativeHeadline(placement)
        : null;
  }

  /// Requests loading an ad for [placement].
  ///
  /// This is mainly useful for explicit preloading in advanced flows.
  static Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) {
    final repository = _repository;
    if (repository == null) {
      AdsLoadNotifier.instance.notify(
        placement,
        AdLoadStatus.failed,
        failure: const AdFailure.notReady(),
      );
      return Future.value(const AdResult.failure(AdFailure.notReady()));
    }

    return repository.load(placement, bannerConfig: bannerConfig);
  }

  /// Returns current load/cache status for [placement].
  static AdLoadStatus getStatus(AdPlacement placement) {
    return _repository?.getStatus(placement) ?? AdLoadStatus.idle;
  }

  /// Checks whether a fullscreen show attempt is allowed, independent of load status.
  static bool canAttemptShow(AdPlacement placement) {
    return _repository?.canAttemptShow(placement) ?? false;
  }

  /// Returns whether [placement] currently has a showable fullscreen ad.
  static bool canShow(AdPlacement placement) {
    return _repository?.canShow(placement) ?? false;
  }

  /// Inter đang chờ của [placement] được tải lúc màn hình nằm ngang hay không;
  /// null khi chưa có inter hoặc không biết. SDK hiện inter theo chiều lúc
  /// tải, nên native toàn màn sau inter khoá theo chiều này.
  static bool? interstitialLoadedInLandscape(AdPlacement placement) =>
      switch (_repository) {
        AdsRepositoryImpl(:final interstitialLoadedInLandscape) =>
          interstitialLoadedInLandscape(placement),
        _ => null,
      };

  /// Lỗi của lượt SDK tự refresh gần nhất của banner [placement] (refresh bật
  /// trên AdMob console); null khi lượt refresh gần nhất thành công, chưa
  /// refresh lần nào hoặc chưa có banner. Refresh lỗi không đổi [getStatus]:
  /// SDK vẫn giữ banner cũ trên màn (vẫn [AdLoadStatus.ready]) và tự thử lại ở
  /// chu kỳ sau; lượt refresh thành công kế tiếp đưa giá trị này về null.
  static AdFailure? bannerRefreshFailure(AdPlacement placement) =>
      switch (_repository) {
        AdsRepositoryImpl(:final bannerRefreshFailure) => bannerRefreshFailure(
          placement,
        ),
        _ => null,
      };

  /// Còn bao lâu nữa [placement] mới được tải lại sau một lượt không ra ad
  /// (no-fill); [Duration.zero] là tải được ngay. Trong lúc nghỉ, [load] trả
  /// ngay lỗi `backing_off` mà không gửi request. Khoảng nghỉ dùng chung cho
  /// các placement cùng chuỗi ID; reward và rewarded interstitial luôn là 0.
  static Duration loadBackoffRemaining(AdPlacement placement) {
    final ids = _adUnitIds?.idsFor(placement);
    if (ids == null) return Duration.zero;
    return AdsLoadBackoff.instance.remaining(placement.type, ids);
  }

  /// Updates fullscreen ad cooldown rules after initialization.
  static void updateFullscreenCooldown(FullscreenAdCooldownConfig cooldown) {
    _repository?.updateFullscreenCooldown(cooldown);
  }

  /// Counts a fullscreen show made outside the interstitial/app-open APIs,
  /// such as a full-screen native shown instead of an interstitial, toward the
  /// cooldowns of [placement]'s type and key.
  ///
  /// Call it when that ad is closed: like interstitial and app open ads,
  /// cooldowns run from the moment the ad is dismissed.
  static void markFullscreenShown(AdPlacement placement) {
    _repository?.markFullscreenShown(placement);
  }

  /// Builds a banner widget for [placement].
  ///
  /// The loaded ad of a placement shows in one place at a time: when two
  /// mounted widgets use the same placement (screens stacked in the navigator,
  /// tabs), the one on the current route gets the ad and the other keeps an
  /// empty box of the same size.
  static Widget banner(AdPlacement placement) {
    final repository = _repository;
    if (repository == null) {
      return const SizedBox.shrink();
    }

    return ExclusiveAdMount(
      placement: placement,
      child: repository.banner(placement),
    );
  }

  /// Builds a native ad widget for [placement].
  ///
  /// Like [banner], the loaded ad shows in one place at a time.
  static Widget nativeAd(AdPlacement placement) {
    final repository = _repository;
    if (repository == null) {
      return const SizedBox.shrink();
    }

    return ExclusiveAdMount(
      placement: placement,
      child: repository.nativeAd(placement),
    );
  }

  /// Clears cached ad resources for [placement].
  static Future<void> clear(AdPlacement placement) async {
    await _repository?.clear(placement);
    AdsReloadNotifier.instance.notifyPlacement(placement);
  }

  /// Clears cached ad resources for all placements of [type].
  static Future<void> clearType(AdType type) async {
    await _repository?.clearType(type);
    AdsReloadNotifier.instance.notifyType(type);
  }

  /// Disposes ads resources, khoảng nghỉ sau no-fill cũng bỏ.
  static Future<void> dispose() async {
    await _repository?.dispose();
    _repository = null;
    _ownsService = false;
    _adUnitIds = null;
    AdsLoadBackoff.instance.clear();
  }
}

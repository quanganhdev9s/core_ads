import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../core/config/ad_placement.dart';
import '../core/config/ads_config.dart';
import '../core/config/ads_request_config.dart';
import '../core/enums/ad_type.dart';
import '../core/enums/ad_network.dart';
import '../core/events/ad_click_signal.dart';
import '../core/events/ads_event.dart';
import '../core/events/ads_failure_event.dart';
import '../core/events/ads_paid_event.dart';
import '../core/events/ads_reward_event.dart';
import '../core/fullscreen/fullscreen_cover_watch.dart';
import '../core/logging/ads_logger.dart';
import '../core/results/ad_failure.dart';
import '../core/results/ad_result.dart';
import '../ads/banner/anchored_adaptive_size.dart';
import '../ads/banner/banner_ad_config.dart';
import 'ad_error_codes.dart';
import '../ads/native/native_ad_style.dart';
import 'ads_service.dart';
import 'native_ad_drawn.dart';
import 'full_screen_ad_transfer.dart';
import 'native_ad_transfer.dart';

/// Google Mobile Ads implementation of [AdsService].
class GoogleAdsService
    implements
        AdsService,
        NativeAdTransfer,
        FullScreenAdTransfer,
        NativeAdDrawn {
  /// Creates a Google Mobile Ads service.
  GoogleAdsService({this.adRequest});

  /// Optional request object used for every ad load.
  final AdRequest? adRequest;

  AdsConfig? _config;
  AdsLogger _logger = const AdsLogger(enabled: false);

  final Map<AdPlacement, BannerAd> _bannerAds = {};
  final Map<AdPlacement, InterstitialAd> _interstitialAds = {};
  final Map<AdPlacement, RewardedAd> _rewardedAds = {};
  final Map<AdPlacement, RewardedInterstitialAd> _rewardedInterstitialAds = {};
  final Map<AdPlacement, AppOpenAd> _appOpenAds = {};
  final Map<AdPlacement, NativeAd> _nativeAds = {};

  /// Lượt tải đang có hiệu lực của mỗi placement (mọi loại ad). [clear],
  /// [clearType], [dispose] và lượt tải mới của cùng placement làm lượt cũ hết
  /// hiệu lực: ad về muộn của lượt cũ bị huỷ ngay, không cất vào cache (không
  /// rò ad, không đè ad của lượt mới), chuỗi ID của lượt cũ dừng.
  final Map<AdPlacement, Object> _requests = {};

  /// Placement nhận sự kiện của native đã chuyển chỗ ([transferNative]).
  final Expando<AdPlacement> _nativeOwners = Expando('native owner');

  /// Kênh tới factory native của package: đọc headline, vẽ lại ad đã tải bằng
  /// template khác.
  static const _nativeChannel = MethodChannel('core_ads/native_ad');

  static const _nativeLoadCancelled = AdFailure(
    code: 'load_cancelled',
    message: 'Native ad load cancelled',
  );

  static const _loadCancelled = AdFailure(
    code: 'load_cancelled',
    message: 'Ad load cancelled',
  );

  AdRequest get _request => adRequest ?? const AdRequest();

  @override
  Future<AdResult<void>> initialize(AdsConfig config) async {
    // Khởi tạo lại dùng tiếp service này (CoreAds giữ ad đã tải): lỗi thì giữ
    // cấu hình cũ, ad đang có vẫn chạy theo ID và callback cũ.
    final previousConfig = _config;
    final previousLogger = _logger;
    _config = config;
    _logger = AdsLogger(enabled: config.enableDebugLogs);

    final productionConfigFailure = _validateProductionAdUnitIds(config);
    if (productionConfigFailure != null) {
      _restoreConfig(previousConfig, previousLogger);
      return AdResult.failure(productionConfigFailure);
    }

    try {
      await _updateRequestConfiguration(config.request);
      await MobileAds.instance.initialize();
      _logger.log('Google Mobile Ads initialized');
      return const AdResult.success(null);
    } catch (error) {
      _restoreConfig(previousConfig, previousLogger);
      return AdResult.failure(
        AdFailure.unknown('Failed to initialize ads', error),
      );
    }
  }

  void _restoreConfig(AdsConfig? config, AdsLogger logger) {
    if (config == null) return;
    _config = config;
    _logger = logger;
  }

  Future<void> _updateRequestConfiguration(AdsRequestConfig config) {
    return MobileAds.instance.updateRequestConfiguration(
      requestConfigurationFor(config),
    );
  }

  /// Cấu hình request gửi cho SDK.
  ///
  /// Tuổi chỉ gửi qua `ageRestrictedTreatment` (google_mobile_ads 9.1.0 bỏ 2 cờ
  /// cũ); 2 cờ cũ của [AdsRequestConfig] được quy đổi trong
  /// [AdsRequestConfig.resolvedAgeRestrictedTreatment].
  @visibleForTesting
  static RequestConfiguration requestConfigurationFor(AdsRequestConfig config) {
    return RequestConfiguration(
      testDeviceIds: config.testDeviceIds.isEmpty ? null : config.testDeviceIds,
      maxAdContentRating: _maxAdContentRating(config.maxAdContentRating),
      ageRestrictedTreatment: switch (config.resolvedAgeRestrictedTreatment) {
        null => null,
        AdsAgeRestrictedTreatment.unspecified =>
          AgeRestrictedTreatment.unspecified,
        AdsAgeRestrictedTreatment.teen => AgeRestrictedTreatment.teen,
        AdsAgeRestrictedTreatment.child => AgeRestrictedTreatment.child,
      },
    );
  }

  static String? _maxAdContentRating(AdsMaxAdContentRating? rating) {
    return switch (rating) {
      null => null,
      AdsMaxAdContentRating.g => MaxAdContentRating.g,
      AdsMaxAdContentRating.pg => MaxAdContentRating.pg,
      AdsMaxAdContentRating.t => MaxAdContentRating.t,
      AdsMaxAdContentRating.ma => MaxAdContentRating.ma,
    };
  }

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) {
    return switch (placement.type) {
      AdType.banner => _loadBanner(placement, config: bannerConfig),
      AdType.interstitial => _loadInterstitial(placement),
      AdType.rewarded => _loadRewarded(placement),
      AdType.rewardedInterstitial => _loadRewardedInterstitial(placement),
      AdType.native => _loadNative(placement),
      AdType.appOpen => _loadAppOpen(placement),
    };
  }

  @override
  Future<AdResult<void>> show(
    AdPlacement placement, {
    void Function()? onShown,
  }) {
    return switch (placement.type) {
      AdType.interstitial => _showInterstitial(placement, onShown: onShown),
      AdType.appOpen => _showAppOpen(placement, onShown: onShown),
      AdType.banner => Future.value(
        const AdResult.failure(AdFailure.notReady()),
      ),
      AdType.rewarded => Future.value(
        const AdResult.failure(AdFailure.notReady()),
      ),
      AdType.rewardedInterstitial => _unsupported(placement),
      AdType.native => _unsupported(placement),
    };
  }

  @override
  Future<AdResult<void>> showRewarded({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) async {
    final ad = _rewardedAds[placement];
    if (ad == null) {
      return const AdResult.failure(AdFailure.notReady());
    }

    final completer = Completer<AdResult<void>>();
    ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _rewardedAds.remove(placement);
        _emitDismissed(placement);
        if (!completer.isCompleted) {
          completer.complete(const AdResult.success(null));
        }
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _rewardedAds.remove(placement);
        _emitFailed(placement, _mapAdError(error));
        if (!completer.isCompleted) {
          completer.complete(AdResult.failure(_mapAdError(error)));
        }
      },
      onAdShowedFullScreenContent: (_) => _emitShown(placement),
      onAdImpression: (_) => _emitImpression(placement),
      onAdClicked: (_) => _emitClicked(placement),
    );

    try {
      ad.show(
        onUserEarnedReward: (_, reward) {
          _logger.log('Reward earned: ${reward.amount} ${reward.type}');
          _emitReward(placement, reward);
          onRewardEarned();
        },
      );
    } catch (error) {
      ad.dispose();
      _rewardedAds.remove(placement);
      final failure = AdFailure.unknown('Failed to show rewarded ad', error);
      _emitFailed(placement, failure);
      if (!completer.isCompleted) {
        completer.complete(AdResult.failure(failure));
      }
    }

    return completer.future;
  }

  @override
  Future<AdResult<void>> showRewardedInterstitial({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) async {
    final ad = _rewardedInterstitialAds[placement];
    if (ad == null) {
      return const AdResult.failure(AdFailure.notReady());
    }

    final completer = Completer<AdResult<void>>();
    ad.fullScreenContentCallback =
        FullScreenContentCallback<RewardedInterstitialAd>(
          onAdDismissedFullScreenContent: (ad) {
            ad.dispose();
            _rewardedInterstitialAds.remove(placement);
            _emitDismissed(placement);
            if (!completer.isCompleted) {
              completer.complete(const AdResult.success(null));
            }
          },
          onAdFailedToShowFullScreenContent: (ad, error) {
            ad.dispose();
            _rewardedInterstitialAds.remove(placement);
            _emitFailed(placement, _mapAdError(error));
            if (!completer.isCompleted) {
              completer.complete(AdResult.failure(_mapAdError(error)));
            }
          },
          onAdShowedFullScreenContent: (_) => _emitShown(placement),
          onAdImpression: (_) => _emitImpression(placement),
          onAdClicked: (_) => _emitClicked(placement),
        );

    try {
      await ad.show(
        onUserEarnedReward: (_, reward) {
          _logger.log(
            'Rewarded interstitial reward earned: ${reward.amount} '
            '${reward.type}',
          );
          _emitReward(placement, reward);
          onRewardEarned();
        },
      );
    } catch (error) {
      ad.dispose();
      _rewardedInterstitialAds.remove(placement);
      final failure = AdFailure.unknown(
        'Failed to show rewarded interstitial ad',
        error,
      );
      _emitFailed(placement, failure);
      if (!completer.isCompleted) {
        completer.complete(AdResult.failure(failure));
      }
    }

    return completer.future;
  }

  @override
  Widget banner(AdPlacement placement) {
    final ad = _bannerAds[placement];
    if (ad == null) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      width: ad.size.width.toDouble(),
      height: ad.size.height.toDouble(),
      child: AdWidget(ad: ad),
    );
  }

  @override
  Widget nativeAd(AdPlacement placement) {
    final ad = _nativeAds[placement];
    if (ad == null) {
      return const SizedBox.shrink();
    }

    return AdWidget(ad: ad);
  }

  @override
  Future<String?> nativeHeadline(AdPlacement placement) async {
    if (_nativeAds[placement] == null) return null;
    try {
      return await _nativeChannel.invokeMethod<String>('headline', {
        'placementKey': placement.key,
      });
    } catch (error) {
      _logger.log('${placement.key}: cannot read native headline: $error');
      return null;
    }
  }

  @override
  Future<bool?> nativeDrawn(AdPlacement placement) async {
    if (_nativeAds[placement] == null) return null;
    try {
      return await _nativeChannel.invokeMethod<bool>('drawn', {
        'placementKey': placement.key,
      });
    } catch (error) {
      _logger.log('${placement.key}: cannot wait for native draw: $error');
      return null;
    }
  }

  @override
  Future<bool> transferNative({
    required AdPlacement from,
    required AdPlacement to,
  }) async {
    final ad = _nativeAds[from];
    final factoryId = to.nativeFactoryId;
    if (ad == null || factoryId == null || factoryId.isEmpty) return false;
    bool moved;
    try {
      moved =
          await _nativeChannel.invokeMethod<bool>('transfer', {
            'fromKey': from.key,
            'toKey': to.key,
            'factoryId': factoryId,
            if (to.nativeStyle case final style?)
              NativeAdStyleKeys.factoryOption: style.values,
          }) ??
          false;
    } catch (error) {
      _logger.log('${from.key} → ${to.key}: cannot move native ad: $error');
      moved = false;
    }
    if (!moved || !identical(_nativeAds[from], ad)) return false;
    _nativeAds.remove(from);
    _requests.remove(from);
    _nativeAds.remove(to)?.dispose();
    _requests.remove(to);
    _nativeAds[to] = ad;
    _nativeOwners[ad] = to;
    _logger.log('${from.key} native moved to ${to.key}');
    _emitLoaded(to);
    return true;
  }

  @override
  bool swapFullScreenAd({required AdPlacement from, required AdPlacement to}) {
    if (from == to || from.type != to.type) return false;
    return switch (from.type) {
      AdType.interstitial => _swapAd(_interstitialAds, from, to),
      AdType.rewarded => _swapAd(_rewardedAds, from, to),
      AdType.rewardedInterstitial => _swapAd(
        _rewardedInterstitialAds,
        from,
        to,
      ),
      AdType.appOpen => _swapAd(_appOpenAds, from, to),
      AdType.banner || AdType.native => false,
    };
  }

  bool _swapAd<T extends AdWithoutView>(
    Map<AdPlacement, T> ads,
    AdPlacement from,
    AdPlacement to,
  ) {
    final ad = ads.remove(from);
    if (ad == null) return false;
    final previous = ads.remove(to);
    ads[to] = ad..onPaidEvent = _paidFor(to);
    if (previous != null) ads[from] = previous..onPaidEvent = _paidFor(from);
    _logger.log(
      previous == null
          ? '${from.key} ad moved to ${to.key}'
          : '${from.key} ad swapped with ${to.key}',
    );
    _emitLoaded(to);
    if (previous != null) _emitLoaded(from);
    return true;
  }

  /// Báo doanh thu của ad toàn màn cho [placement] (placement đang giữ ad).
  OnPaidEventCallback _paidFor(AdPlacement placement) =>
      (ad, valueMicros, precision, currencyCode) =>
          _emitPaid(placement, ad, valueMicros, precision, currencyCode);

  @override
  Future<void> clear(AdPlacement placement) async {
    _requests.remove(placement);
    switch (placement.type) {
      case AdType.banner:
        _bannerAds.remove(placement)?.dispose();
      case AdType.interstitial:
        _interstitialAds.remove(placement)?.dispose();
      case AdType.rewarded:
        _rewardedAds.remove(placement)?.dispose();
      case AdType.rewardedInterstitial:
        _rewardedInterstitialAds.remove(placement)?.dispose();
      case AdType.native:
        _nativeAds.remove(placement)?.dispose();
      case AdType.appOpen:
        _appOpenAds.remove(placement)?.dispose();
    }
  }

  @override
  Future<void> clearType(AdType type) async {
    _requests.removeWhere((placement, _) => placement.type == type);
    switch (type) {
      case AdType.banner:
        _disposeAll(_bannerAds);
      case AdType.interstitial:
        _disposeAll(_interstitialAds);
      case AdType.rewarded:
        _disposeAll(_rewardedAds);
      case AdType.rewardedInterstitial:
        _disposeAll(_rewardedInterstitialAds);
      case AdType.native:
        _disposeAll(_nativeAds);
      case AdType.appOpen:
        _disposeAll(_appOpenAds);
    }
  }

  Future<AdResult<void>> _loadBanner(
    AdPlacement placement, {
    BannerAdConfig? config,
  }) async {
    final adUnitIds = _adUnitIdsFor(placement);
    if (adUnitIds.isEmpty) {
      return _missingAdUnitId(placement);
    }

    final bannerConfig = config ?? const BannerAdConfig.banner();
    final adSize = await _bannerAdSize(bannerConfig);
    if (adSize == null) {
      return AdResult.failure(
        AdFailure(
          code: 'invalid_banner_size',
          message: 'Could not resolve banner size for ${placement.key}.',
        ),
      );
    }

    final request = _startRequest(placement);
    _bannerAds.remove(placement)?.dispose();
    return _loadWaterfall(
      placement: placement,
      adUnitIds: adUnitIds,
      load: (adUnitId) => _isCurrent(placement, request)
          ? _loadBannerWithAdUnitId(
              placement,
              adUnitId: adUnitId,
              adSize: adSize,
              bannerConfig: bannerConfig,
              request: request,
            )
          : Future.value(const AdResult.failure(_loadCancelled)),
    );
  }

  Future<AdResult<void>> _loadBannerWithAdUnitId(
    AdPlacement placement, {
    required String adUnitId,
    required AdSize adSize,
    required BannerAdConfig bannerConfig,
    required Object request,
  }) async {
    final completer = Completer<AdResult<void>>();

    final bannerAd = BannerAd(
      adUnitId: adUnitId,
      request: bannerConfig.collapsible
          ? AdRequest(
              keywords: _request.keywords,
              contentUrl: _request.contentUrl,
              neighboringContentUrls: _request.neighboringContentUrls,
              nonPersonalizedAds: _request.nonPersonalizedAds,
              httpTimeoutMillis: _request.httpTimeoutMillis,
              extras: {
                ...?_request.extras,
                'collapsible': bannerConfig.collapsiblePosition.key,
              },
              mediationExtras: _request.mediationExtras,
            )
          : _request,
      size: adSize,
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          // Banner đang hiện được SDK tự refresh (bật trên AdMob console):
          // cùng ad, chỉ báo lại là refresh thành công.
          if (identical(_bannerAds[placement], ad)) {
            _logger.log('${placement.key} banner refreshed');
            _emitLoaded(placement, isRefresh: true);
            return;
          }
          if (!_isCurrent(placement, request)) {
            _dropLateAd(placement, ad, completer);
            return;
          }
          _bannerAds[placement] = ad as BannerAd;
          _logger.log('${placement.key} banner loaded');
          _emitLoaded(placement);
          _completeLoad(completer, const AdResult.success(null));
        },
        onAdFailedToLoad: (ad, error) {
          // SDK tự refresh banner đang hiện mà lỗi: SDK vẫn giữ ad cũ trên
          // màn và thử lại ở chu kỳ sau, nên không huỷ, không bỏ khỏi cache
          // (huỷ thì ô trống và mất luôn lượt tự refresh). Chỉ báo lỗi.
          if (identical(_bannerAds[placement], ad)) {
            final failure = _mapAdError(error);
            _logger.log(
              '${placement.key} banner refresh failed '
              'code=${failure.code}, keep current ad',
            );
            _emitFailed(placement, failure, isRefresh: true);
            return;
          }
          ad.dispose();
          if (!_isCurrent(placement, request)) {
            _completeLoad(completer, const AdResult.failure(_loadCancelled));
            return;
          }
          _bannerAds.remove(placement);
          final failure = _mapAdError(error);
          _completeLoad(completer, AdResult.failure(failure));
        },
        onAdImpression: (_) => _emitImpression(placement),
        onAdClicked: (_) => _emitClicked(placement),
        onPaidEvent: (ad, valueMicros, precision, currencyCode) =>
            _emitPaid(placement, ad, valueMicros, precision, currencyCode),
      ),
    );

    try {
      await bannerAd.load();
    } catch (error) {
      bannerAd.dispose();
      if (!_isCurrent(placement, request)) {
        return const AdResult.failure(_loadCancelled);
      }
      _bannerAds.remove(placement);
      return AdResult.failure(_mapLoadException('banner', error));
    }

    return completer.future;
  }

  Future<AdSize?> _bannerAdSize(BannerAdConfig config) async {
    return switch (config.size) {
      BannerAdSize.banner => AdSize.banner,
      BannerAdSize.largeBanner => AdSize.largeBanner,
      BannerAdSize.mediumRectangle => AdSize.mediumRectangle,
      BannerAdSize.fullBanner => AdSize.fullBanner,
      BannerAdSize.leaderboard => AdSize.leaderboard,
      BannerAdSize.anchoredAdaptive => anchoredAdaptiveBannerAdSize(
        config.resolvedWidth,
      ),
    };
  }

  Future<AdResult<void>> _loadNative(AdPlacement placement) async {
    final adUnitIds = _adUnitIdsFor(placement);
    if (adUnitIds.isEmpty) {
      return _missingAdUnitId(placement);
    }

    final factoryId = placement.nativeFactoryId;
    if (factoryId == null || factoryId.isEmpty) {
      return AdResult.failure(
        AdFailure(
          code: 'missing_native_factory_id',
          message: 'Missing native factory ID for placement ${placement.key}.',
        ),
      );
    }

    final request = _startRequest(placement);
    _nativeAds.remove(placement)?.dispose();
    return _loadWaterfall(
      placement: placement,
      adUnitIds: adUnitIds,
      load: (adUnitId) => _isCurrent(placement, request)
          ? _loadNativeWithAdUnitId(
              placement,
              adUnitId: adUnitId,
              factoryId: factoryId,
              request: request,
            )
          : Future.value(const AdResult.failure(_nativeLoadCancelled)),
    );
  }

  Future<AdResult<void>> _loadNativeWithAdUnitId(
    AdPlacement placement, {
    required String adUnitId,
    required String factoryId,
    required Object request,
  }) async {
    final completer = Completer<AdResult<void>>();

    final nativeAd = NativeAd(
      adUnitId: adUnitId,
      factoryId: factoryId,
      customOptions: <String, Object>{
        'placementKey': placement.key,
        if (placement.nativeStyle case final style?)
          NativeAdStyleKeys.factoryOption: style.values,
      },
      request: _request,
      listener: NativeAdListener(
        onAdLoaded: (ad) {
          if (!_isCurrent(placement, request)) {
            ad.dispose();
            _completeLoad(
              completer,
              const AdResult.failure(_nativeLoadCancelled),
            );
            return;
          }
          _nativeAds[placement] = ad as NativeAd;
          _logger.log('${placement.key} native loaded');
          _emitLoaded(placement);
          _completeLoad(completer, const AdResult.success(null));
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          if (!_isCurrent(placement, request)) {
            _completeLoad(
              completer,
              const AdResult.failure(_nativeLoadCancelled),
            );
            return;
          }
          _nativeAds.remove(placement);
          final failure = _mapAdError(error);
          _completeLoad(completer, AdResult.failure(failure));
        },
        onAdImpression: (ad) => _emitImpression(_nativeOwners[ad] ?? placement),
        onAdClicked: (ad) => _emitClicked(_nativeOwners[ad] ?? placement),
        onPaidEvent: (ad, valueMicros, precision, currencyCode) => _emitPaid(
          _nativeOwners[ad] ?? placement,
          ad,
          valueMicros,
          precision,
          currencyCode,
        ),
      ),
    );

    try {
      await nativeAd.load();
      return await completer.future;
    } catch (error) {
      nativeAd.dispose();
      if (!_isCurrent(placement, request)) {
        return const AdResult.failure(_nativeLoadCancelled);
      }
      _nativeAds.remove(placement);
      return AdResult.failure(_mapNativeLoadException(error));
    }
  }

  Future<AdResult<void>> _loadInterstitial(AdPlacement placement) {
    final adUnitIds = _adUnitIdsFor(placement);
    if (adUnitIds.isEmpty) {
      return Future.value(_missingAdUnitId(placement));
    }

    final request = _startRequest(placement);
    _interstitialAds.remove(placement)?.dispose();
    return _loadWaterfall(
      placement: placement,
      adUnitIds: adUnitIds,
      load: (adUnitId) => _isCurrent(placement, request)
          ? _loadInterstitialWithAdUnitId(
              placement,
              adUnitId: adUnitId,
              request: request,
            )
          : Future.value(const AdResult.failure(_loadCancelled)),
    );
  }

  Future<AdResult<void>> _loadInterstitialWithAdUnitId(
    AdPlacement placement, {
    required String adUnitId,
    required Object request,
  }) {
    final completer = Completer<AdResult<void>>();

    try {
      InterstitialAd.load(
        adUnitId: adUnitId,
        request: _request,
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            if (!_isCurrent(placement, request)) {
              _dropLateAd(placement, ad, completer);
              return;
            }
            ad.onPaidEvent = _paidFor(placement);
            _interstitialAds[placement] = ad;
            _logger.log('${placement.key} interstitial loaded');
            _emitLoaded(placement);
            _completeLoad(completer, const AdResult.success(null));
          },
          onAdFailedToLoad: (error) {
            if (!_isCurrent(placement, request)) {
              _completeLoad(completer, const AdResult.failure(_loadCancelled));
              return;
            }
            final failure = _mapAdError(error);
            _completeLoad(completer, AdResult.failure(failure));
          },
        ),
      );
    } catch (error) {
      return Future.value(
        AdResult.failure(_mapLoadException('interstitial', error)),
      );
    }

    return completer.future;
  }

  Future<AdResult<void>> _loadRewarded(AdPlacement placement) {
    final adUnitIds = _adUnitIdsFor(placement);
    if (adUnitIds.isEmpty) {
      return Future.value(_missingAdUnitId(placement));
    }

    final request = _startRequest(placement);
    _rewardedAds.remove(placement)?.dispose();
    return _loadWaterfall(
      placement: placement,
      adUnitIds: adUnitIds,
      load: (adUnitId) => _isCurrent(placement, request)
          ? _loadRewardedWithAdUnitId(
              placement,
              adUnitId: adUnitId,
              request: request,
            )
          : Future.value(const AdResult.failure(_loadCancelled)),
    );
  }

  Future<AdResult<void>> _loadRewardedWithAdUnitId(
    AdPlacement placement, {
    required String adUnitId,
    required Object request,
  }) {
    final completer = Completer<AdResult<void>>();

    try {
      RewardedAd.load(
        adUnitId: adUnitId,
        request: _request,
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            if (!_isCurrent(placement, request)) {
              _dropLateAd(placement, ad, completer);
              return;
            }
            ad.onPaidEvent = _paidFor(placement);
            _rewardedAds[placement] = ad;
            _logger.log('${placement.key} rewarded loaded');
            _emitLoaded(placement);
            _completeLoad(completer, const AdResult.success(null));
          },
          onAdFailedToLoad: (error) {
            if (!_isCurrent(placement, request)) {
              _completeLoad(completer, const AdResult.failure(_loadCancelled));
              return;
            }
            final failure = _mapAdError(error);
            _completeLoad(completer, AdResult.failure(failure));
          },
        ),
      );
    } catch (error) {
      return Future.value(
        AdResult.failure(_mapLoadException('rewarded', error)),
      );
    }

    return completer.future;
  }

  Future<AdResult<void>> _loadRewardedInterstitial(AdPlacement placement) {
    final adUnitIds = _adUnitIdsFor(placement);
    if (adUnitIds.isEmpty) {
      return Future.value(_missingAdUnitId(placement));
    }

    final request = _startRequest(placement);
    _rewardedInterstitialAds.remove(placement)?.dispose();
    return _loadWaterfall(
      placement: placement,
      adUnitIds: adUnitIds,
      load: (adUnitId) => _isCurrent(placement, request)
          ? _loadRewardedInterstitialWithAdUnitId(
              placement,
              adUnitId: adUnitId,
              request: request,
            )
          : Future.value(const AdResult.failure(_loadCancelled)),
    );
  }

  Future<AdResult<void>> _loadRewardedInterstitialWithAdUnitId(
    AdPlacement placement, {
    required String adUnitId,
    required Object request,
  }) {
    final completer = Completer<AdResult<void>>();

    try {
      RewardedInterstitialAd.load(
        adUnitId: adUnitId,
        request: _request,
        rewardedInterstitialAdLoadCallback: RewardedInterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            if (!_isCurrent(placement, request)) {
              _dropLateAd(placement, ad, completer);
              return;
            }
            ad.onPaidEvent = _paidFor(placement);
            _rewardedInterstitialAds[placement] = ad;
            _logger.log('${placement.key} rewarded interstitial loaded');
            _emitLoaded(placement);
            _completeLoad(completer, const AdResult.success(null));
          },
          onAdFailedToLoad: (error) {
            if (!_isCurrent(placement, request)) {
              _completeLoad(completer, const AdResult.failure(_loadCancelled));
              return;
            }
            final failure = _mapAdError(error);
            _completeLoad(completer, AdResult.failure(failure));
          },
        ),
      );
    } catch (error) {
      return Future.value(
        AdResult.failure(_mapLoadException('rewarded interstitial', error)),
      );
    }

    return completer.future;
  }

  Future<AdResult<void>> _loadAppOpen(AdPlacement placement) {
    final adUnitIds = _adUnitIdsFor(placement);
    if (adUnitIds.isEmpty) {
      return Future.value(_missingAdUnitId(placement));
    }

    final request = _startRequest(placement);
    _appOpenAds.remove(placement)?.dispose();
    return _loadWaterfall(
      placement: placement,
      adUnitIds: adUnitIds,
      load: (adUnitId) => _isCurrent(placement, request)
          ? _loadAppOpenWithAdUnitId(
              placement,
              adUnitId: adUnitId,
              request: request,
            )
          : Future.value(const AdResult.failure(_loadCancelled)),
    );
  }

  Future<AdResult<void>> _loadAppOpenWithAdUnitId(
    AdPlacement placement, {
    required String adUnitId,
    required Object request,
  }) {
    final completer = Completer<AdResult<void>>();

    try {
      AppOpenAd.load(
        adUnitId: adUnitId,
        request: _request,
        adLoadCallback: AppOpenAdLoadCallback(
          onAdLoaded: (ad) {
            if (!_isCurrent(placement, request)) {
              _dropLateAd(placement, ad, completer);
              return;
            }
            ad.onPaidEvent = _paidFor(placement);
            _appOpenAds[placement] = ad;
            _logger.log('${placement.key} app open loaded');
            _emitLoaded(placement);
            _completeLoad(completer, const AdResult.success(null));
          },
          onAdFailedToLoad: (error) {
            if (!_isCurrent(placement, request)) {
              _completeLoad(completer, const AdResult.failure(_loadCancelled));
              return;
            }
            final failure = _mapAdError(error);
            _completeLoad(completer, AdResult.failure(failure));
          },
        ),
      );
    } catch (error) {
      return Future.value(
        AdResult.failure(_mapLoadException('app open', error)),
      );
    }

    return completer.future;
  }

  Future<AdResult<void>> _showInterstitial(
    AdPlacement placement, {
    void Function()? onShown,
  }) async {
    final ad = _interstitialAds[placement];
    if (ad == null) {
      return const AdResult.failure(AdFailure.notReady());
    }

    final completer = Completer<AdResult<void>>();
    final watch = FullscreenCoverWatch(
      onNotCovered: () =>
          _giveUpShow(placement, ad, _interstitialAds, completer),
    );
    ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      onAdDismissedFullScreenContent: (ad) {
        watch.stop();
        if (completer.isCompleted) return;
        ad.dispose();
        _interstitialAds.remove(placement);
        _emitDismissed(placement);
        completer.complete(const AdResult.success(null));
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        watch.stop();
        if (completer.isCompleted) return;
        ad.dispose();
        _interstitialAds.remove(placement);
        _emitFailed(placement, _mapAdError(error));
        completer.complete(AdResult.failure(_mapAdError(error)));
      },
      onAdShowedFullScreenContent: (_) {
        if (completer.isCompleted) return;
        onShown?.call();
        _emitShown(placement);
      },
      onAdImpression: (_) {
        watch.markCovered();
        _emitImpression(placement);
      },
      onAdClicked: (_) => _emitClicked(placement),
    );

    try {
      ad.show();
      watch.start();
    } catch (error) {
      ad.dispose();
      _interstitialAds.remove(placement);
      final failure = AdFailure.unknown(
        'Failed to show interstitial ad',
        error,
      );
      _emitFailed(placement, failure);
      if (!completer.isCompleted) {
        completer.complete(AdResult.failure(failure));
      }
    }
    return completer.future;
  }

  Future<AdResult<void>> _showAppOpen(
    AdPlacement placement, {
    void Function()? onShown,
  }) async {
    final ad = _appOpenAds[placement];
    if (ad == null) {
      return const AdResult.failure(AdFailure.notReady());
    }

    final completer = Completer<AdResult<void>>();
    final watch = FullscreenCoverWatch(
      onNotCovered: () => _giveUpShow(placement, ad, _appOpenAds, completer),
    );
    ad.fullScreenContentCallback = FullScreenContentCallback<AppOpenAd>(
      onAdDismissedFullScreenContent: (ad) {
        watch.stop();
        if (completer.isCompleted) return;
        ad.dispose();
        _appOpenAds.remove(placement);
        _emitDismissed(placement);
        completer.complete(const AdResult.success(null));
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        watch.stop();
        if (completer.isCompleted) return;
        ad.dispose();
        _appOpenAds.remove(placement);
        _emitFailed(placement, _mapAdError(error));
        completer.complete(AdResult.failure(_mapAdError(error)));
      },
      onAdShowedFullScreenContent: (_) {
        if (completer.isCompleted) return;
        onShown?.call();
        _emitShown(placement);
      },
      onAdImpression: (_) {
        watch.markCovered();
        _emitImpression(placement);
      },
      onAdClicked: (_) => _emitClicked(placement),
    );

    try {
      ad.show();
      watch.start();
    } catch (error) {
      ad.dispose();
      _appOpenAds.remove(placement);
      final failure = AdFailure.unknown('Failed to show app open ad', error);
      _emitFailed(placement, failure);
      if (!completer.isCompleted) {
        completer.complete(AdResult.failure(failure));
      }
    }
    return completer.future;
  }

  /// [FullscreenCoverWatch] hết giờ mà quảng cáo chưa phủ màn: bỏ ad, trả lỗi
  /// `fullscreen_not_covered` để luồng đi tiếp. Callback đến muộn của ad này
  /// bị bỏ qua (completer đã xong); ad mới tải cho placement không bị đụng tới.
  void _giveUpShow<T extends Ad>(
    AdPlacement placement,
    T ad,
    Map<AdPlacement, T> ads,
    Completer<AdResult<void>> completer,
  ) {
    if (completer.isCompleted) return;
    if (identical(ads[placement], ad)) ads.remove(placement);
    ad.dispose();
    const failure = AdFailure.notCovered();
    _logger.log('${placement.key}: ${failure.message}');
    _emitFailed(placement, failure);
    completer.complete(const AdResult.failure(failure));
  }

  AdResult<void> _missingAdUnitId(AdPlacement placement) {
    return AdResult.failure(
      AdFailure(
        code: 'missing_ad_unit_id',
        message: 'Missing ad unit ID for placement ${placement.key}.',
      ),
    );
  }

  Future<AdResult<void>> _unsupported(AdPlacement placement) {
    return Future.value(
      AdResult.failure(
        AdFailure(
          code: 'unsupported_ad_type',
          message:
              '${placement.type.name} is not implemented by GoogleAdsService yet.',
        ),
      ),
    );
  }

  Future<AdResult<void>> _loadWaterfall({
    required AdPlacement placement,
    required List<String> adUnitIds,
    required Future<AdResult<void>> Function(String adUnitId) load,
  }) async {
    AdFailure? lastFailure;

    for (var index = 0; index < adUnitIds.length; index++) {
      final adUnitId = adUnitIds[index];
      _logger.log(
        '${placement.key} waterfall index=$index '
        'START LOAD adUnitId=$adUnitId',
      );
      final result = await load(adUnitId);
      if (result.isSuccess) {
        _logger.log(
          '${placement.key} waterfall index=$index '
          'LOADED adUnitId=$adUnitId',
        );
        return result;
      }

      final failure = (result as AdFailed<void>).failure;
      lastFailure = failure;
      _logger.log(
        '${placement.key} waterfall index=$index '
        'FAILED adUnitId=$adUnitId code=${failure.code}',
      );
      // Lượt tải đã hết hiệu lực (clear, dispose, lượt mới): dừng chuỗi ID.
      if (failure.code == _loadCancelled.code) return result;
    }

    return AdResult.failure(
      lastFailure ??
          AdFailure(
            code: 'missing_ad_unit_id',
            message: 'Missing ad unit ID for placement ${placement.key}.',
          ),
    );
  }

  List<String> _adUnitIdsFor(AdPlacement placement) {
    return _config?.adUnitIds.idsFor(placement) ?? const <String>[];
  }

  AdFailure? _validateProductionAdUnitIds(AdsConfig config) {
    if (config.isTest) {
      return null;
    }

    final testPlacements = config.adUnitIds.typedValues.entries
        .where((entry) => entry.value.ids.any(_isGoogleSampleAdUnitId))
        .map((entry) => entry.key.key)
        .toList(growable: false);

    if (testPlacements.isEmpty) {
      return null;
    }

    return AdFailure.testAdUnitInProduction(
      'Production config contains Google sample ad unit IDs for: '
      '${testPlacements.join(', ')}. Use AdsEnvironment.test for sample IDs '
      'or replace them with real ad unit IDs before release.',
    );
  }

  bool _isGoogleSampleAdUnitId(String adUnitId) {
    return adUnitId.startsWith('ca-app-pub-3940256099942544/');
  }

  void _disposeAll<T extends Ad>(Map<AdPlacement, T> ads) {
    for (final ad in ads.values) {
      ad.dispose();
    }
    ads.clear();
  }

  void _completeLoad(
    Completer<AdResult<void>> completer,
    AdResult<void> result,
  ) {
    if (!completer.isCompleted) {
      completer.complete(result);
    }
  }

  /// Mở lượt tải mới cho [placement]; lượt cũ (nếu còn chạy) hết hiệu lực.
  Object _startRequest(AdPlacement placement) {
    final request = Object();
    _requests[placement] = request;
    return request;
  }

  /// [request] còn là lượt tải có hiệu lực của [placement].
  bool _isCurrent(AdPlacement placement, Object request) =>
      identical(_requests[placement], request);

  /// Ad về sau khi lượt tải của nó hết hiệu lực ([clear], [dispose], lượt tải
  /// mới): huỷ luôn, không cất vào cache.
  void _dropLateAd(
    AdPlacement placement,
    Ad ad,
    Completer<AdResult<void>> completer,
  ) {
    ad.dispose();
    _logger.log('${placement.key}: late ad dropped (load cancelled)');
    _completeLoad(completer, const AdResult.failure(_loadCancelled));
  }

  void _emitLoaded(AdPlacement placement, {bool isRefresh = false}) {
    _config?.callbacks.onLoaded?.call(
      AdsEvent(
        placement: placement,
        network: AdNetwork.google,
        isRefresh: isRefresh,
      ),
    );
  }

  void _emitFailed(
    AdPlacement placement,
    AdFailure failure, {
    bool isRefresh = false,
  }) {
    _config?.callbacks.onFailed?.call(
      AdsFailureEvent(
        placement: placement,
        network: AdNetwork.google,
        failure: failure,
        isRefresh: isRefresh,
      ),
    );
  }

  void _emitShown(AdPlacement placement) {
    _config?.callbacks.onShown?.call(_event(placement));
  }

  void _emitDismissed(AdPlacement placement) {
    _config?.callbacks.onDismissed?.call(_event(placement));
  }

  void _emitClicked(AdPlacement placement) {
    AdClickSignal.notify(placement.key);
    _config?.callbacks.onClicked?.call(_event(placement));
  }

  void _emitImpression(AdPlacement placement) {
    _logger.log('${placement.key} ${placement.type.name} impression');
    _config?.callbacks.onImpression?.call(_event(placement));
  }

  void _emitPaid(
    AdPlacement placement,
    Ad ad,
    double valueMicros,
    PrecisionType precision,
    String currencyCode,
  ) {
    final responseInfo = ad.responseInfo;
    final loadedAdapter = responseInfo?.loadedAdapterResponseInfo;
    _config?.callbacks.onPaid?.call(
      AdsPaidEvent(
        placement: placement,
        network: AdNetwork.google,
        adUnitId: ad.adUnitId,
        valueMicros: valueMicros,
        currencyCode: currencyCode,
        precision: precision.name,
        responseId: responseInfo?.responseId,
        mediationAdapterClassName: responseInfo?.mediationAdapterClassName,
        adSourceName: loadedAdapter?.adSourceName,
        adSourceId: loadedAdapter?.adSourceId,
        adSourceInstanceName: loadedAdapter?.adSourceInstanceName,
        adSourceInstanceId: loadedAdapter?.adSourceInstanceId,
      ),
    );
  }

  void _emitReward(AdPlacement placement, RewardItem reward) {
    _config?.callbacks.onRewardEarned?.call(
      AdsRewardEvent(
        placement: placement,
        network: AdNetwork.google,
        amount: reward.amount,
        rewardType: reward.type,
      ),
    );
  }

  AdsEvent _event(AdPlacement placement) {
    return AdsEvent(placement: placement, network: AdNetwork.google);
  }

  AdFailure _mapAdError(AdError error) {
    final message = error.message;

    if (_isMissingNativeAdFactoryMessage(message)) {
      return AdFailure.missingNativeAdFactory(message, error);
    }

    return AdFailure(
      code: adLoadErrorCode(error.code, defaultTargetPlatform),
      message: message,
      cause: error,
    );
  }

  AdFailure _mapNativeLoadException(Object error) {
    final message = error.toString();
    if (_isMissingNativeAdFactoryMessage(message)) {
      return AdFailure.missingNativeAdFactory(message, error);
    }

    return AdFailure.unknown('Failed to load native ad', error);
  }

  AdFailure _mapLoadException(String adName, Object error) {
    final message = error.toString();
    if (_isMissingNativeAdFactoryMessage(message)) {
      return AdFailure.missingNativeAdFactory(message, error);
    }

    return AdFailure.unknown('Failed to load $adName ad', error);
  }

  bool _isMissingNativeAdFactoryMessage(String message) {
    final normalized = message.toLowerCase();
    return normalized.contains('nativeadfactory') ||
        normalized.contains('native ad factory');
  }

  @override
  Future<void> dispose() async {
    _requests.clear();
    for (final ad in _bannerAds.values) {
      ad.dispose();
    }
    for (final ad in _interstitialAds.values) {
      ad.dispose();
    }
    for (final ad in _rewardedAds.values) {
      ad.dispose();
    }
    for (final ad in _rewardedInterstitialAds.values) {
      ad.dispose();
    }
    for (final ad in _appOpenAds.values) {
      ad.dispose();
    }
    for (final ad in _nativeAds.values) {
      ad.dispose();
    }

    _bannerAds.clear();
    _interstitialAds.clear();
    _rewardedAds.clear();
    _rewardedInterstitialAds.clear();
    _appOpenAds.clear();
    _nativeAds.clear();
  }
}

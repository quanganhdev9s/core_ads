import 'package:flutter/widgets.dart';

import '../core/config/ad_placement.dart';
import '../core/config/ads_config.dart';
import '../core/enums/ad_load_status.dart';
import '../core/enums/ad_type.dart';
import '../core/logging/ads_logger.dart';
import '../core/results/ad_failure.dart';
import '../core/results/ad_result.dart';
import '../ads/banner/banner_ad_config.dart';
import 'ads_service.dart';
import 'full_screen_ad_transfer.dart';
import 'native_ad_transfer.dart';

/// A lightweight in-memory ads service used before a real SDK is configured.
///
/// This implementation does not show real ads. It exists so the package has a
/// concrete service for development, architecture validation, and app-side
/// integration before Google Mobile Ads is wired in.
class MemoryAdsService
    implements AdsService, NativeAdTransfer, FullScreenAdTransfer {
  /// Creates an in-memory ads service. [nativeAdHeadline] is what
  /// [nativeHeadline] returns for a loaded native ad (used by the
  /// `native_check` test device check).
  MemoryAdsService({this.nativeAdHeadline});

  /// Headline reported for every loaded native ad; null = none.
  final String? nativeAdHeadline;

  final Map<AdPlacement, AdLoadStatus> _statuses =
      <AdPlacement, AdLoadStatus>{};

  AdsLogger _logger = const AdsLogger(enabled: false);
  bool _isInitialized = false;

  @override
  Future<AdResult<void>> initialize(AdsConfig config) async {
    _logger = AdsLogger(enabled: config.enableDebugLogs);
    _isInitialized = true;
    _logger.log('MemoryAdsService initialized');

    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    if (!_isInitialized) {
      return const AdResult.failure(
        AdFailure(
          code: 'not_initialized',
          message: 'Ads service has not been initialized.',
        ),
      );
    }

    _statuses[placement] = AdLoadStatus.ready;
    _logger.log('${placement.key} marked ready');

    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> show(
    AdPlacement placement, {
    void Function()? onShown,
  }) async {
    if (!_isInitialized) {
      return const AdResult.failure(
        AdFailure(
          code: 'not_initialized',
          message: 'Ads service has not been initialized.',
        ),
      );
    }

    if (_statuses[placement] != AdLoadStatus.ready) {
      _logger.log('${placement.key} is not ready');
      return const AdResult.failure(AdFailure.notReady());
    }

    _statuses[placement] = AdLoadStatus.idle;
    _logger.log('${placement.key} shown by memory service');
    onShown?.call();

    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> showRewarded({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) async {
    final result = await show(placement);
    if (result.isSuccess) {
      onRewardEarned();
    }

    return result;
  }

  @override
  Future<AdResult<void>> showRewardedInterstitial({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) async {
    final result = await show(placement);
    if (result.isSuccess) {
      onRewardEarned();
    }

    return result;
  }

  @override
  Widget banner(AdPlacement placement) {
    return const SizedBox.shrink();
  }

  @override
  Widget nativeAd(AdPlacement placement) {
    return const SizedBox.shrink();
  }

  @override
  Future<String?> nativeHeadline(AdPlacement placement) async =>
      _statuses[placement] == AdLoadStatus.ready ? nativeAdHeadline : null;

  @override
  Future<bool> transferNative({
    required AdPlacement from,
    required AdPlacement to,
  }) async {
    if (_statuses[from] != AdLoadStatus.ready) return false;
    _statuses.remove(from);
    _statuses[to] = AdLoadStatus.ready;
    _logger.log('${from.key} moved to ${to.key}');
    return true;
  }

  @override
  bool swapFullScreenAd({required AdPlacement from, required AdPlacement to}) {
    if (from == to ||
        from.type != to.type ||
        from.type == AdType.banner ||
        from.type == AdType.native ||
        _statuses[from] != AdLoadStatus.ready) {
      return false;
    }
    final hadAd = _statuses[to] == AdLoadStatus.ready;
    _statuses[to] = AdLoadStatus.ready;
    if (!hadAd) _statuses.remove(from);
    _logger.log('${from.key} moved to ${to.key}');
    return true;
  }

  @override
  Future<void> clear(AdPlacement placement) async {
    _statuses.remove(placement);
  }

  @override
  Future<void> clearType(AdType type) async {
    _statuses.removeWhere((placement, _) => placement.type == type);
  }

  @override
  Future<void> dispose() async {
    _statuses.clear();
    _isInitialized = false;
    _logger.log('MemoryAdsService disposed');
  }
}

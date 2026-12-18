import 'package:flutter/widgets.dart';

import '../../ads/banner/banner_ad_config.dart';
import '../../services/ads_service.dart';
import '../config/ad_placement.dart';
import '../config/ads_config.dart';
import '../enums/ad_type.dart';
import '../logging/ads_logger.dart';
import '../results/ad_failure.dart';
import '../results/ad_result.dart';
import 'ads_network.dart';

/// Bọc [AdsService] cho các manager: không gửi request khi chắc chắn mất
/// mạng ([AdsNetwork.hasInternet] sai), như base Android.
///
/// Lượt tải đó trả ngay [AdFailure.offline] để chỗ đang chờ đi tiếp; manager
/// ghi như một lần tải lỗi. Ad đã tải sẵn vẫn hiện được: chỉ chặn request,
/// không chặn hiện. Mọi lệnh khác chuyển thẳng cho service bên trong.
final class NetworkGatedAdsService implements AdsService {
  /// Bọc [inner]; trạng thái mạng đọc từ [AdsNetwork.instance].
  NetworkGatedAdsService(
    this.inner, {
    this.logger = const AdsLogger(enabled: false),
  });

  /// Service gọi SDK thật.
  final AdsService inner;

  /// Log khi chặn request.
  final AdsLogger logger;

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    if (!AdsNetwork.instance.hasInternet) {
      logger.log('${placement.key}: offline, request not sent');
      return const AdResult.failure(AdFailure.offline());
    }
    if (AdsNetwork.instance.simulatesHangingLoads) {
      // Giả lập Wi-Fi không ra internet: SDK treo tới hết giờ rồi mới lỗi.
      logger.log('${placement.key}: simulated network without internet');
      await Future<void>.delayed(AdsNetwork.simulatedHang);
      return const AdResult.failure(
        AdFailure.network('Simulated network without internet'),
      );
    }
    return inner.load(placement, bannerConfig: bannerConfig);
  }

  @override
  Future<AdResult<void>> initialize(AdsConfig config) =>
      inner.initialize(config);

  @override
  Future<AdResult<void>> show(
    AdPlacement placement, {
    void Function()? onShown,
  }) => inner.show(placement, onShown: onShown);

  @override
  Future<AdResult<void>> showRewarded({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) =>
      inner.showRewarded(placement: placement, onRewardEarned: onRewardEarned);

  @override
  Future<AdResult<void>> showRewardedInterstitial({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) => inner.showRewardedInterstitial(
    placement: placement,
    onRewardEarned: onRewardEarned,
  );

  @override
  Widget banner(AdPlacement placement) => inner.banner(placement);

  @override
  Widget nativeAd(AdPlacement placement) => inner.nativeAd(placement);

  @override
  Future<void> clear(AdPlacement placement) => inner.clear(placement);

  @override
  Future<void> clearType(AdType type) => inner.clearType(type);

  @override
  Future<void> dispose() => inner.dispose();
}

import 'package:flutter/widgets.dart';

import '../../ads/banner/banner_ad_config.dart';
import '../../services/ads_service.dart';
import '../config/ad_placement.dart';
import '../config/ads_config.dart';
import '../enums/ad_type.dart';
import '../load/load_backoff.dart';
import '../logging/ads_logger.dart';
import '../results/ad_failure.dart';
import '../results/ad_result.dart';
import 'ads_network.dart';

/// Bọc [AdsService] cho các manager, quyết định có gửi request hay không,
/// như base Android:
///
/// - chắc chắn mất mạng ([AdsNetwork.hasInternet] sai): trả ngay
///   [AdFailure.offline];
/// - chuỗi ID của placement đang nghỉ sau một lượt không ra ad
///   ([AdsLoadBackoff]): trả ngay [AdFailure.backingOff]. Kết quả mỗi lượt
///   tải được ghi vào [AdsLoadBackoff] ở đây.
///
/// Chỗ đang chờ nhận lỗi đó và đi tiếp; manager ghi như một lần tải lỗi. Ad đã
/// tải sẵn vẫn hiện được: chỉ chặn request, không chặn hiện. Mọi lệnh khác
/// chuyển thẳng cho service bên trong.
final class NetworkGatedAdsService implements AdsService {
  /// Bọc [inner]; trạng thái mạng đọc từ [AdsNetwork.instance], chuỗi ID của
  /// placement đọc từ [adUnitIdsFor].
  NetworkGatedAdsService(
    this.inner, {
    required this.adUnitIdsFor,
    this.logger = const AdsLogger(enabled: false),
  });

  /// Service gọi SDK thật.
  final AdsService inner;

  /// Chuỗi ID (waterfall) của placement, khoá của khoảng nghỉ.
  final List<String> Function(AdPlacement placement) adUnitIdsFor;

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
    final ids = adUnitIdsFor(placement);
    final backoff = AdsLoadBackoff.instance;
    final wait = backoff.remaining(placement.type, ids);
    if (wait > Duration.zero) {
      logger.log(
        '${placement.key}: no ad last time, backing off '
        '${_seconds(wait)}s more, request not sent',
      );
      return const AdResult.failure(AdFailure.backingOff());
    }
    final AdResult<void> result;
    if (AdsNetwork.instance.simulatesHangingLoads) {
      // Giả lập Wi-Fi không ra internet: SDK treo tới hết giờ rồi mới lỗi.
      logger.log('${placement.key}: simulated network without internet');
      await Future<void>.delayed(AdsNetwork.simulatedHang);
      result = const AdResult.failure(
        AdFailure.network('Simulated network without internet'),
      );
    } else {
      result = await inner.load(placement, bannerConfig: bannerConfig);
    }
    switch (result) {
      case AdSuccess<void>():
        backoff.onLoaded(placement.type, ids);
      case AdFailed<void>(:final failure):
        final next = backoff.onFailed(placement.type, ids, failure);
        if (next != null) {
          logger.log(
            '${placement.key}: no ad (${failure.code}), '
            'backing off ${_seconds(next)}s',
          );
        }
    }
    return result;
  }

  static int _seconds(Duration wait) => (wait.inMilliseconds + 999) ~/ 1000;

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

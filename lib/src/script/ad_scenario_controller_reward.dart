part of 'ad_scenario_controller.dart';

/// Kết quả của [AdScenarioController.showRewardAds], như `RewardResult` của
/// base Android.
enum AdRewardStatus {
  /// Xem đủ, user đã nhận thưởng (`onRewardEarned` đã chạy).
  rewarded,

  /// User đóng quảng cáo trước khi đủ, hoặc đóng màn chờ tải quảng cáo.
  skipped,

  /// Không hiện được: placement tắt hoặc chưa có trên web, quảng cáo bị tắt
  /// (Premium, `ads_profile` tắt), lỗi cấu hình (consent, ID test ở bản
  /// production), hoặc đang có luồng toàn màn hình khác. Tải lỗi / hết giờ /
  /// mất mạng không vào đây: màn chờ hỏi Try again, user đóng thì là [skipped].
  /// App tự quyết vẫn cho thưởng (vd user
  /// Premium) hay báo thử lại sau.
  unavailable,
}

/// Kết quả 1 lần gọi [AdScenarioController.showRewardAds].
final class AdRewardResult {
  const AdRewardResult._(this.plan, this.status, [this.failure]);

  final AdScenarioPlan plan;
  final AdRewardStatus status;

  /// Lý do khi [status] là [AdRewardStatus.unavailable]: `consent_denied`,
  /// `test_ad_unit_in_production`, `fullscreen_flow_active`... Null khi
  /// placement tắt (Premium, `enable: false`, chưa có trên web).
  final AdFailure? failure;

  /// User đã nhận thưởng.
  bool get rewarded => status == AdRewardStatus.rewarded;
}

/// Luồng quảng cáo thưởng của [AdScenarioController], như
/// `BaseActivity.showReward` của base Android, nhưng màn chờ phủ toàn màn
/// như luồng inter, và như base Android chỉ màn chờ này có nút đóng (thay
/// cho Huỷ) và Try again khi tải lỗi.
extension _RewardFlow on AdScenarioController {
  Future<AdRewardResult> _showRewardAds(
    BuildContext context,
    String key, {
    required VoidCallback onRewardEarned,
    required Widget loading,
    required Duration readyTimeout,
  }) async {
    final plan = resolve(key);
    final type = plan.configType;
    if (type != null &&
        type != AdConfigType.reward &&
        type != AdConfigType.rewardInter) {
      throw ArgumentError.value(
        key,
        'key',
        'showRewardAds needs a placement with type: reward or reward_inter',
      );
    }
    final step = plan.reward;
    if (!plan.isEnabled || step == null) {
      return AdRewardResult._(plan, AdRewardStatus.unavailable);
    }
    if (_flowActive || _welcomeBackOpen) {
      return AdRewardResult._(
        plan,
        AdRewardStatus.unavailable,
        const AdFailure(
          code: 'fullscreen_flow_active',
          message: 'Another fullscreen ad flow is running.',
        ),
      );
    }

    _flowActive = true;
    final placement = step.placement;
    final wait = _ReadyWait(
      readyTimeout == Duration.zero ? null : readyTimeout,
      logger: _logger,
    );
    _FullscreenLoadingRoute? loadingRoute;
    AppLifecycleListener? coverWatch;
    try {
      // Reward chỉ tải khi user bấm (như base Android): chưa có ad sẵn thì
      // tải và chờ trên màn loading. Tải lỗi, hết giờ hoặc chưa ra internet
      // thì chính màn đó báo lỗi kèm Try again / đóng (như dialog của base);
      // lượt tải vẫn đi nếu còn đường mạng, ad về thì để cho lần bấm sau.
      // Chưa có ad: lấy ad chưa hiện của reward khác cùng chuỗi ID trước.
      CoreAds.takeLoadedAd(placement);
      if (!CoreAds.canShow(placement)) {
        loadingRoute = _openLoadingRoute(context, loading, interactive: true);
        final loaded = await _loadOnScreen(
          wait,
          placement,
          (_) => _startLoad(placement),
          prompt: loadingRoute?.prompt,
        );
        if (loaded case AdFailed<void>(:final failure)) {
          // User đóng màn chờ (hoặc không thử lại): như Huỷ của base Android.
          if (_userCancelled(loaded)) {
            return AdRewardResult._(plan, AdRewardStatus.skipped);
          }
          return AdRewardResult._(plan, AdRewardStatus.unavailable, failure);
        }
        // Màn gọi reward đã bị app gỡ trong lúc chờ: không hiện nữa, như base
        // Android (dialog chờ đóng theo màn, không hiện ad).
        if (!context.mounted) {
          return AdRewardResult._(
            plan,
            AdRewardStatus.unavailable,
            const AdFailure.notReady('The screen closed while waiting'),
          );
        }
        // Màn loading nằm dưới quảng cáo tới khi quảng cáo phủ app (app rời
        // `resumed`, cùng cách `FullscreenCoverWatch` nhận biết) hoặc lần
        // hiện kết thúc: user không thấy lại màn cũ trước khi quảng cáo lên.
        final route = loadingRoute;
        if (route != null) {
          coverWatch = AppLifecycleListener(
            onStateChange: (state) {
              if (state != AppLifecycleState.resumed) route.close();
            },
          );
        }
      }

      var earned = false;
      void earn() {
        earned = true;
        onRewardEarned();
      }

      final result = placement.type == AdType.rewardedInterstitial
          ? await CoreAds.showRewardedInterstitial(
              placement: placement,
              onRewardEarned: earn,
            )
          : await CoreAds.showRewarded(
              placement: placement,
              onRewardEarned: earn,
            );
      if (earned) return AdRewardResult._(plan, AdRewardStatus.rewarded);
      return switch (result) {
        AdSuccess<void>() => AdRewardResult._(plan, AdRewardStatus.skipped),
        AdFailed<void>(:final failure) => AdRewardResult._(
          plan,
          AdRewardStatus.unavailable,
          failure,
        ),
      };
    } finally {
      coverWatch?.dispose();
      loadingRoute?.close();
      wait.cancel();
      _flowActive = false;
      _applyPendingScenario();
    }
  }
}

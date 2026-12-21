part of 'ad_scenario_controller.dart';

/// Phần chạy của quảng cáo resume; API công khai nằm ở [AdScenarioController].
extension _ResumeFlow on AdScenarioController {
  void _onAppState(AppState state) {
    if (state == AppState.background) {
      _wentToBackground = true;
      return;
    }
    if (!_wentToBackground) return;
    _wentToBackground = false;
    if (_skipNextResume) {
      _skipNextResume = false;
      return;
    }
    unawaited(showResumeAds());
  }

  /// Quảng cáo resume của [plan] đã tải sẵn, hiện được ngay: inter / App Open
  /// sẵn sàng, hoặc native (`native_as_inter`, native thay inter) đã tải.
  bool _resumeAdReady(AdScenarioPlan plan) {
    for (final step in [plan.interstitial, plan.appOpen]) {
      if (step != null && CoreAds.canShow(step.placement)) return true;
    }
    final native = plan.native;
    return native != null && _isLoaded(native.placement);
  }

  /// Mọi ad của resume đang nghỉ sau no-fill: lượt tải nào cũng trả
  /// `backing_off` ngay.
  bool _resumeBackingOff(AdScenarioPlan plan) {
    final placements = [
      plan.interstitial?.placement,
      plan.appOpen?.placement,
      plan.native?.placement,
    ].nonNulls;
    return placements.isNotEmpty && placements.every(_backingOff);
  }

  Future<AdScenarioShowResult?> _showResumeAds() async {
    if (!_initialized || _flowActive || _welcomeBackOpen) return null;
    final key = script.resumeKey;
    if (key == null) return null;
    final plan = resolve(key);
    if (!plan.isEnabled) return null;
    if (plan.gapPlacement case final gate? when !CoreAds.canAttemptShow(gate)) {
      return null;
    }
    final navigator = _resumeNavigatorKey?.currentState;
    if (navigator == null || !navigator.mounted) return null;
    // Chưa có ad sẵn: lấy ad chưa hiện của placement khác cùng chuỗi ID.
    for (final step in [plan.interstitial, plan.appOpen].nonNulls) {
      CoreAds.takeLoadedAd(step.placement);
    }
    // Mạng chưa ra internet mà chưa có ad tải sẵn: không mở màn chờ / Welcome
    // Back, vì không có gì để chờ. Còn đường mạng (máy chưa xác nhận được
    // internet) thì vẫn tải chạy nền: ad về nằm cache cho lần quay lại sau.
    final network = AdsNetwork.instance;
    if (!network.isOnline && !_resumeAdReady(plan)) {
      if (network.hasInternet) unawaited(preloadScenario(key));
      return null;
    }
    // Chưa có ad sẵn và mọi ad của resume đang nghỉ sau no-fill: cũng không
    // có gì để chờ. Hết nghỉ thì lần quay lại sau tải như thường.
    if (!_resumeAdReady(plan) && _resumeBackingOff(plan)) return null;
    // `aoa`: không có màn Welcome Back, App Open hiện ngay.
    if (plan.format == AdConfigFormat.aoa) {
      return showFullscreenAds(
        navigator.context,
        key,
        loading: _resumeLoading,
        readyTimeout: _resumeReadyTimeout,
      );
    }
    // `custom_ui: true` + app có màn riêng: màn của app; còn lại màn mặc định.
    final appScreen = plan.customUi ? _welcomeBack : null;
    final style = _welcomeBackStyle;
    final AdWelcomeBackBuilder welcomeBack =
        appScreen ??
        (context, request) => AdWelcomeBackScreen(
          controller: this,
          request: request,
          style: style,
        );

    _welcomeBackOpen = true;
    AdScenarioShowResult? result;
    // Bấm Continue nhiều lần dùng chung 1 lần hiện quảng cáo.
    Future<AdScenarioShowResult>? continuing;
    late final Route<void> route;
    Future<AdScenarioShowResult> continueFrom(BuildContext context) async {
      void closeWelcomeBack() {
        if (route.isActive) navigator.removeRoute(route);
      }

      // Màn của app: chờ ad như showFullscreenAds. Màn mặc định đã chờ ad
      // lúc mở: Continue chỉ hiện ad đã tải xong.
      final shown = await _showFullscreenAds(
        context,
        key,
        onboardingPage: null,
        loading: appScreen != null ? _resumeLoading : null,
        preloadNextAd: true,
        skipInterstitial: false,
        onBeforeInterstitialShow: null,
        onAdReady: null,
        loadTimeout: appScreen != null ? _resumeReadyTimeout : Duration.zero,
        readyOnly: appScreen == null,
        // Native đóng thì gỡ Welcome Back cùng khung hình với màn nền, không
        // để lộ lại màn này trong lúc luồng chờ native gỡ hẳn.
        onNativeClosed: closeWelcomeBack,
      );
      result = shown;
      closeWelcomeBack();
      return shown;
    }

    // Mở và gỡ không hiệu ứng, như màn loading và màn nền native: không có
    // lúc hai màn chồng lên nhau nửa trong suốt.
    route = PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) => welcomeBack(
        context,
        AdResumeRequest._(
          plan: plan,
          onContinue: () => continuing ??= continueFrom(context),
        ),
      ),
    );
    try {
      await navigator.push(route);
    } finally {
      _welcomeBackOpen = false;
      _applyPendingScenario();
    }
    return result;
  }
}

/// App dựng màn Welcome Back riêng (`custom_ui: true`) khi user quay lại app
/// (xem [AdScenarioController.startResumeAds]).
typedef AdWelcomeBackBuilder =
    Widget Function(BuildContext context, AdResumeRequest request);

/// 1 lần quay lại app, đưa cho màn Welcome Back của app.
final class AdResumeRequest {
  const AdResumeRequest._({required this.plan, required this.onContinue});

  /// Plan của placement `type: resume`.
  final AdScenarioPlan plan;

  /// Gắn vào nút Continue: hiện quảng cáo resume rồi đóng màn Welcome Back.
  final Future<AdScenarioShowResult> Function() onContinue;
}

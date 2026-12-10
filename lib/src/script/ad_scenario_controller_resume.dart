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
    final welcomeBack = _welcomeBack;
    // Màn mặc định cho `custom_ui: false` chưa có: hiện quảng cáo ngay.
    if (welcomeBack == null ||
        !plan.customUi ||
        plan.format == AdConfigFormat.aoa) {
      return showFullscreenAds(
        navigator.context,
        key,
        loading: _resumeLoading,
        readyTimeout: _resumeReadyTimeout,
      );
    }

    _welcomeBackOpen = true;
    AdScenarioShowResult? result;
    // Bấm Continue nhiều lần dùng chung 1 lần hiện quảng cáo.
    Future<AdScenarioShowResult>? continuing;
    late final Route<void> route;
    Future<AdScenarioShowResult> continueFrom(BuildContext context) async {
      final shown = await showFullscreenAds(
        context,
        key,
        loading: _resumeLoading,
        readyTimeout: _resumeReadyTimeout,
      );
      result = shown;
      if (route.isActive) navigator.removeRoute(route);
      return shown;
    }

    route = MaterialPageRoute<void>(
      builder: (context) => welcomeBack(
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

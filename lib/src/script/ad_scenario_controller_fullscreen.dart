part of 'ad_scenario_controller.dart';

/// Luồng toàn màn hình của [AdScenarioController]: inter / App Open rồi
/// native toàn màn hình.
extension _FullscreenFlow on AdScenarioController {
  /// [loadTimeout]: thời gian tối đa user nhìn màn loading chờ ad (xem
  /// [_ReadyWait]); [Duration.zero] = không giới hạn.
  Future<AdScenarioShowResult> _showFullscreenAds(
    BuildContext context,
    String key, {
    required int? onboardingPage,
    required Widget? loading,
    required bool preloadNextAd,
    required bool skipInterstitial,
    required Future<void> Function(AdPlacement placement)?
    onBeforeInterstitialShow,
    required Future<void> Function()? onAdReady,
    required Duration loadTimeout,
  }) async {
    var plan = resolve(key);
    if (plan.inlineMode != null) {
      throw ArgumentError.value(key, 'key', 'Inline ads belong in CoreAdSlot');
    }
    var isSplashFallback = false;
    if (_splashFallbackPending &&
        script.settings.splashFallback.contains(key)) {
      _splashFallbackPending = false;
      final fallback = _coordinator.resolveSplashFallback(key);
      if (fallback.isEnabled) {
        plan = fallback;
        isSplashFallback = true;
      } else {
        logAdScriptError(
          key,
          'this placement cannot show the splash fallback interstitial',
          action: 'splash fallback dropped',
        );
      }
    }
    final isOnboarding = plan.configType == AdConfigType.onboarding;
    if (isOnboarding) {
      final pages = script[key]?.pages ?? const <int>{};
      if (!pages.contains(onboardingPage)) {
        return AdScenarioShowResult(plan: plan, nativeAdShown: false);
      }
    }
    if (!plan.isEnabled) {
      return AdScenarioShowResult(plan: plan, nativeAdShown: false);
    }
    if (_flowActive) {
      return AdScenarioShowResult._skipped(
        plan,
        'fullscreen_flow_active',
        'Another fullscreen ad flow is running.',
      );
    }
    // Lần bù Splash không tính nhịp `step`.
    final countsStep = !isSplashFallback;
    if (countsStep && !_coordinator.takeStep(key)) {
      return AdScenarioShowResult(
        plan: plan,
        fullscreenResult: _coordinator.stepSkipped(key),
        nativeAdShown: false,
      );
    }
    // Từ đây lần gọi đã được đếm; ad không hiện thì trả lại lượt đếm để lần
    // gọi sau vẫn tới nhịp.
    if (plan.gapPlacement case final gate? when !CoreAds.canAttemptShow(gate)) {
      if (countsStep) _coordinator.undoStep(key);
      return AdScenarioShowResult._skipped(
        plan,
        'fullscreen_gap_active',
        '$key is too close to the previous fullscreen ad.',
      );
    }

    _flowActive = true;
    var adShown = false;
    try {
      final result = await _runFullscreenFlow(
        context,
        plan,
        loading: loading,
        preloadNextAd: preloadNextAd,
        skipInterstitial: skipInterstitial,
        isOnboarding: isOnboarding,
        onBeforeInterstitialShow: onBeforeInterstitialShow,
        onAdReady: onAdReady,
        loadTimeout: loadTimeout == Duration.zero ? null : loadTimeout,
      );
      adShown = result.adShown;
      return result;
    } finally {
      if (countsStep && !adShown) _coordinator.undoStep(key);
      _flowActive = false;
      _applyPendingScenario();
    }
  }

  Future<AdScenarioShowResult> _runFullscreenFlow(
    BuildContext context,
    AdScenarioPlan plan, {
    required Widget? loading,
    required bool preloadNextAd,
    required bool skipInterstitial,
    required bool isOnboarding,
    required Future<void> Function(AdPlacement placement)?
    onBeforeInterstitialShow,
    required Future<void> Function()? onAdReady,
    required Duration? loadTimeout,
  }) async {
    final inter = skipInterstitial ? null : plan.interstitial;
    final appOpen = plan.appOpen;
    final native = plan.native;
    final skipWhenMissing =
        plan.format == AdConfigFormat.interThenNative &&
        plan.fallback == AdFallbackMode.skip &&
        inter != null &&
        native != null;

    var readyReported = false;
    Future<void> reportReady() async {
      if (readyReported) return;
      readyReported = true;
      await onAdReady?.call();
    }

    final wait = _ReadyWait(loadTimeout);
    Future<AdResult<void>> load(AdPlacement placement) => wait.isExpired
        ? Future.value(const AdResult.failure(AdFailure.notReady()))
        : wait.forLoad(_startLoad(placement));

    // Lượt tải native dùng chung cho tải trước (lúc inter hiện) và lần chờ
    // native; bản thân lượt tải không có hạn nên hết giờ chờ vẫn tải tiếp.
    Future<AdResult<void>>? nativeLoading;
    Future<AdResult<void>> startNativeLoad() =>
        nativeLoading ??= _isLoaded(native!.placement)
        ? Future.value(const AdResult.success(null))
        : _startLoad(native.placement);
    void preloadFollowingNative() {
      if (preloadNextAd && native != null) unawaited(startNativeLoad());
    }

    try {
      _FullscreenLoadingRoute? loadingRoute;
      AdResult<void>? fullscreenResult;
      try {
        if (skipWhenMissing) {
          final interReady = CoreAds.canShow(inter.placement);
          if (!interReady || !_isLoaded(native.placement)) {
            loadingRoute = _openLoadingRoute(context, loading);
          }
          final loaded = await Future.wait([
            interReady
                ? Future.value(const AdResult<void>.success(null))
                : load(inter.placement),
            wait.forLoad(startNativeLoad()),
          ]);
          if (loaded.any((result) => result.isFailure)) {
            return AdScenarioShowResult._skipped(
              plan,
              'fallback_skipped',
              '${plan.key} needs both ads loaded (fallback: skip).',
            );
          }
        }
        if (inter != null) {
          fullscreenResult = await _coordinator.showInterstitialStep(
            inter,
            loadIfNeeded: true,
            loadAd: (placement) {
              loadingRoute ??= _openLoadingRoute(context, loading);
              return load(placement);
            },
            onShown: () => loadingRoute?.close(),
            onShowStarted: (_) => preloadFollowingNative(),
            onBeforeShow: (placement) async {
              await onBeforeInterstitialShow?.call(placement);
              await reportReady();
            },
          );
        } else if (appOpen != null && context.mounted) {
          if (!CoreAds.canShow(appOpen.placement)) {
            loadingRoute ??= _openLoadingRoute(context, loading);
            final loaded = await load(appOpen.placement);
            if (loaded.isFailure) fullscreenResult = loaded;
          }
          if (fullscreenResult == null) {
            await reportReady();
            final showing = CoreAds.showAppOpen(
              appOpen.placement,
              onShown: () => loadingRoute?.close(),
            );
            preloadFollowingNative();
            fullscreenResult = await showing;
          }
        }
      } finally {
        loadingRoute?.close();
      }

      if (native == null || !context.mounted) {
        return AdScenarioShowResult(
          plan: plan,
          fullscreenResult: fullscreenResult,
          nativeAdShown: false,
        );
      }
      // `fallback: skip`: inter đã tải mà không hiện được thì bỏ cả native.
      if (skipWhenMissing && fullscreenResult?.isSuccess != true) {
        return AdScenarioShowResult(
          plan: plan,
          fullscreenResult: fullscreenResult,
          nativeAdShown: false,
        );
      }
      // Có ad vừa hiện: chờ native là 1 lần chờ mới.
      if (fullscreenResult?.isSuccess == true) wait.restart();
      final AdResult<void> nativeResult;
      if (_isLoaded(native.placement)) {
        nativeResult = const AdResult.success(null);
      } else if (wait.isExpired) {
        // Đã chờ hết hạn mà chưa hiện được ad nào: không mở thêm màn loading.
        nativeResult = const AdResult.failure(AdFailure.notReady());
      } else {
        final nativeRoute = _openLoadingRoute(context, loading);
        try {
          nativeResult = await wait.forLoad(startNativeLoad());
        } finally {
          nativeRoute?.close();
        }
      }
      if (nativeResult.isFailure || !context.mounted) {
        return AdScenarioShowResult(
          plan: plan,
          fullscreenResult: fullscreenResult,
          nativeAdShown: false,
          nativeLoadFailure: switch (nativeResult) {
            AdFailed<void>(failure: final failure) => failure,
            AdSuccess<void>() => null,
          },
        );
      }
      await reportReady();
      if (!context.mounted) {
        return AdScenarioShowResult(
          plan: plan,
          fullscreenResult: fullscreenResult,
          nativeAdShown: false,
        );
      }
      var nativeAdShown = false;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (routeContext) => Scaffold(
            body: AdsFullScreenNative(
              step: native,
              loading: loading,
              textCloseButton: isOnboarding
                  ? script.settings.onboardingFullCloseButton.textButton
                  : null,
              onVisible: () => nativeAdShown = true,
              onClose: () => Navigator.of(routeContext).pop(),
            ),
          ),
        ),
      );
      // Native thay cho Inter: tính như 1 lần Inter cho khoảng cách, tính từ
      // lúc user đóng (giống Inter / App Open).
      if (nativeAdShown && plan.isInterLike) {
        CoreAds.markFullscreenShown(plan.gapPlacement!);
      }
      return AdScenarioShowResult(
        plan: plan,
        fullscreenResult: fullscreenResult,
        nativeAdShown: nativeAdShown,
      );
    } finally {
      wait.cancel();
    }
  }

  bool _isLoaded(AdPlacement placement) =>
      CoreAds.getStatus(placement) == AdLoadStatus.ready;

  /// Bắt đầu tải [placement]; lỗi bất ngờ trả về thành [AdFailure].
  Future<AdResult<void>> _startLoad(AdPlacement placement) async {
    try {
      return await CoreAds.load(placement);
    } catch (error) {
      return AdResult.failure(
        AdFailure.unknown('Could not load ${placement.key}', error),
      );
    }
  }

  _FullscreenLoadingRoute? _openLoadingRoute(
    BuildContext context,
    Widget? loading,
  ) {
    if (loading == null || !context.mounted) return null;
    return _FullscreenLoadingRoute.open(context, loading);
  }
}

/// Hạn chờ tải ad của 1 luồng toàn màn hình.
///
/// Các lần chờ liên tiếp khi chưa có ad nào hiện dùng chung 1 hạn [timeout]
/// (kể cả chờ song song), tính từ lần chờ đầu tiên: user nhìn màn loading
/// tối đa từng ấy. Có ad hiện rồi thì [restart] để lần chờ sau (native sau
/// inter) có hạn mới. Hết hạn chỉ bỏ lần chờ: lượt tải đang chạy vẫn tiếp tục
/// để dùng cho lần gọi sau. [timeout] null = chờ đến khi tải xong.
final class _ReadyWait {
  _ReadyWait(this.timeout);

  final Duration? timeout;
  Timer? _timer;
  Completer<void>? _expired;

  bool get isExpired => _expired?.isCompleted ?? false;

  /// Chờ [loading] tới khi tải xong hoặc hết hạn (`not_ready`).
  Future<AdResult<void>> forLoad(Future<AdResult<void>> loading) {
    final timeout = this.timeout;
    if (timeout == null) return loading;
    if (isExpired) {
      return Future.value(const AdResult.failure(AdFailure.notReady()));
    }
    final expired = _expired ??= _start(timeout);
    return Future.any([
      loading,
      expired.future.then(
        (_) => const AdResult<void>.failure(AdFailure.notReady()),
      ),
    ]);
  }

  Completer<void> _start(Duration timeout) {
    final expired = Completer<void>();
    _timer = Timer(timeout, () {
      if (!expired.isCompleted) expired.complete();
    });
    return expired;
  }

  /// Bắt đầu tính hạn mới cho lần chờ kế tiếp.
  void restart() {
    _timer?.cancel();
    _timer = null;
    _expired = null;
  }

  /// Dừng đồng hồ khi luồng kết thúc.
  void cancel() => _timer?.cancel();
}

/// Giữ route loading cho đến khi SDK báo ad đã hiện hoặc lần show kết thúc.
final class _FullscreenLoadingRoute {
  _FullscreenLoadingRoute._(this.navigator, this.route);

  final NavigatorState navigator;
  final PageRoute<void> route;
  bool _closed = false;

  static _FullscreenLoadingRoute open(BuildContext context, Widget loading) {
    final navigator = Navigator.of(context);
    final backgroundColor = Theme.of(context).scaffoldBackgroundColor;
    final route = PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) => PopScope(
        canPop: false,
        child: Material(
          color: backgroundColor,
          child: SizedBox.expand(child: loading),
        ),
      ),
    );
    final session = _FullscreenLoadingRoute._(navigator, route);
    navigator.push(route);
    return session;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    if (navigator.mounted && route.isActive) navigator.removeRoute(route);
  }
}

/// Kết quả của một lần gọi [AdScenarioController.showFullscreenAds].
///
/// [fullscreenResult] là kết quả inter/app-open; [nativeAdShown] cho biết
/// native toàn màn hình đã thực sự xuất hiện hay chưa.
final class AdScenarioShowResult {
  const AdScenarioShowResult({
    required this.plan,
    required this.nativeAdShown,
    this.fullscreenResult,
    this.nativeLoadFailure,
  });

  /// Cả luồng bị bỏ qua trước khi hiện, với mã [code].
  factory AdScenarioShowResult._skipped(
    AdScenarioPlan plan,
    String code,
    String message,
  ) => AdScenarioShowResult(
    plan: plan,
    nativeAdShown: false,
    fullscreenResult: AdResult.failure(AdFailure(code: code, message: message)),
  );

  final AdScenarioPlan plan;

  /// Kết quả inter / app-open, hoặc lý do bỏ qua cả luồng
  /// (`step_count_skipped`, `fullscreen_gap_active`, `fallback_skipped`,
  /// `fullscreen_flow_active`).
  final AdResult<void>? fullscreenResult;

  /// Native toàn màn hình đã thực sự xuất hiện.
  final bool nativeAdShown;

  /// Lỗi tải native khiến route native không được mở.
  final AdFailure? nativeLoadFailure;

  /// User đã thấy ít nhất 1 quảng cáo của luồng.
  bool get adShown => fullscreenResult?.isSuccess == true || nativeAdShown;
}

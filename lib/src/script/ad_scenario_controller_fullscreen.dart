part of 'ad_scenario_controller.dart';

/// Luồng toàn màn hình của [AdScenarioController]: inter / App Open rồi
/// native toàn màn hình.
extension _FullscreenFlow on AdScenarioController {
  /// [loadTimeout]: thời gian tối đa user nhìn màn loading chờ ad (xem
  /// [_ReadyWait]); [Duration.zero] = không giới hạn. [readyOnly]: chỉ hiện
  /// ad đã tải xong, không chờ (nút Continue của màn Welcome Back mặc định,
  /// màn đã chờ lúc mở). [onNativeClosed]: chạy ngay khi màn nền native vừa
  /// gỡ, cùng khung hình, trước khi luồng chờ native huỷ hẳn rồi trả kết quả
  /// (để gỡ luôn màn bên dưới, như Welcome Back).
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
    AdTextBuilder? nextLabel,
    bool readyOnly = false,
    VoidCallback? onNativeClosed,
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
          'this placement cannot show the splash fallback ad',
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
    // Lần bù Splash không tính nhịp `step` và không bị khoảng nghỉ chặn.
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
    if (plan.gapPlacement case final gate?
        when !isSplashFallback && !CoreAds.canAttemptShow(gate)) {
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
        nextLabel: nextLabel,
        onBeforeInterstitialShow: onBeforeInterstitialShow,
        onAdReady: onAdReady,
        loadTimeout: loadTimeout == Duration.zero ? null : loadTimeout,
        ignoreCooldown: isSplashFallback,
        readyOnly: readyOnly,
        onNativeClosed: onNativeClosed,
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
    required AdTextBuilder? nextLabel,
    required Future<void> Function(AdPlacement placement)?
    onBeforeInterstitialShow,
    required Future<void> Function()? onAdReady,
    required Duration? loadTimeout,
    bool ignoreCooldown = false,
    bool readyOnly = false,
    VoidCallback? onNativeClosed,
  }) async {
    final inter = skipInterstitial ? null : plan.interstitial;
    // Inter Splash về muộn hiện trước ad của chính placement (không tải thêm).
    var lateSplashInter = inter == null
        ? null
        : _coordinator.lateSplashInterFor(plan);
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

    final wait = readyOnly
        ? _ReadyWait.expired()
        : _ReadyWait(loadTimeout, logger: _logger);
    // Chiều màn hình lúc inter được tải, đọc ngay trước khi hiện.
    bool? interLandscape;
    Future<AdResult<void>> load(AdPlacement placement) => wait.isExpired
        ? Future.value(const AdResult.failure(AdFailure.notReady()))
        : wait.forLoad(_startLoad(placement), placement);

    // Lượt tải native dùng chung cho tải trước (lúc inter hiện) và lần chờ
    // native; bản thân lượt tải không có hạn nên hết giờ chờ vẫn tải tiếp.
    Future<AdResult<void>>? nativeLoading;
    // Kết quả của lượt đó khi đã xong (vd lỗi `backing_off` trả ngay).
    AdResult<void>? nativeLoadResult;
    Future<AdResult<void>> startNativeLoad() => nativeLoading ??=
        (_isLoaded(native!.placement)
                ? Future.value(const AdResult<void>.success(null))
                : isOnboarding
                ? _loadOnceInitialized(native.placement)
                : _startLoad(native.placement))
            .then((result) {
              nativeLoadResult = result;
              return result;
            });
    bool nativeFailed() => nativeLoadResult?.isFailure ?? false;
    void preloadFollowingNative() {
      if (preloadNextAd && native != null) unawaited(startNativeLoad());
    }

    // Màn nền của native, như `NativeBreakActivity` của base Android: mở
    // không hiệu ứng ngay khi inter / App Open báo đã hiện, nằm dưới quảng cáo
    // và khoá theo chiều của nó. Quảng cáo đóng thì user thấy nền này chứ không
    // thấy lại màn cũ, native gắn vào đây ngay. Native không vẽ sẵn dưới quảng
    // cáo: ad bị che không được tính impression.
    _NativeBreakRoute? breakRoute;
    void openBreak({required bool landscape}) {
      if (native == null || breakRoute != null || !context.mounted) return;
      breakRoute = _NativeBreakRoute.open(
        context,
        native.placement,
        lock: _orientationLock(landscape),
        restore: appOrientations,
      );
    }

    void onFullscreenShown(_FullscreenLoadingRoute? loadingRoute) {
      loadingRoute?.close();
      // Native đã tải lỗi hoặc đang nghỉ sau no-fill: không có gì để hiện
      // sau quảng cáo, không mở màn nền.
      if (context.mounted &&
          !nativeFailed() &&
          !(native != null && _backingOff(native.placement))) {
        openBreak(landscape: interLandscape ?? _isLandscape(context));
      }
    }

    try {
      _FullscreenLoadingRoute? loadingRoute;
      AdResult<void>? fullscreenResult;
      try {
        if (skipWhenMissing) {
          // Lấy ad chưa hiện của inter khác (Splash về muộn trước) ngay, để
          // không tải / mở màn chờ khi đã có ad; lần hiện bên dưới không lấy
          // lại ad Splash nữa.
          _coordinator.takeLoadedInterstitial(
            inter.placement,
            preferAdOf: lateSplashInter,
            ignoreCooldown: ignoreCooldown,
          );
          lateSplashInter = null;
          final interReady = ignoreCooldown
              ? _isLoaded(inter.placement)
              : CoreAds.canShow(inter.placement);
          final missing = [
            if (!interReady) inter.placement,
            if (!_isLoaded(native.placement)) native.placement,
          ];
          // Một trong hai đang nghỉ sau no-fill thì kết quả là bỏ qua ngay.
          if (missing.isNotEmpty && !missing.any(_backingOff)) {
            loadingRoute = _openLoadingRoute(context, loading);
          }
          final loaded = await Future.wait([
            interReady
                ? Future.value(const AdResult<void>.success(null))
                : load(inter.placement),
            wait.forLoad(startNativeLoad(), native.placement),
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
              if (!_backingOff(placement)) {
                loadingRoute ??= _openLoadingRoute(context, loading);
              }
              return load(placement);
            },
            onShown: () => onFullscreenShown(loadingRoute),
            onShowStarted: (_) => preloadFollowingNative(),
            onBeforeShow: (adPlacement) async {
              // Chiều của ad sắp hiện (chiều lúc tải, đi theo ad khi lấy
              // từ placement khác).
              interLandscape = CoreAds.interstitialLoadedInLandscape(
                adPlacement,
              );
              await onBeforeInterstitialShow?.call(inter.placement);
              await reportReady();
            },
            ignoreCooldown: ignoreCooldown,
            preferAdOf: lateSplashInter,
          );
        } else if (appOpen != null && context.mounted) {
          if (CoreAds.canAttemptShow(appOpen.placement)) {
            CoreAds.takeLoadedAd(appOpen.placement);
          }
          if (!CoreAds.canShow(appOpen.placement)) {
            if (!_backingOff(appOpen.placement)) {
              loadingRoute ??= _openLoadingRoute(context, loading);
            }
            final loaded = await load(appOpen.placement);
            if (loaded.isFailure) fullscreenResult = loaded;
          }
          if (fullscreenResult == null) {
            await reportReady();
            final showing = CoreAds.showAppOpen(
              appOpen.placement,
              onShown: () => onFullscreenShown(loadingRoute),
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
      // Quảng cáo báo hiện mà không phủ màn (adapter lỗi) cũng bỏ native, như
      // base Android: không chồng thêm màn nào lên một lần hiện lỗi.
      if ((skipWhenMissing && fullscreenResult?.isSuccess != true) ||
          _notCovered(fullscreenResult)) {
        return AdScenarioShowResult(
          plan: plan,
          fullscreenResult: fullscreenResult,
          nativeAdShown: false,
        );
      }
      // Có ad vừa hiện: chờ native là 1 lần chờ mới.
      if (fullscreenResult?.isSuccess == true) wait.restart();
      // Chiều của màn nền nếu phải mở từ đây (chỉ có native, inter không
      // hiện được): inter đã hiện thì theo chiều lúc inter tải, còn lại theo
      // chiều đang mở.
      final breakLandscape =
          inter != null && fullscreenResult?.isSuccess == true
          ? interLandscape ?? _isLandscape(context)
          : _isLandscape(context);
      final AdResult<void> nativeResult;
      if (_isLoaded(native.placement)) {
        nativeResult = const AdResult.success(null);
      } else if (wait.isExpired) {
        // Đã chờ hết hạn mà chưa hiện được ad nào: không mở thêm màn loading.
        nativeResult = const AdResult.failure(AdFailure.notReady());
      } else if (!AdsNetwork.instance.isOnline) {
        // Mạng chưa ra internet: không chờ, không mở màn loading. Lượt tải
        // vẫn đi nếu còn đường mạng; ad về thì để cho lần sau.
        nativeResult = await wait.forLoad(startNativeLoad(), native.placement);
      } else if (nativeFailed() || _backingOff(native.placement)) {
        // Native đã tải lỗi, hoặc đang nghỉ sau no-fill (lượt tải trả
        // `backing_off` ngay): không mở màn nền / màn loading chỉ để đóng lại.
        nativeResult = await wait.forLoad(startNativeLoad(), native.placement);
      } else if (loading != null) {
        // Chờ ngay trên màn nền (chưa có thì mở) với màn loading của app: tải
        // xong thì native thay loading trên cùng màn, không gỡ màn này trước
        // rồi mới mở màn khác nên không lộ màn cũ ở giữa.
        openBreak(landscape: breakLandscape);
        breakRoute?.showLoading(loading);
        nativeResult = await wait.forLoad(startNativeLoad(), native.placement);
      } else {
        // App không có màn loading: chờ trên màn cũ (lần chờ có thể không
        // giới hạn). Màn nền đã mở dưới quảng cáo thì gỡ đi, native tới thì
        // mở lại.
        breakRoute?.close();
        breakRoute = null;
        nativeResult = await wait.forLoad(startNativeLoad(), native.placement);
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
      openBreak(landscape: breakLandscape);
      final route = breakRoute;
      // User đã rời màn nền trong lúc chờ (vd Back khi quảng cáo vừa đóng).
      if (route == null || !route.isOpen) {
        return AdScenarioShowResult(
          plan: plan,
          fullscreenResult: fullscreenResult,
          nativeAdShown: false,
        );
      }
      route.showNative(
        AdsFullScreenNative(
          step: native,
          loading: loading,
          textCloseButton: isOnboarding
              ? script.settings.onboardingFullCloseButton.textButton
              : null,
          nextLabel: nextLabel,
          onVisible: () => nativeAdShown = true,
          onClose: route.close,
        ),
      );
      await route.closed;
      route.close();
      onNativeClosed?.call();
      // Chỉ trả kết quả khi native đã gỡ hẳn: AdsNative dọn cache của
      // placement lúc bị huỷ, một khung hình sau khi màn nền đóng. Trả sớm hơn
      // thì lệnh tải trước app gọi ngay sau đó (preloadScenario) thấy ad cũ
      // còn `ready` nên không tải, rồi ad cũ bị dọn: lần sau phải tải từ đầu.
      await route.nativeDisposed;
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
      // Mọi lối ra (native đóng, không có native, lỗi) đều gỡ màn nền, không
      // hiệu ứng, trước khi trả kết quả: màn kế tiếp hiện ngay sau đó.
      breakRoute?.close();
      wait.cancel();
    }
  }

  bool _isLandscape(BuildContext context) =>
      MediaQuery.maybeOrientationOf(context) == Orientation.landscape;

  /// Chiều cần khoá cho native toàn màn; null = không khoá (app không khai
  /// báo chiều, hoặc chiều cần khoá trùng chiều app đã cho phép).
  List<DeviceOrientation>? _orientationLock(bool landscape) {
    final allowed = appOrientations;
    final lock = landscape
        ? const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]
        : const [DeviceOrientation.portraitUp];
    if (allowed == null || setEquals(allowed.toSet(), lock.toSet())) {
      return null;
    }
    return lock;
  }

  bool _userCancelled(AdResult<void>? result) => switch (result) {
    AdFailed<void>(:final failure) =>
      failure.code == const AdFailure.userCancelled().code,
    _ => false,
  };

  /// Chờ [start] tải xong trên màn loading có [prompt] (null = màn không có
  /// nút; chỉ chờ như [_ReadyWait.forLoad]). Dùng cho reward.
  ///
  /// - User bấm nút đóng: trả `user_cancelled`; lượt tải vẫn chạy tiếp.
  /// - Tải lỗi (no fill, lỗi mạng, hết giờ chờ `not_ready`, mất mạng
  ///   `offline`): màn chuyển sang báo lỗi, chờ user bấm Try again (tải lại,
  ///   hạn chờ tính lại từ đầu, [start] nhận số lần đã thử) hoặc đóng
  ///   (`user_cancelled`). Lỗi cấu hình thì trả luôn, không hỏi (thử lại vẫn
  ///   lỗi như cũ).
  Future<AdResult<void>> _loadOnScreen(
    _ReadyWait wait,
    AdPlacement placement,
    Future<AdResult<void>> Function(int attempt) start, {
    AdLoadingPrompt? prompt,
  }) async {
    const cancelled = AdResult<void>.failure(AdFailure.userCancelled());
    for (var attempt = 0; ; attempt++) {
      final loading = wait.forLoad(start(attempt), placement);
      final result = prompt == null
          ? await loading
          : await prompt.raceDismiss(loading, cancelled);
      if (prompt == null ||
          prompt.isDismissed ||
          result is! AdFailed<void> ||
          !_isRetryable(result.failure)) {
        return result;
      }
      if (!await prompt.askRetry()) return cancelled;
      wait.restart();
    }
  }

  /// Lỗi tải mà thử lại có thể khác: không tính user đóng và lỗi cấu hình
  /// (thử lại vẫn lỗi như cũ).
  bool _isRetryable(AdFailure failure) => !const {
    'user_cancelled',
    'consent_denied',
    'test_ad_unit_in_production',
    'missing_native_ad_factory',
  }.contains(failure.code);

  bool _notCovered(AdResult<void>? result) => switch (result) {
    AdFailed<void>(:final failure) =>
      failure.code == const AdFailure.notCovered().code,
    _ => false,
  };

  bool _isLoaded(AdPlacement placement) =>
      CoreAds.getStatus(placement) == AdLoadStatus.ready;

  /// [placement] chưa có ad và chuỗi ID của nó đang nghỉ sau no-fill: tải lúc
  /// này trả ngay `backing_off`, không có gì để chờ.
  bool _backingOff(AdPlacement placement) =>
      !_isLoaded(placement) &&
      CoreAds.loadBackoffRemaining(placement) > Duration.zero;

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

  /// Trang native toàn màn hình của Onboarding gọi lúc quảng cáo chưa dùng
  /// được (đang khởi tạo, hoặc khởi tạo lỗi và đang chờ thử lại): chưa tính là
  /// không có ad. Chờ khởi tạo xong tối đa [_onboardingInitWait] rồi tải, như
  /// `OnboardingAdFragment` của base Android (`SDK_WAIT_MS`); hết giờ vẫn chưa
  /// dùng được thì trả `not_ready` (trang bị bỏ qua). Lần chờ này nằm trong
  /// `readyTimeout` của [showOnboardingAds], màn chờ (`loading`) hiện trong lúc
  /// chờ; mạng chưa ra internet thì luồng không chờ.
  Future<AdResult<void>> _loadOnceInitialized(AdPlacement placement) async {
    if (!isInitialized) {
      final ready = Completer<void>();
      void onChanged() {
        if (isInitialized && !ready.isCompleted) ready.complete();
      }

      addListener(onChanged);
      try {
        await ready.future.timeout(_onboardingInitWait, onTimeout: () {});
      } finally {
        if (!_disposed) removeListener(onChanged);
      }
      if (!isInitialized) return const AdResult.failure(AdFailure.notReady());
    }
    return _startLoad(placement);
  }

  /// Mở màn loading của app trong lúc chờ ad. Không mở khi mạng chưa ra
  /// internet: lượt chờ dừng ngay ([_ReadyWait.forLoad]). [interactive]: màn
  /// có nút đóng và Try again (chỉ reward, như base Android), mở cả khi chưa
  /// có mạng để báo lỗi kèm Try again.
  _FullscreenLoadingRoute? _openLoadingRoute(
    BuildContext context,
    Widget? loading, {
    bool interactive = false,
  }) {
    if (loading == null || !context.mounted) return null;
    if (!interactive && !AdsNetwork.instance.isOnline) return null;
    return _FullscreenLoadingRoute.open(
      context,
      loading,
      interactive: interactive,
    );
  }
}

/// Trang native toàn màn hình của Onboarding chờ quảng cáo khởi tạo xong tối
/// đa bao lâu ([_FullscreenFlow._loadOnceInitialized]), bằng `SDK_WAIT_MS` của
/// base Android.
const _onboardingInitWait = Duration(seconds: 3);

/// Hạn chờ tải ad của 1 luồng toàn màn hình.
///
/// Các lần chờ liên tiếp khi chưa có ad nào hiện dùng chung 1 hạn [timeout]
/// (kể cả chờ song song), tính từ lần chờ đầu tiên: user nhìn màn loading
/// tối đa từng ấy. Có ad hiện rồi thì [restart] để lần chờ sau (native sau
/// inter) có hạn mới. Hết hạn chỉ bỏ lần chờ: lượt tải đang chạy vẫn tiếp tục
/// để dùng cho lần gọi sau. [timeout] null = chờ đến khi tải xong.
///
/// Mọi lần chờ cũng dừng khi mạng chưa ra được internet
/// ([AdsNetwork.isOnline] sai, như `AdWait` của base Android): Wi-Fi không ra
/// internet làm SDK treo tới hết giờ chứ không báo lỗi ngay. Lượt tải vẫn chạy
/// tiếp như khi hết hạn.
///
/// Mỗi lần chờ xong ghi một dòng log debug (như log thời gian chờ Splash /
/// Onboarding của base Android): placement, đã chờ bao lâu, hạn chờ, kết quả
/// và có mạng không. Ví dụ
/// `ads_splash.inter: waited 5003 ms (limit 5000 ms) → timeout · online=true`.
/// Kết quả: `ready` (tải xong), `timeout` (hết hạn), `offline` (mạng chưa ra
/// internet), mã lỗi tải (`no_fill`, `backing_off`, ...), hoặc `stopped`
/// (luồng kết thúc khi còn đang chờ, vd user đóng màn chờ reward).
final class _ReadyWait {
  _ReadyWait(this.timeout, {this.logger = const AdsLogger(enabled: false)})
    : _alwaysExpired = false;

  /// Không chờ lần nào: chỉ dùng ad đã tải xong.
  _ReadyWait.expired()
    : timeout = Duration.zero,
      _alwaysExpired = true,
      logger = const AdsLogger(enabled: false);

  static const _offline = AdResult<void>.failure(
    AdFailure.offline('Stopped waiting: the network cannot reach the internet'),
  );

  final Duration? timeout;
  final bool _alwaysExpired;

  /// Log thời gian chờ (bật theo `AdsConfig.enableDebugLogs`).
  final AdsLogger logger;
  Timer? _timer;
  Completer<void>? _expired;

  /// Listener mạng của các lần chờ chưa xong, gỡ khi xong hoặc [cancel].
  final Set<VoidCallback> _networkListeners = {};

  /// Lần chờ chưa xong: [cancel] ghi log `stopped` cho chúng.
  final Set<VoidCallback> _openWaits = {};

  bool get isExpired => _alwaysExpired || (_expired?.isCompleted ?? false);

  /// Chờ [loading] (lượt tải của [placement]) tới khi tải xong, hết hạn
  /// (`not_ready`) hoặc mạng chưa ra internet (`offline`).
  Future<AdResult<void>> forLoad(
    Future<AdResult<void>> loading,
    AdPlacement placement,
  ) {
    // Đã hết hạn từ lần chờ trước: không chờ, không ghi log.
    if (isExpired) {
      return Future.value(const AdResult.failure(AdFailure.notReady()));
    }
    final network = AdsNetwork.instance;
    if (!network.isOnline) {
      _log(placement, Duration.zero, 'offline');
      return Future.value(_offline);
    }

    final clock = Stopwatch()..start();
    var logged = false;
    void log(String outcome) {
      if (logged) return;
      logged = true;
      _log(placement, clock.elapsed, outcome);
    }

    void stopped() => log('stopped');
    _openWaits.add(stopped);

    final done = Completer<AdResult<void>>();
    void finish(AdResult<void> result, String outcome) {
      if (done.isCompleted) return;
      log(outcome);
      done.complete(result);
    }

    void onNetwork() {
      if (!network.isOnline) finish(_offline, 'offline');
    }

    network.addListener(onNetwork);
    _networkListeners.add(onNetwork);
    loading.then(
      (result) => finish(result, switch (result) {
        AdSuccess<void>() => 'ready',
        AdFailed<void>(:final failure) => failure.code,
      }),
      onError: (Object error, StackTrace stack) {
        if (done.isCompleted) return;
        log('error');
        done.completeError(error, stack);
      },
    );
    final timeout = this.timeout;
    if (timeout != null) {
      final expired = _expired ??= _start(timeout);
      expired.future.then(
        (_) => finish(const AdResult.failure(AdFailure.notReady()), 'timeout'),
      );
    }
    return done.future.whenComplete(() {
      network.removeListener(onNetwork);
      _networkListeners.remove(onNetwork);
      _openWaits.remove(stopped);
    });
  }

  void _log(AdPlacement placement, Duration waited, String outcome) {
    final timeout = this.timeout;
    final limit = timeout == null
        ? 'no limit'
        : 'limit ${timeout.inMilliseconds} ms';
    logger.log(
      '${placement.key}: waited ${waited.inMilliseconds} ms ($limit) '
      '→ $outcome · online=${AdsNetwork.instance.isOnline}',
    );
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

  /// Dừng đồng hồ và thôi nghe mạng khi luồng kết thúc. Lần chờ còn dở (vd
  /// user đóng màn chờ reward) ghi log `stopped`.
  void cancel() {
    _timer?.cancel();
    for (final listener in _networkListeners) {
      AdsNetwork.instance.removeListener(listener);
    }
    _networkListeners.clear();
    for (final stop in _openWaits.toList()) {
      stop();
    }
    _openWaits.clear();
  }
}

/// Giữ route loading cho đến khi SDK báo ad đã hiện hoặc lần show kết thúc.
final class _FullscreenLoadingRoute {
  _FullscreenLoadingRoute._(this.navigator, this.route, this.prompt);

  final NavigatorState navigator;
  final PageRoute<void> route;

  /// Nút đóng và màn báo lỗi tải (Try again); chỉ có ở màn chờ của reward
  /// (`interactive`, như base Android), màn chờ khác là null.
  final AdLoadingPrompt? prompt;
  bool _closed = false;

  static _FullscreenLoadingRoute open(
    BuildContext context,
    Widget loading, {
    bool interactive = false,
  }) {
    // Navigator gốc: app có Navigator lồng nhau (tab, ShellRoute) thì màn vẫn
    // phủ cả khung ngoài (thanh tab, banner), như Activity của base Android.
    final navigator = Navigator.of(context, rootNavigator: true);
    final backgroundColor = Theme.of(context).scaffoldBackgroundColor;
    final prompt = interactive ? AdLoadingPrompt() : null;
    final route = PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) => PopScope(
        canPop: false,
        child: Material(
          color: backgroundColor,
          child: SizedBox.expand(
            child: prompt == null
                ? loading
                : AdLoadingScreen(loading: loading, prompt: prompt),
          ),
        ),
      ),
    );
    final session = _FullscreenLoadingRoute._(navigator, route, prompt);
    // Màn bị gỡ (luồng xong, hoặc app gỡ route): thôi chờ.
    if (prompt != null) unawaited(route.popped.then((_) => prompt.dismiss()));
    navigator.push(route);
    return session;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    if (navigator.mounted && route.isActive) navigator.removeRoute(route);
  }
}

/// Màn nền của native toàn màn (như `NativeBreakActivity` của base Android):
/// mở và đóng không hiệu ứng, khoá chiều màn hình từ lúc mở tới lúc đóng. Lúc
/// đầu chỉ có nền cùng màu native ([FullScreenNativeBackdrop]), rồi
/// [showLoading] khi phải chờ native, [showNative] khi native sẵn sàng.
final class _NativeBreakRoute {
  _NativeBreakRoute._(this.navigator, this.route, this._content, this._restore);

  final NavigatorState navigator;
  final PageRoute<void> route;
  final ValueNotifier<Widget?> _content;

  /// Trả lại chiều màn hình của app; null = không khoá.
  VoidCallback? _restore;

  static _NativeBreakRoute open(
    BuildContext context,
    AdPlacement placement, {
    required List<DeviceOrientation>? lock,
    required List<DeviceOrientation>? restore,
  }) {
    // Navigator gốc, như màn loading ([_FullscreenLoadingRoute.open]).
    final navigator = Navigator.of(context, rootNavigator: true);
    final content = ValueNotifier<Widget?>(null);
    final route = PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, animation, secondaryAnimation) => Scaffold(
        body: ValueListenableBuilder<Widget?>(
          valueListenable: content,
          builder: (context, child, _) =>
              child ?? FullScreenNativeBackdrop(placement: placement),
        ),
      ),
    );
    // Không chờ kênh nền tảng trả lời: lệnh khoá và lệnh trả lại đi cùng một
    // kênh nên vẫn đúng thứ tự, còn màn nền mở ngay.
    VoidCallback? restoreOrientation;
    if (lock != null && restore != null) {
      unawaited(SystemChrome.setPreferredOrientations(lock));
      restoreOrientation = () =>
          unawaited(SystemChrome.setPreferredOrientations(restore));
    }
    navigator.push(route);
    return _NativeBreakRoute._(navigator, route, content, restoreOrientation);
  }

  /// Xong khi màn nền đóng: user đóng native, Back, hoặc [close].
  Future<void> get closed => route.popped;

  /// Màn nền còn trên navigator.
  bool get isOpen => route.isActive;

  /// Chờ native trên nền màu của màn loading của app, Back không đóng được
  /// (như màn loading riêng trước đây).
  void showLoading(Widget loading) {
    _content.value = PopScope(
      canPop: false,
      child: Builder(
        builder: (context) => Material(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: SizedBox.expand(child: loading),
        ),
      ),
    );
  }

  Completer<void>? _nativeDisposed;
  bool _nativeMounted = false;

  void showNative(Widget native) {
    final disposed = _nativeDisposed = Completer<void>();
    _content.value = _DisposeSignal(
      onMount: () => _nativeMounted = true,
      onDispose: () {
        if (!disposed.isCompleted) disposed.complete();
      },
      child: native,
    );
  }

  /// Xong khi widget native đã gắn bị huỷ hẳn, ngay sau khi các widget con
  /// (AdsNative) bị huỷ. Native chưa từng được dựng thì xong ngay.
  Future<void> get nativeDisposed {
    final disposed = _nativeDisposed;
    if (disposed == null || !_nativeMounted) return Future.value();
    return disposed.future;
  }

  /// Gỡ màn nền không hiệu ứng và trả lại chiều màn hình; gọi nhiều lần được.
  void close() {
    if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    _restore?.call();
    _restore = null;
  }
}

/// Báo lúc [child] được dựng và lúc bị huỷ. Widget con bị huỷ trước cha, nên
/// [onDispose] chạy sau khi các widget con đã dọn xong.
class _DisposeSignal extends StatefulWidget {
  const _DisposeSignal({
    required this.onMount,
    required this.onDispose,
    required this.child,
  });

  final VoidCallback onMount;
  final VoidCallback onDispose;
  final Widget child;

  @override
  State<_DisposeSignal> createState() => _DisposeSignalState();
}

class _DisposeSignalState extends State<_DisposeSignal> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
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

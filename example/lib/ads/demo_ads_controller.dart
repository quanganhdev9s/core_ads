import 'dart:async';

import 'package:core_ads/core_ads.dart';
import 'package:flutter/material.dart';

import '../app/example_navigator.dart';
import '../pages/scripted/welcome_back_screen.dart';
import 'demo_ad_config.dart';
import 'demo_adjust.dart';
import 'demo_audience_timeline.dart';
import 'scripted_demo_ads.dart';
import 'demo_ad_keys.dart';

/// Quản lý ads ở tầng ứng dụng để các màn hình không phải tự khởi tạo CoreAds.
/// Khi tích hợp thật, thay nguồn JSON trong [ScriptedDemoAds] bằng Remote Config.
class DemoAdsController extends ChangeNotifier {
  /// Đăng ký nhận sự kiện tải quảng cáo ngay khi controller được tạo.
  DemoAdsController() {
    CoreAds.addLoadListener(_onAdLoad);
    // Adjust đã khởi tạo trong main(): nhận các attribution về từ giờ; bản về
    // trước đó được chuyển khi tạo controller (initialize).
    DemoAdjust.listen(_onAdjustNetwork);
    // Soi lifecycle khi quảng cáo toàn màn phủ lên app (FullscreenCoverWatch
    // coi app rời `resumed` là đã phủ).
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        debugPrint(
          'CORE_ADS_TRACE ${DateTime.now().toIso8601String()} '
          'lifecycle ${state.name}',
        );
      },
    );
  }

  late final AppLifecycleListener _lifecycle;

  /// Luồng nhận diện user hiện ở Overview.
  DemoAudienceTimeline get timeline => DemoAudienceTimeline.instance;

  AdScenarioController? _ads;
  bool _disposed = false;
  bool _premium = false;
  AdScriptScenario? _lastScenario;
  bool isInitializing = false;
  bool isBusy = false;
  String? error;
  int rewardCount = 0;
  final List<String> events = [];

  /// Controller của package sau khi [initialize] thành công.
  AdScenarioController get ads => _ads!;

  /// Truy cập kế hoạch quảng cáo đã giải từ JSON cho từng placement.
  AdScenarioCoordinator get scenarios => ads.coordinator;

  /// Cho biết đã có cấu hình ads sẵn sàng để các màn hình sử dụng.
  bool get isReady => _ads != null && !isInitializing;

  /// User từ quảng cáo theo package (Install Referrer / attribution); null là
  /// chưa biết.
  bool? get isMarketingUser => _ads?.audience.isMarketingUser;

  /// Máy test theo `native_check` của package; null là chưa kiểm tra.
  bool? get isTestAdDevice => _ads?.audience.isTestAdDevice;

  /// Premium giả lập của example.
  bool get isPremium => _premium;

  /// Nạp config, khởi tạo lại CoreAds và đặt lại log/bộ đếm test.
  Future<void> initialize() async {
    if (isInitializing || isBusy) return;
    isInitializing = true;
    error = null;
    rewardCount = 0;
    events.clear();
    final previous = _ads;
    if (previous != null) timeline.app('— tải lại cấu hình —');
    _ads = null;
    _notify();
    previous
      ?..removeListener(_onAdsChanged)
      ..dispose();

    AdScenarioController? loaded;
    try {
      loaded = ScriptedDemoAds.loadConfig(isPremium: _premium);
      final profile = loaded.script.profile;
      timeline.app(
        'tạo AdScenarioController: ads_profile=${profile.value}, '
        'adjustEnabled=${DemoAdjust.enabled}, Premium=$_premium '
        '(package bắt đầu đọc bản lưu + Install Referrer)',
      );
      await loaded.audience.loadStored();
      timeline.package(
        'đọc bản lưu: nguồn user=${_text(loaded.audience.isMarketingUser)}, '
        'máy test=${_text(loaded.audience.isTestAdDevice)}',
      );
      // Controller mới: chuyển attribution Adjust đã giữ (nếu có).
      if (DemoAdjust.network case final network?) {
        timeline.app(
          'chuyển attribution đã giữ "$network" → onAdjustAttribution',
        );
        loaded.onAdjustAttribution(network);
      }
      // Như Splash của app thật: lần cài đầu chờ nguồn user (tối đa 2 giây)
      // trước khi chọn bộ quảng cáo; lần sau đã có kết quả lưu nên ~0.
      timeline.app(
        'Splash: awaitAudience() — chờ Install Referrer'
        '${profile.needsAttribution && DemoAdjust.enabled ? ', rồi attribution Adjust nếu chưa có' : ''}'
        ' (tối đa 2 s)',
      );
      final waited = await loaded.awaitAudience();
      log(
        'audience after ${waited.inMilliseconds} ms: '
        'marketing=${loaded.audience.isMarketingUser}, '
        'testDevice=${loaded.audience.isTestAdDevice}',
      );
      if (_disposed) {
        loaded.dispose();
        return;
      }
      // initialize() chọn bộ theo kết quả hiện có rồi mới khởi tạo SDK.
      final chosen = profile.scenarioFor(
        isPremium: _premium,
        isMarketingUser: loaded.audience.isMarketingUser,
        isTestAdDevice: loaded.audience.isTestAdDevice,
      );
      timeline.app(
        'initialize(): chọn bộ (ads_profile=${profile.value}, '
        'Premium=$_premium, nguồn user=${_text(loaded.audience.isMarketingUser)}, '
        'máy test=${_text(loaded.audience.isTestAdDevice)} → ${chosen.name}), '
        'rồi xin UMP + khởi tạo SDK',
      );
      final result = await loaded.initialize();
      if (_disposed) {
        loaded.dispose();
        return;
      }
      timeline.package(
        'initialize() xong, bộ đang chạy: ${loaded.script.scenario.name}'
        '${profile.checksTestDevice ? '' : '; native_check không chạy (chỉ khi ads_profile = 3)'}',
      );
      if (result case AdFailed<void>(failure: final failure)) {
        loaded.dispose();
        error = 'Initialize: ${failure.code} — ${failure.message}';
        return;
      }
      // Quảng cáo khi quay lại app; màn Welcome Back là UI của app. Màn chờ
      // tải ad dùng mặc định của package (AdLoadingView).
      loaded.startResumeAds(
        navigatorKey: exampleNavigatorKey,
        welcomeBack: (context, request) =>
            DemoWelcomeBackScreen(ads: this, request: request),
      );
      _ads = loaded;
      _lastScenario = loaded.script.scenario;
      loaded.addListener(_onAdsChanged);
      log(
        'Loaded config ${ads.script.configVersion}: '
        '${ads.script.placements.length} placements',
      );
    } catch (exception) {
      loaded?.dispose();
      error = 'Script error: $exception';
    } finally {
      isInitializing = false;
      _notify();
    }
  }

  /// Package tự chọn bộ quảng cáo; đổi bộ (attribution về, kết quả
  /// `native_check`, Premium) thì ghi log và vẽ lại.
  void _onAdsChanged() {
    final scenario = _ads?.script.scenario;
    if (scenario != _lastScenario) {
      _lastScenario = scenario;
      log('scenario → ${scenario?.name}');
      timeline.package(
        'kết quả đổi → đổi bộ sang ${scenario?.name} '
        '(nguồn user=${_text(_ads?.audience.isMarketingUser)}, '
        'máy test=${_text(_ads?.audience.isTestAdDevice)}; khởi tạo lại CoreAds)',
      );
    }
    _notify();
  }

  /// Attribution thật của Adjust ([DemoAdjust], khi chạy có token).
  void _onAdjustNetwork(String? network) {
    log('adjust attribution: $network');
    final ads = _ads;
    timeline.app(
      ads == null
          ? 'Adjust trả attribution "$network" (chưa có controller, giữ lại)'
          : 'Adjust trả attribution "$network" → onAdjustAttribution',
    );
    ads?.onAdjustAttribution(network);
  }

  /// Giả lập attribution của Adjust về (chạy không có token Adjust, hoặc để
  /// thử đổi bộ). Kết quả được package lưu cho lần mở sau như thật: xoá dữ
  /// liệu app để về lại như cài mới.
  void simulateAttribution({required bool marketing}) {
    if (!isReady) return;
    final network = marketing ? 'Demo Paid Network' : 'Organic';
    timeline.app('giả lập attribution "$network" → onAdjustAttribution');
    ads.onAdjustAttribution(network);
  }

  /// Giả lập kết quả `native_check` (headline "Test Ad" là máy test). Chạy
  /// thật: `--dart-define=DEMO_ADS_PROFILE=3`.
  void simulateTestAdDevice(bool value) {
    if (!isReady) return;
    final headline = value ? 'Test Ad : demo' : 'Demo ad';
    timeline.app('giả lập headline native_check "$headline"');
    ads.audience.onCheckNativeHeadline(headline);
  }

  /// Mua / hết Premium giả lập; package tắt / bật quảng cáo ngay trong phiên.
  Future<void> setPremium(bool value) async {
    _premium = value;
    if (!isReady) return;
    timeline.app('setPremium($value)');
    final result = await ads.setPremium(value);
    log('premium=$value → ${ads.script.scenario.name}: ${_resultText(result)}');
  }

  /// Áp dụng lại config mà vẫn giữ bộ đếm gọi inter của phiên hiện tại.
  /// Chỉ gọi khi đang ở Overview, nơi không có ad slot đang hiển thị.
  Future<void> applyConfigLive() async {
    if (!isReady || isBusy) return;
    isBusy = true;
    _notify();
    try {
      final result = await ads.applyRemoteJson(demoAdConfigSource);
      if (result.isFailure) {
        log('Apply config: ${_resultText(result)}');
        return;
      }
      log('Applied config without resetting inter call counts');
    } catch (exception) {
      log('Apply config: $exception');
    } finally {
      isBusy = false;
      _notify();
    }
  }

  /// Chạy kịch bản fullscreen của [key], bao gồm inter/app open và native tiếp theo.
  /// [onComplete] chạy sau khi kịch bản kết thúc, kể cả khi ad bị bỏ qua hoặc
  /// không hiện được; màn hình dùng callback này để tiếp tục điều hướng.
  Future<void> showFullscreenAds(
    BuildContext context,
    String key, {
    VoidCallback? onComplete,
    bool preloadNextAd = true,
  }) async {
    if (!isReady || isBusy) return;
    isBusy = true;
    _notify();
    try {
      final plan =
          ads.isSplashFallbackPending &&
              ads.script.settings.splashFallback.contains(key)
          ? ads.coordinator.resolveSplashFallback(key)
          : ads.resolve(key);
      if (plan.steps.isNotEmpty && ads.isSplashFallbackPending) {
        log('$key: splash fallback pending');
      }
      log('$key → ${plan.steps.map((step) => step.branch).join(' → ')}');
      // Màn chờ tải ad: mặc định của package (AdLoadingView).
      final result = await ads.showFullscreenAds(
        context,
        key,
        preloadNextAd: preloadNextAd,
        onBeforeInterstitialShow: (placement) =>
            _showInterstitialToast(context, placement.key),
      );
      if (result.fullscreenResult != null) {
        log('show $key: ${_resultText(result.fullscreenResult!)}');
      }
      log('native shown: ${result.nativeAdShown}');
      if (context.mounted) onComplete?.call();
    } catch (exception) {
      log('$key: $exception');
    } finally {
      isBusy = false;
      _notify();
    }
  }

  /// Chạy luồng quay lại app ngay (không cần đưa app xuống nền): `on_resume`
  /// kiểu inter mở màn Welcome Back (mặc định khi `custom_ui: false`).
  Future<void> showResumeNow() async {
    if (!isReady) return;
    final result = await ads.showResumeAds();
    log(
      'on_resume: ${result == null ? 'nothing to show' : 'ad shown ${result.adShown}'}',
    );
  }

  /// Mở màn Welcome Back mặc định của package. Màn này chỉ có ở bộ FULL
  /// (Marketing user, không Premium): `on_resume` inter_then_native,
  /// `custom_ui: false`; chưa ở bộ đó thì chuyển sang trước.
  Future<void> showWelcomeBackNow() async {
    if (isMarketingUser != true) simulateAttribution(marketing: true);
    if (isPremium || ads.script.scenario != AdScriptScenario.full) {
      // Chờ package đổi xong bộ (đổi bộ do attribution chạy nền).
      await setPremium(false);
    }
    await showResumeNow();
  }

  /// Tải sẵn native toàn màn của trang Onboarding đầu tiên trong `pages`, gọi
  /// lúc vào Onboarding. Các trang sau package tự tải sẵn sau mỗi lần
  /// [showOnboardingAds].
  void preloadOnboardingAds() {
    if (!isReady) return;
    unawaited(ads.preloadNative(DemoAdKeys.nativeFullOnboarding));
  }

  /// Trang native toàn màn hình sau trang Onboarding [page] (đếm từ 1); package
  /// chỉ mở khi [page] nằm trong `pages`.
  Future<void> showOnboardingAds(BuildContext context, int page) async {
    if (!isReady || isBusy) return;
    isBusy = true;
    _notify();
    try {
      final result = await ads.showOnboardingAds(
        context,
        DemoAdKeys.nativeFullOnboarding,
        page: page,
        // Màn chờ native: mặc định của package (AdLoadingView).
      );
      log('onboarding page $page → native shown: ${result.nativeAdShown}');
    } catch (exception) {
      log('onboarding: $exception');
    } finally {
      isBusy = false;
      _notify();
    }
  }

  /// Quảng cáo Splash. `splash_timeout_ms` do app xử lý: ở đây truyền làm
  /// `readyTimeout`, hết giờ thì vào app luôn. Không hiện được ad thì package
  /// tự đánh dấu để bù ở `splash_fallback`.
  Future<void> showSplash(
    BuildContext context, {
    VoidCallback? onComplete,
  }) async {
    if (!isReady || isBusy) return;
    isBusy = true;
    _notify();
    final clock = Stopwatch()..start();
    try {
      final result = await ads.showSplashAds(
        context,
        DemoAdKeys.adsSplash,
        loading: const AdLoadingView(),
        readyTimeout: ads.script.settings.splashTimeout,
      );
      // Như log `AdsSplash` của base Android: Splash chuyển màn sau bao lâu,
      // ad nào đã hiện, có mạng không.
      log(
        'splash: moved on after ${clock.elapsedMilliseconds} ms · '
        'ad: ${_shownAds(result)} · online=${CoreAds.isOnline}'
        '${ads.isSplashFallbackPending ? ' → splash_fallback pending' : ''}',
      );
      if (context.mounted) onComplete?.call();
    } catch (exception) {
      log('ads_splash: $exception');
    } finally {
      isBusy = false;
      _notify();
    }
  }

  /// Các ad user đã thấy trong một luồng toàn màn (cho log).
  static String _shownAds(AdScenarioShowResult result) {
    final shown = [
      if (result.fullscreenResult?.isSuccess == true)
        result.plan.interstitial != null ? 'inter' : 'app_open',
      if (result.nativeAdShown) 'native',
    ];
    return shown.isEmpty ? 'none' : shown.join(' + ');
  }

  /// Hiện reward / reward_inter qua `showRewardAds`: chưa có ad sẵn thì
  /// package tải và phủ màn chờ (tối đa 15 giây), đếm khi nhận thưởng.
  Future<void> showReward(BuildContext context, String key) async {
    if (!isReady || isBusy) return;
    isBusy = true;
    _notify();
    try {
      final result = await ads.showRewardAds(
        context,
        key,
        onRewardEarned: () {
          rewardCount++;
          log('$key: reward earned');
        },
      );
      final failure = result.failure;
      log(
        '$key: ${result.status.name}'
        '${failure == null ? '' : ' (${failure.code})'}',
      );
    } catch (exception) {
      log('$key: $exception');
    } finally {
      isBusy = false;
      _notify();
    }
  }

  /// Mở riêng một bước native dạng toàn màn hình từ Native Catalog.
  /// Route đóng qua callback của AdsFullScreenNative và ghi lại sự kiện hiển thị.
  Future<void> openNativeStep(BuildContext context, AdScenarioStep step) async {
    if (isBusy) return;
    isBusy = true;
    _notify();
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (routeContext) => Scaffold(
            body: AdsFullScreenNative(
              step: step,
              onClose: () => Navigator.of(routeContext).pop(),
              onVisible: () => log('${step.placement.key}: visible'),
              onFailed: (failure) =>
                  log('${step.placement.key}: ${failure.code}'),
            ),
          ),
        ),
      );
    } finally {
      isBusy = false;
      _notify();
    }
  }

  /// Mở lại form "Privacy options" của UMP (AdMob bắt buộc app có lối vào
  /// này khi có thông báo GDPR), ghi kết quả vào log.
  Future<void> showPrivacyOptions() async {
    final required = await CoreAds.isPrivacyOptionsRequired();
    log('privacy options required: $required');
    if (!required) return;
    final result = await CoreAds.showPrivacyOptionsForm();
    log('privacy options form: ${result.isSuccess ? 'closed' : 'failed'}');
  }

  /// Thêm một sự kiện mới vào đầu danh sách và chỉ giữ 40 sự kiện gần nhất.
  void log(String message) {
    if (_disposed) return;
    events.insert(0, message);
    if (events.length > 40) events.removeLast();
    _notify();
  }

  /// Cập nhật UI nếu controller chưa bị giải phóng.
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Chuyển sự kiện tải của CoreAds thành dòng log dễ đọc trong example.
  void _onAdLoad(AdsLoadEvent event) {
    log('${event.placement.key}: ${event.status.name}');
    if (event.placement.key == AdScenarioCoordinator.nativeCheckPlacementKey) {
      timeline.package(switch (event.status) {
        AdLoadStatus.loading => 'native_check: tải 1 native để kiểm tra máy',
        AdLoadStatus.ready => 'native_check: tải xong, đọc headline',
        AdLoadStatus.failed => 'native_check: tải lỗi, giữ kết quả cũ',
        AdLoadStatus.idle => 'native_check: ad đã được dùng lại',
      });
    }
  }

  static String _text(bool? value) => value?.toString() ?? 'unknown';

  /// Rút gọn kết quả quảng cáo thành success hoặc mã lỗi để ghi log.
  String _resultText(AdResult<void> result) => switch (result) {
    AdSuccess<void>() => 'success',
    AdFailed<void>(failure: final failure) => failure.code,
  };

  /// Hiện tên placement mà không trì hoãn lệnh show inter.
  /// Callback này không chạy nếu inter bị bỏ qua bởi nhịp `step` hoặc tải thất bại.
  Future<void> _showInterstitialToast(
    BuildContext context,
    String placementKey,
  ) {
    if (!context.mounted) return Future<void>.value();
    final entry = OverlayEntry(
      builder: (context) => Positioned(
        left: 24,
        right: 24,
        bottom: 72,
        child: IgnorePointer(
          child: Center(
            child: Material(
              color: const Color(0xE6111827),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Text(
                  'INTER · $placementKey',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(entry);
    Timer(const Duration(seconds: 4), () {
      entry.remove();
      entry.dispose();
    });
    return Future<void>.value();
  }

  /// Hủy listener, controller của package và tài nguyên CoreAds khi thoát app.
  @override
  void dispose() {
    _disposed = true;
    DemoAdjust.listen(null);
    _lifecycle.dispose();
    CoreAds.removeLoadListener(_onAdLoad);
    _ads
      ?..removeListener(_onAdsChanged)
      ..dispose();
    unawaited(CoreAds.dispose());
    super.dispose();
  }
}

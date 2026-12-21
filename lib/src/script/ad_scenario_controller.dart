import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart'
    show AppState, AppStateEventNotifier;

import '../ads/native/ads_full_screen_native.dart';
import '../ads/native/full_screen_native_backdrop.dart';
import '../ads/native/native_ad_type.dart';
import '../widgets/ad_loading_screen.dart';
import '../widgets/ad_loading_view.dart';
import '../widgets/ad_welcome_back_screen.dart';
import '../app_ads.dart';
import '../core/config/ad_placement.dart';
import '../core/config/ads_config.dart';
import '../core/config/ad_unit_ids.dart';
import '../core/enums/ad_type.dart';
import '../core/enums/ad_load_status.dart';
import '../core/fullscreen/fullscreen_ad_cooldown_config.dart';
import '../core/init/ads_init_retry.dart';
import '../core/l10n/ad_strings.dart';
import '../core/network/ads_network.dart';
import '../core/results/ad_failure.dart';
import '../core/results/ad_result.dart';
import 'ad_config_enums.dart';
import 'ad_scenario_coordinator.dart';
import 'ad_script.dart';
import 'ad_script_diagnostics.dart';

part 'ad_scenario_controller_fullscreen.dart';
part 'ad_scenario_controller_resume.dart';
part 'ad_scenario_controller_reward.dart';

/// App tạo [AdsConfig] từ danh sách ID mà script đang chọn.
typedef ScenarioAdsConfigBuilder = AdsConfig Function(AdUnitIds ids);

/// Hàm khởi tạo CoreAds; có thể thay bằng bản giả trong test.
typedef ScenarioAdsInitializer =
    Future<AdResult<void>> Function(AdsConfig config);

/// Giữ script đang chạy và thông báo cho các ad slot khi cấu hình đổi.
///
/// App tự fetch Remote Config rồi gọi [applyRemoteJson] ở thời điểm an toàn.
/// Khi ID thay đổi, việc khởi tạo lại CoreAds có thể giải phóng ad đang hiện.
///
/// Package không đóng gói cấu hình mặc định nào. [initialScript] là cấu hình
/// app tự có sẵn (vd bản Remote Config lần trước app tự lưu); bỏ trống thì
/// chưa có cấu hình ([AdScript.empty]): không placement nào, không quảng
/// cáo, cho tới khi app gọi [applyRemoteJson] với JSON thật.
final class AdScenarioController extends ChangeNotifier {
  AdScenarioController({
    AdScript? initialScript,
    required this.resolveAdUnitIds,
    required this.buildAdsConfig,
    String? bannerNativeFactoryId,
    String? expandedCollapseFactoryId,
    String? collapsedNativeFactoryId,
    ScenarioAdsInitializer? initializeAds,
    this.useTestIds = false,
    this.appOrientations = const [DeviceOrientation.portraitUp],
    @visibleForTesting this._connectivityChanges,
  }) : bannerNativeFactoryId =
           bannerNativeFactoryId ??
           NativeAdFactoryDefaults.bannerNative.factoryId,
       expandedCollapseFactoryId =
           expandedCollapseFactoryId ??
           NativeAdFactoryDefaults.expandedCollapse.factoryId,
       collapsedNativeFactoryId =
           collapsedNativeFactoryId ??
           NativeAdFactoryDefaults.collapsedCollapse.factoryId,
       _initializeAds = initializeAds ?? CoreAds.initialize {
    _coordinator = _makeCoordinator(
      initialScript ?? AdScript.empty(useTestIds: useTestIds),
    );
  }

  final AdUnitIdResolver resolveAdUnitIds;
  final ScenarioAdsConfigBuilder buildAdsConfig;
  final String bannerNativeFactoryId;
  final String expandedCollapseFactoryId;
  final String collapsedNativeFactoryId;
  final ScenarioAdsInitializer _initializeAds;
  final bool useTestIds;

  /// Các chiều màn hình app cho phép (giá trị app truyền cho
  /// `SystemChrome.setPreferredOrientations`). Native toàn màn khoá theo chiều
  /// của quảng cáo (chiều lúc inter được tải; chỉ có native thì chiều đang
  /// mở) rồi trả lại giá trị này khi đóng. Mặc định chỉ dọc, như mọi màn của
  /// base Android. App xoay được thì truyền đúng danh sách của app; `null` =
  /// package không đụng tới chiều màn hình.
  final List<DeviceOrientation>? appOrientations;
  final Stream<List<ConnectivityResult>> Function()? _connectivityChanges;

  // Khởi tạo lỗi thì thử lại: xem [AdsConfig.retryInitOnNetworkRestore].
  AdsInitRetry? _initRetry;
  bool _disposed = false;
  final AdInterstitialCallCounter _callCounter = AdInterstitialCallCounter();
  bool _splashFallbackPending = false;
  bool _flowActive = false;

  // Đổi bộ quảng cáo chờ luồng toàn màn hình kết thúc.
  AdScriptScenario? _pendingScenario;
  Completer<AdResult<void>>? _pendingSwitch;

  // Resume: xem [startResumeAds].
  StreamSubscription<AppState>? _appStateSubscription;
  bool _startedAppStateEvents = false;
  bool _wentToBackground = false;
  bool _skipNextResume = false;
  bool _welcomeBackOpen = false;
  Duration _resumeReadyTimeout = defaultResumeReadyTimeout;
  GlobalKey<NavigatorState>? _resumeNavigatorKey;
  AdWelcomeBackBuilder? _welcomeBack;
  AdWelcomeBackStyle _welcomeBackStyle = const AdWelcomeBackStyle();
  Widget? _resumeLoading;

  /// Resume chờ tải ad tối đa từng này (mặc định của [startResumeAds]).
  static const defaultResumeReadyTimeout = Duration(seconds: 5);

  /// Luồng toàn màn chờ tải ad tối đa từng này (mặc định của
  /// [showFullscreenAds] và [showOnboardingAds]).
  static const defaultFullscreenReadyTimeout = Duration(seconds: 5);

  /// Reward chờ tải ad tối đa từng này (mặc định của [showRewardAds]), như
  /// `REWARD_WAIT_MS` của base Android.
  static const defaultRewardReadyTimeout = Duration(seconds: 15);

  late AdScenarioCoordinator _coordinator;
  bool _initialized = false;
  bool _busy = false;
  int _revision = 0;
  AdFailure? lastError;

  AdScript get script => _coordinator.script;
  AdScenarioCoordinator get coordinator => _coordinator;
  bool get isInitialized => _initialized;

  /// Tăng sau mỗi lần khởi tạo/cập nhật thành công để widget dựng lại.
  int get revision => _revision;

  /// Plan của placement [key]; [template] chọn template theo màn trong
  /// `templates` của placement (theo tên hoặc `desc`).
  AdScenarioPlan resolve(String key, {String? template}) =>
      _coordinator.resolve(key, template: template);

  /// Có luồng quảng cáo toàn màn hình nào đang chạy không.
  bool get isFullscreenFlowActive => _flowActive;

  /// Tải tất cả bước được bật của [key] theo config hiện tại.
  /// Kết quả rỗng nếu key tắt/thiếu hoặc không có bước cần tải.
  /// Không tăng bộ đếm `step` của inter.
  Future<Map<AdPlacement, AdResult<void>>> preloadScenario(
    String key, {
    String? template,
  }) => _coordinator.preload(key, template: template);

  /// Chỉ tải các native placement được bật của [key].
  /// Ví dụ `inter_main` dạng inter_then_native tải native mà không tải inter.
  Future<Map<AdPlacement, AdResult<void>>> preloadNative(
    String key, {
    String? template,
  }) => _coordinator.preload(key, onlyType: AdType.native, template: template);

  /// Gọi khi màn Splash không hiện được quảng cáo (hết `splash_timeout_ms`
  /// hoặc không tải được). Lần đầu app gọi [showFullscreenAds] với 1
  /// placement trong `settings.splash_fallback` (placement đầu tiên user đi
  /// qua), package hiện bù 1 lượt thay cho luồng thường của placement đó, như
  /// base Android:
  /// - theo `ad_type` của placement (inter / inter rồi native / native toàn
  ///   màn); placement đang tắt thì 1 Interstitial thường;
  /// - bỏ qua `step` và khoảng nghỉ giữa các quảng cáo toàn màn (lần bù vẫn
  ///   được ghi mốc cho các lần sau).
  ///
  /// Bù tối đa 1 lần. [preload]: user sắp đi luồng Language / Onboarding lần
  /// đầu, tải sẵn quảng cáo bù của placement đầu danh sách. User cũ vào thẳng
  /// màn chính thì để false: không chắc họ đi qua placement nào.
  void markSplashAdMissed({bool preload = false}) {
    final keys = script.settings.splashFallback;
    _splashFallbackPending = keys.isNotEmpty;
    if (!preload || keys.isEmpty) return;
    for (final step in _coordinator.resolveSplashFallback(keys.first).steps) {
      unawaited(_startLoad(step.placement));
    }
  }

  /// Còn chờ hiện bù cho Splash hay không.
  bool get isSplashFallbackPending => _splashFallbackPending;

  /// Hiện quảng cáo toàn màn hình của placement [key] theo `ad_type`:
  /// inter / app-open, rồi route native toàn màn hình nếu plan có.
  ///
  /// Thứ tự kiểm trước khi hiện, lần nào bị chặn thì bỏ qua **cả luồng**:
  /// 1. `step` (placement type inter): chưa tới nhịp → `step_count_skipped`.
  ///    Lần tới nhịp mà ad không hiện (bị chặn, không tải được) thì không
  ///    tính, lần gọi sau thử lại.
  /// 2. Khoảng cách → `fullscreen_gap_active`:
  ///    - luồng kiểu Inter (`inter`, `native_as_inter`, `inter_then_native`),
  ///      kể cả của placement `type: resume`: `inter_gap_ms` và
  ///      `open_inter_gap_ms`;
  ///    - `aoa`: `open_gap_ms` và `open_inter_gap_ms`;
  ///    - placement trong `inter_gap_ignore` (bất kể ad type, kể cả `aoa` và
  ///      resume): không bị chặn và không làm mốc cho placement khác.
  /// 3. `inter_then_native` + `fallback: skip`: tải cả 2 trước, thiếu 1 thì
  ///    bỏ cả luồng (`fallback_skipped`). `show_available` hiện cái tải được.
  ///
  /// Native toàn màn hình chỉ mở khi đã tải được, và được tính như ad thay
  /// cho nó (Inter, hoặc App Open với resume). Mọi khoảng cách tính từ lúc ad
  /// đóng. Placement `type: onboarding` dùng [showOnboardingAds].
  /// [onBeforeInterstitialShow] chạy ngay trước lệnh show inter thực tế.
  /// [loading] do app cung cấp, phủ toàn màn hình khi phải đợi tải ad; cũng
  /// được dùng trong route native toàn màn hình khi native tải lại.
  /// [preloadNextAd] tải trước native tiếp theo khi inter/app-open bắt đầu show.
  /// [skipInterstitial] chỉ bỏ bước inter; native tiếp theo vẫn được hiển thị.
  /// [readyTimeout]: ad chưa tải sẵn thì hàm chờ tối đa từng này rồi trả về
  /// (bỏ qua ad đó); ad vẫn tải tiếp ở nền để dùng cho lần gọi sau. Các lần
  /// chờ liên tiếp khi chưa có ad nào hiện (vd inter lỗi rồi chờ native) dùng
  /// chung hạn này; native sau 1 inter đã hiện được chờ hạn mới. Mặc định
  /// [defaultFullscreenReadyTimeout] (5 giây); [Duration.zero] = chờ đến khi
  /// tải xong hoặc lỗi.
  /// [onAdReady] chạy 1 lần, ngay trước ad đầu tiên được hiện.
  Future<AdScenarioShowResult> showFullscreenAds(
    BuildContext context,
    String key, {
    Widget? loading,
    bool preloadNextAd = true,
    bool skipInterstitial = false,
    Future<void> Function(AdPlacement placement)? onBeforeInterstitialShow,
    Future<void> Function()? onAdReady,
    Duration readyTimeout = defaultFullscreenReadyTimeout,
  }) {
    if (script[key]?.configType == AdConfigType.onboarding) {
      throw ArgumentError.value(
        key,
        'key',
        'Onboarding placements are shown with showOnboardingAds',
      );
    }
    return _showFullscreenAds(
      context,
      key,
      onboardingPage: null,
      loading: loading,
      preloadNextAd: preloadNextAd,
      skipInterstitial: skipInterstitial,
      onBeforeInterstitialShow: onBeforeInterstitialShow,
      onAdReady: onAdReady,
      loadTimeout: readyTimeout,
    );
  }

  /// Trang native toàn màn hình giữa các trang Onboarding (placement
  /// `type: onboarding`).
  ///
  /// Gọi sau mỗi trang Onboarding trừ trang cuối, với [page] là số trang vừa
  /// xong (đếm từ 1). Base không tự đếm trang: native mở khi [page] nằm trong
  /// `pages`, kể cả khi user vuốt lùi rồi đi qua trang đó lần nữa. Nút rời
  /// trang theo `settings.onboarding_full_close_button`; nút dạng chữ thì chữ
  /// là [nextLabel] (null = "Next" có sẵn của package theo ngôn ngữ app).
  /// [loading], [readyTimeout], [onAdReady] như [showFullscreenAds].
  ///
  /// Tải sẵn: native của trang đầu trong `pages` do app gọi
  /// ([preloadNative] lúc vào Onboarding). Từ đó package tự lo: gọi xong ở
  /// một trang trong `pages` (native đã hiện và gỡ hẳn, hoặc không hiện được)
  /// mà `pages` còn trang sau thì tải sẵn native cho trang đó, nếu placement
  /// đang bật.
  Future<AdScenarioShowResult> showOnboardingAds(
    BuildContext context,
    String key, {
    required int page,
    Widget? loading,
    AdTextBuilder? nextLabel,
    Future<void> Function()? onAdReady,
    Duration readyTimeout = defaultFullscreenReadyTimeout,
  }) {
    final type = script[key]?.configType;
    if (type != null && type != AdConfigType.onboarding) {
      throw ArgumentError.value(
        key,
        'key',
        'showOnboardingAds needs a placement with type: onboarding',
      );
    }
    return _showFullscreenAds(
      context,
      key,
      onboardingPage: page,
      loading: loading,
      nextLabel: nextLabel,
      preloadNextAd: true,
      skipInterstitial: false,
      onBeforeInterstitialShow: null,
      onAdReady: onAdReady,
      loadTimeout: readyTimeout,
    ).then((result) {
      // Luồng chỉ trả kết quả khi native cũ đã gỡ hẳn và dọn cache, nên lệnh
      // tải này tải ad mới chứ không bị bỏ qua vì ad cũ còn `ready`. Tắt
      // placement / bộ quảng cáo thì preloadNative không làm gì.
      final pages = script[key]?.pages ?? const <int>{};
      if (pages.contains(page) && pages.any((next) => next > page)) {
        unawaited(preloadNative(key));
      }
      return result;
    });
  }

  /// Đổi bộ quảng cáo cho nhóm user mới, theo `ads_profile` của script đang
  /// chạy. Gọi khi attribution Adjust về muộn (user marketing → FULL), khi
  /// user mua / hết Premium, hoặc đổi máy test.
  ///
  /// Bộ không đổi thì không làm gì. Xem [switchScenario].
  ///
  /// Chưa có cấu hình ([AdScript.isEmpty]) thì không làm gì: chưa có
  /// `ads_profile` để chọn; app truyền `scenario` khi gọi [applyRemoteJson]
  /// lần đầu.
  Future<AdResult<void>> updateAudience({
    required bool isPremium,
    required bool isMarketingUser,
    required bool isTestDevice,
  }) => switchScenario(
    script.profile.scenarioFor(
      isPremium: isPremium,
      isMarketingUser: isMarketingUser,
      isTestDevice: isTestDevice,
    ),
  );

  /// Đọc lại JSON hiện tại với bộ [scenario] và áp ngay trong phiên: ID, cooldown
  /// và mọi slot đổi theo bộ mới; bộ đếm `step` được giữ. Đang có luồng toàn
  /// màn hình hoặc màn Welcome Back thì đổi ngay sau khi chúng kết thúc.
  ///
  /// Chưa có cấu hình ([AdScript.isEmpty]) thì không làm gì.
  Future<AdResult<void>> switchScenario(AdScriptScenario scenario) {
    if (script.isEmpty) return Future.value(const AdResult.success(null));
    if (scenario == script.scenario && _pendingScenario == null) {
      return Future.value(const AdResult.success(null));
    }
    if (_flowActive || _welcomeBackOpen) {
      _pendingScenario = scenario;
      return (_pendingSwitch ??= Completer<AdResult<void>>()).future;
    }
    return applyRemoteJson(script.source, scenario: scenario);
  }

  void _applyPendingScenario() {
    final scenario = _pendingScenario;
    final completer = _pendingSwitch;
    if (scenario == null || _flowActive || _welcomeBackOpen) return;
    _pendingScenario = null;
    _pendingSwitch = null;
    final applying = scenario == script.scenario || script.isEmpty
        ? Future.value(const AdResult<void>.success(null))
        : applyRemoteJson(script.source, scenario: scenario);
    unawaited(applying.then((result) => completer?.complete(result)));
  }

  /// Bắt đầu hiện quảng cáo mỗi khi user quay lại app từ nền, theo
  /// placement `type: resume` (`script.resumeKey`).
  ///
  /// Không chạy ở lần mở app đầu tiên (chỉ sau khi app đã xuống nền), khi đang
  /// có luồng toàn màn hình hoặc màn Welcome Back, ngay sau [skipNextResume],
  /// khi placement tắt hoặc chưa đủ khoảng cách: `aoa` theo `open_gap_ms` và
  /// `open_inter_gap_ms`; `inter`, `native_as_inter`, `inter_then_native` tính
  /// như 1 lần Inter, theo `inter_gap_ms` và `open_inter_gap_ms`. Có tên trong
  /// `inter_gap_ignore` thì đứng ngoài mọi khoảng cách.
  ///
  /// **App chỉ gọi hàm này khi user đã xong luồng lần đầu** (Language /
  /// Onboarding, cờ `setupCompleted` của app), như base Android: base không
  /// biết luồng đó, gọi sớm thì quay lại app giữa Onboarding cũng hiện
  /// quảng cáo resume.
  ///
  /// Màn Welcome Back:
  /// - `ad_type: aoa`: không có, App Open hiện ngay.
  /// - `custom_ui: true` và app truyền [welcomeBack]: màn riêng của app; gắn
  ///   `request.onContinue` vào nút Continue.
  /// - còn lại (`custom_ui: false`, hoặc app không truyền [welcomeBack]): màn
  ///   mặc định [AdWelcomeBackScreen] của package, chữ / ảnh / kiểu chữ theo
  ///   [welcomeBackStyle]. Native chân màn là `native_welcome_back`.
  ///
  /// [readyTimeout]: ad chưa tải sẵn thì chờ tối đa từng này (màn [loading]
  /// hiện trong lúc chờ). Hết giờ thì đóng màn loading, user dùng app tiếp,
  /// lượt tải đang chạy không bị huỷ nên lần quay lại sau có thể hiện ngay.
  /// Áp cả khi bấm Continue ở màn riêng của app; màn mặc định tự chờ tối đa
  /// [AdWelcomeBackScreen.adWait] lúc mở nên Continue không chờ thêm.
  ///
  /// [appStateStream] thay nguồn sự kiện nền/foreground của AdMob (dùng cho
  /// test).
  void startResumeAds({
    required GlobalKey<NavigatorState> navigatorKey,
    AdWelcomeBackBuilder? welcomeBack,
    AdWelcomeBackStyle welcomeBackStyle = const AdWelcomeBackStyle(),
    Widget? loading,
    Duration readyTimeout = defaultResumeReadyTimeout,
    Stream<AppState>? appStateStream,
  }) {
    stopResumeAds();
    _resumeNavigatorKey = navigatorKey;
    _welcomeBack = welcomeBack;
    _welcomeBackStyle = welcomeBackStyle;
    _resumeLoading = loading;
    _resumeReadyTimeout = readyTimeout;
    final Stream<AppState> events;
    if (appStateStream != null) {
      events = appStateStream;
    } else {
      _startedAppStateEvents = true;
      unawaited(AppStateEventNotifier.startListening());
      events = AppStateEventNotifier.appStateStream;
    }
    _appStateSubscription = events.listen(_onAppState);
  }

  /// Ngừng nghe sự kiện quay lại app.
  void stopResumeAds() {
    unawaited(_appStateSubscription?.cancel());
    _appStateSubscription = null;
    if (_startedAppStateEvents) {
      _startedAppStateEvents = false;
      unawaited(AppStateEventNotifier.stopListening());
    }
    _wentToBackground = false;
  }

  /// Bỏ qua lần quay lại app kế tiếp, ví dụ trước khi mở share, chọn ảnh,
  /// mua hàng trong app hoặc hộp thoại xin quyền của hệ thống.
  void skipNextResume() => _skipNextResume = true;

  /// Chạy placement resume ngay: `ad_type` khác `aoa` thì mở màn Welcome Back
  /// (của app hoặc mặc định, xem [startResumeAds]) rồi quảng cáo theo
  /// `ad_type` khi bấm Continue; `aoa` thì App Open hiện ngay. [startResumeAds]
  /// gọi hàm này khi app quay lại; app tự bắt sự kiện lifecycle thì gọi trực
  /// tiếp. Trả null khi không có gì để hiện.
  Future<AdScenarioShowResult?> showResumeAds() => _showResumeAds();

  /// Hiện quảng cáo thưởng của placement [key] (`type: reward` hoặc
  /// `reward_inter`) khi user bấm xem, như `showReward` của base Android.
  ///
  /// - Ad đã tải sẵn thì hiện ngay.
  /// - Chưa có thì tải và phủ [loading] lên toàn màn (mặc định
  ///   [AdLoadingView], nền theo `scaffoldBackgroundColor`), Back không đóng
  ///   được; nút đóng ở góc trên phải thôi chờ và trả [AdRewardStatus.skipped].
  ///   Chờ tối đa [readyTimeout] ([Duration.zero] = chờ tới khi tải xong hoặc
  ///   lỗi). Tải lỗi, hết giờ hoặc mạng chưa ra internet (màn mở lên báo lỗi
  ///   ngay) thì màn đổi sang báo lỗi với nút Try again (tải lại, tính lại hạn
  ///   chờ) hoặc đóng, như dialog "Tải thất bại" của base Android; chỉ lỗi
  ///   cấu hình trả [AdRewardStatus.unavailable] ngay. Lượt tải chưa xong vẫn
  ///   chạy tiếp, ad về thì lần bấm sau hiện ngay.
  /// - Màn chờ nằm dưới quảng cáo tới khi quảng cáo phủ app, nên user không
  ///   thấy lại màn cũ trước khi quảng cáo lên.
  ///
  /// [onRewardEarned] chạy khi SDK xác nhận user đã nhận thưởng; kết quả lúc
  /// đó là [AdRewardStatus.rewarded]. Reward không bị `step` và khoảng nghỉ
  /// giữa các quảng cáo toàn màn chặn (user tự bấm xem), xem xong không tải
  /// tiếp (lần bấm sau tự tải). Hiện xong không lỗi (kể cả user đóng sớm,
  /// không nhận thưởng) thì ghi mốc như 1 lần Inter, tính từ lúc đóng (như
  /// base Android): Inter sau đó chờ `inter_gap_ms`, App Open chờ
  /// `open_inter_gap_ms`; placement reward nằm trong `inter_gap_ignore` thì
  /// không ghi. Đang có luồng toàn màn khác thì trả `unavailable` với mã
  /// `fullscreen_flow_active`.
  Future<AdRewardResult> showRewardAds(
    BuildContext context,
    String key, {
    required VoidCallback onRewardEarned,
    Widget loading = const AdLoadingView(),
    Duration readyTimeout = defaultRewardReadyTimeout,
  }) => _showRewardAds(
    context,
    key,
    onRewardEarned: onRewardEarned,
    loading: loading,
    readyTimeout: readyTimeout,
  );

  /// Hiện quảng cáo Splash của placement [key] như [showFullscreenAds]; placement
  /// đang bật mà không hiện được ad thì gọi [markSplashAdMissed] để bù ở
  /// `settings.splash_fallback`.
  ///
  /// [preloadSplashFallback]: truyền `true` khi sau Splash user đi luồng lần
  /// đầu (Language / Onboarding, tức chưa `setupCompleted`) để tải sẵn quảng
  /// cáo bù (xem [markSplashAdMissed]).
  ///
  /// `splash_timeout_ms` do app xử lý: base không tự áp. App đọc
  /// `script.settings.splashTimeout` rồi truyền vào [readyTimeout] (hoặc phần
  /// thời gian còn lại của màn Splash); hết giờ thì hàm trả về, không hiện ad.
  /// [Duration.zero] (mặc định) = chờ đến khi tải xong hoặc lỗi.
  Future<AdScenarioShowResult> showSplashAds(
    BuildContext context,
    String key, {
    Widget? loading,
    Duration readyTimeout = Duration.zero,
    Future<void> Function()? onAdReady,
    bool preloadSplashFallback = false,
  }) async {
    final result = await showFullscreenAds(
      context,
      key,
      loading: loading,
      onAdReady: onAdReady,
      readyTimeout: readyTimeout,
    );
    if (result.plan.isEnabled && !result.adShown) {
      markSplashAdMissed(preload: preloadSplashFallback);
    }
    return result;
  }

  /// Khởi tạo CoreAds bằng ID và cooldown lấy từ script ban đầu.
  ///
  /// Lỗi (UMP lỗi mà máy chưa từng đồng ý, SDK không khởi tạo được) thì kết
  /// quả vẫn là lỗi để Splash đi tiếp không quảng cáo, nhưng nếu
  /// [AdsConfig.retryInitOnNetworkRestore] bật, controller tự thử lại (xem
  /// [AdsInitRetry]). Thử lại được thì [isInitialized] chuyển `true`, các
  /// [CoreAdSlot] của màn đang hiện tải quảng cáo luôn, ô ở màn khác tải khi màn
  /// đó hiện lại.
  Future<AdResult<void>> initialize() async {
    if (_busy) return _busyResult();
    final config = _configForScript(_coordinator);
    final result = await _initializeWith(config);
    if (_initialized) {
      _initRetry?.stop();
    } else if (config.retryInitOnNetworkRestore && _canRetryInit(result)) {
      (_initRetry ??= AdsInitRetry(
        attempt: _retryInitialize,
        connectivityChanges: _connectivityChanges,
      )).start();
    }
    return result;
  }

  /// Có đang chờ thử lại khởi tạo (sau lần [initialize] lỗi) hay không.
  bool get isRetryingInitialize => _initRetry?.isActive ?? false;

  /// Lỗi cấu hình (ID test trên bản production) thì thử lại cũng vô ích.
  bool _canRetryInit(AdResult<void> result) => switch (result) {
    AdFailed<void>(:final failure) =>
      failure.code != 'test_ad_unit_in_production',
    AdSuccess<void>() => false,
  };

  /// Một lần thử lại của [AdsInitRetry]; dùng ID của script mới nhất (app có
  /// thể đã gọi [applyRemoteJson] trong lúc chờ).
  Future<bool> _retryInitialize() async {
    if (_initialized) return true;
    if (_busy) return false;
    await _initializeWith(_configForScript(_coordinator));
    return _initialized;
  }

  Future<AdResult<void>> _initializeWith(AdsConfig config) async {
    _busy = true;
    try {
      final result = await _initializeAds(config);
      lastError = switch (result) {
        AdFailed<void>(failure: final failure) => failure,
        AdSuccess<void>() => null,
      };
      if (result.isSuccess && !_disposed) {
        _initialized = true;
        _revision++;
        notifyListeners();
      }
      return result;
    } catch (error) {
      lastError = AdFailure.unknown('Could not initialize ad scenario', error);
      return AdResult.failure(lastError!);
    } finally {
      _busy = false;
    }
  }

  /// Đọc JSON mới và chỉ công bố script sau khi khởi tạo ID map thành công.
  ///
  /// JSON sai toàn bộ hoặc khởi tạo thất bại thì giữ script và ID map cũ.
  /// Placement sai riêng lẻ được log và tắt trong script mới.
  ///
  /// [scenario] bỏ trống = giữ bộ đang chạy. Lần đầu khi chưa có cấu hình
  /// ([AdScript.isEmpty]) thì bắt buộc truyền (thường là
  /// [AdScript.selectScenario]); thiếu thì trả lỗi `scenario_required`.
  Future<AdResult<void>> applyRemoteJson(
    String source, {
    AdScriptScenario? scenario,
  }) async {
    if (_busy) return _busyResult();
    if (scenario == null && script.isEmpty) {
      const message =
          'scenario is required for the first config; '
          'pass AdScript.selectScenario(...)';
      logAdScriptError('script', message, action: 'no config applied');
      lastError = const AdFailure(code: 'scenario_required', message: message);
      return AdResult.failure(lastError!);
    }
    _busy = true;
    try {
      final nextScript = AdScript.parse(
        source,
        scenario: scenario ?? script.scenario,
        useTestIds: useTestIds,
      );
      final nextCoordinator = _makeCoordinator(nextScript);
      if (_initialized) {
        final result = await _initializeAds(_configForScript(nextCoordinator));
        if (result case AdFailed<void>(failure: final failure)) {
          lastError = failure;
          return result;
        }
      }
      _coordinator = nextCoordinator;
      lastError = null;
      _revision++;
      notifyListeners();
      return const AdResult.success(null);
    } on FormatException catch (error) {
      logAdScriptError('script', error.message, action: 'previous script kept');
      lastError = AdFailure(
        code: 'invalid_ad_script',
        message: error.message,
        cause: error,
      );
      return AdResult.failure(lastError!);
    } catch (error) {
      lastError = AdFailure.unknown('Could not apply ad script', error);
      return AdResult.failure(lastError!);
    } finally {
      _busy = false;
    }
  }

  AdScenarioCoordinator _makeCoordinator(AdScript script) =>
      AdScenarioCoordinator(
        script: script,
        resolveAdUnitIds: resolveAdUnitIds,
        bannerNativeFactoryId: bannerNativeFactoryId,
        expandedCollapseFactoryId: expandedCollapseFactoryId,
        callCounter: _callCounter,
      );

  /// Áp `profiles.<bộ>.settings` (inter_gap_ms, open_gap_ms,
  /// open_inter_gap_ms, inter_gap_ignore) vào cooldown của CoreAds.
  AdsConfig _configForScript(AdScenarioCoordinator coordinator) {
    final gaps = coordinator.script.profileSettings;
    return buildAdsConfig(coordinator.buildAdUnitIds()).withFullscreenCooldown(
      FullscreenAdCooldownConfig(
        interstitialInterval: gaps.interGap,
        // inter_gap_ignore: đứng ngoài mọi khoảng cách, bất kể ad type
        // (bước inter, native thay inter, App Open, hay reward: reward trong
        // danh sách này xem xong không ghi mốc Interstitial).
        ignoredInterstitialPlacementKeys: {
          for (final key in gaps.interGapIgnore) ...[
            '$key.inter',
            '$key.reward',
            '$key.reward_inter',
          ],
        },
        ignoredAppOpenPlacementKeys: {
          for (final key in gaps.interGapIgnore) '$key.app_open',
        },
        appOpenInterval: gaps.openGap,
        interstitialAppOpenInterval: gaps.openInterGap,
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    stopResumeAds();
    _initRetry?.stop();
    super.dispose();
  }

  AdResult<void> _busyResult() => const AdResult.failure(
    AdFailure(
      code: 'scenario_update_in_progress',
      message: 'Another ad scenario operation is in progress.',
    ),
  );
}

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart'
    show AppState, AppStateEventNotifier;

import '../audience/ad_audience.dart';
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
import '../core/config/native_check_config.dart';
import '../core/enums/ad_type.dart';
import '../core/enums/ad_load_status.dart';
import '../core/fullscreen/fullscreen_ad_cooldown_config.dart';
import '../core/init/ads_init_retry.dart';
import '../core/l10n/ad_strings.dart';
import '../core/logging/ads_logger.dart';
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
///
/// Bộ quảng cáo (FULL / BASIC / tắt) do controller tự chọn theo `ads_profile`,
/// Premium ([isPremium], [setPremium]) và kết quả nhận diện user ([audience]:
/// Install Referrer, attribution Adjust, `native_check`), như base Android.
/// Kết quả đổi giữa phiên thì controller tự đổi bộ.
final class AdScenarioController extends ChangeNotifier {
  /// [adjustEnabled]: app dùng Adjust và chuyển attribution vào
  /// [onAdjustAttribution]; `false` thì Splash không chờ attribution (xem
  /// [AdAudience.new]).
  ///
  /// [isPremium]: user Premium lúc mở app (không quảng cáo); đổi sau bằng
  /// [setPremium].
  ///
  /// [nativeCheckReuseKey]: tên placement native trong JSON lấy ad của
  /// `native_check` trước khi tự tải (như `native_home_feed` của base
  /// Android), vẽ bằng template của chính placement đó. Null = ad check không
  /// được dùng lại.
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
    bool adjustEnabled = false,
    this._isPremium = false,
    this.nativeCheckReuseKey,
    @visibleForTesting AdAudience? audience,
    @visibleForTesting this._connectivityChanges,
  }) : _ownsAudience = audience == null,
       audience = audience ?? AdAudience(adjustEnabled: adjustEnabled),
       bannerNativeFactoryId =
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
    this.audience.addListener(_onAudienceChanged);
    // Bộ của [initialScript] cũng do controller chọn: đọc xong kết quả đã lưu
    // thì chọn lại theo `ads_profile`, Premium và nguồn user / máy test.
    unawaited(this.audience.loadStored().then((_) => _reconcileScenario()));
  }

  /// Kết quả nhận diện user dùng để chọn bộ quảng cáo (nguồn user, máy test).
  final AdAudience audience;
  final bool _ownsAudience;

  /// Xem [AdScenarioController.new].
  final String? nativeCheckReuseKey;

  bool _isPremium;

  /// User Premium: không quảng cáo nào.
  bool get isPremium => _isPremium;

  // Lượt `native_check` của lần mở app này đã bắt đầu.
  bool _nativeCheckStarted = false;

  // Kết quả nhận diện đổi lúc đang bận: chọn lại bộ khi xong.
  Completer<AdResult<void>>? _reconcileAfterBusy;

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

  // Log debug theo `AdsConfig.enableDebugLogs` của lần khởi tạo gần nhất:
  // thời gian chờ ad của luồng toàn màn và reward ([_ReadyWait]).
  AdsLogger _logger = const AdsLogger(enabled: false);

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
  ///    - `aoa`: `open_gap_ms` và `open_inter_gap_ms`; App Open của
  ///      placement `type: splash` không bị chặn;
  ///    - luồng kiểu Inter của placement trong `inter_gap_ignore` (kể cả
  ///      resume): không bị `inter_gap_ms` chặn nhưng vẫn chờ
  ///      `open_inter_gap_ms`. Như base Android, ignore không áp cho `aoa`, và
  ///      mọi lần hiện (kể cả placement trong ignore) đều ghi mốc.
  /// 3. `inter_then_native` + `fallback: skip`: tải cả 2 trước, thiếu 1 thì
  ///    bỏ cả luồng (`fallback_skipped`). `show_available` hiện cái tải được.
  ///
  /// Native toàn màn hình chỉ mở khi đã tải được, và được tính như ad thay
  /// cho nó (Inter, hoặc App Open với resume). Mọi khoảng cách tính từ lúc ad
  /// đóng. Placement `type: onboarding` dùng [showOnboardingAds].
  /// [onBeforeInterstitialShow] chạy ngay trước lệnh show inter thực tế.
  /// [loading] phủ toàn màn hình khi phải đợi tải ad, mặc định [AdLoadingView]
  /// (app truyền widget riêng thì thay). Màn này không có nút đóng / Try again
  /// và chặn Back: user không tự đóng được, màn tự gỡ khi ad đã phủ app, tải
  /// lỗi hoặc hết [readyTimeout]. Cũng được dùng trên màn nền của native toàn
  /// màn hình trong lúc chờ native. Truyền `null`: không có màn chờ, user vẫn
  /// thao tác trên màn cũ trong lúc chờ.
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
    Widget? loading = const AdLoadingView(),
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
  /// [readyTimeout], [onAdReady] như [showFullscreenAds].
  /// [loading]: màn chờ như của [showFullscreenAds], mặc định [AdLoadingView]:
  /// native chưa tải xong thì màn nền của native mở ngay với màn chờ, native
  /// tới thì thay màn chờ trên cùng màn. Không có nút đóng / Try again, Back
  /// không đóng; tải lỗi hoặc hết [readyTimeout] thì gỡ, về trang Onboarding.
  /// Truyền `null`: không có màn chờ, trang Onboarding vẫn hiện trong lúc chờ.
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
    Widget? loading = const AdLoadingView(),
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

  /// Chờ biết nguồn user trước lần chọn bộ quảng cáo đầu tiên ở Splash, tối
  /// đa [timeout] (mặc định 2 giây, như base Android); trả thời gian đã chờ để
  /// app trừ vào thời gian tối thiểu của Splash. Lần mở sau đã có kết quả lưu
  /// nên gần như không chờ.
  ///
  /// Chờ Install Referrer; rồi nếu referrer không cho thấy quảng cáo và chưa
  /// có attribution thì chờ attribution Adjust, chỉ khi `ads_profile = 2` hoặc
  /// chưa biết `ads_profile`. [source]: JSON app sắp đưa vào [applyRemoteJson]
  /// (để đọc `ads_profile`); bỏ trống thì đọc của script đang chạy.
  Future<Duration> awaitAudience({
    String? source,
    Duration timeout = AdAudience.defaultWait,
  }) {
    AdsProfile? profile;
    if (source != null && source.isNotEmpty) {
      try {
        profile = AdScript.readProfile(source);
      } on FormatException {
        profile = null;
      }
    } else if (!script.isEmpty) {
      profile = script.profile;
    }
    return audience.awaitAudience(
      timeout: timeout,
      needsAttribution: profile?.needsAttribution ?? true,
    );
  }

  /// App chuyển attribution của Adjust vào đây: trong callback attribution của
  /// `AdjustConfig` và sau `Adjust.getAttribution()` lúc mở app. [network]
  /// chứa "organic" hoặc là "Untrusted Devices" thì không phải user từ quảng
  /// cáo. Kết quả đổi bộ quảng cáo thì controller tự đổi.
  void onAdjustAttribution(String? network) =>
      audience.onAdjustAttribution(network);

  /// User mua / hết Premium. Bộ quảng cáo không đổi thì không làm gì; đang có
  /// luồng toàn màn hình hoặc màn Welcome Back thì đổi ngay sau khi chúng kết
  /// thúc. Future xong khi đã đổi bộ (hoặc không cần đổi).
  Future<AdResult<void>> setPremium(bool isPremium) {
    _isPremium = isPremium;
    return _reconcileScenario();
  }

  /// Bộ quảng cáo cho [profile] theo Premium và kết quả nhận diện hiện tại.
  AdScriptScenario _scenarioFor(AdsProfile profile) => profile.scenarioFor(
    isPremium: _isPremium,
    isMarketingUser: audience.isMarketingUser,
    isTestAdDevice: audience.isTestAdDevice,
  );

  void _onAudienceChanged() {
    if (!_disposed) unawaited(_reconcileScenario());
  }

  /// Chọn lại bộ theo `ads_profile` của script đang chạy. Chưa có cấu hình
  /// thì không làm gì.
  Future<AdResult<void>> _reconcileScenario() {
    if (_disposed || script.isEmpty) {
      return Future.value(const AdResult.success(null));
    }
    if (_busy) {
      return (_reconcileAfterBusy ??= Completer<AdResult<void>>()).future;
    }
    return _switchScenario(_scenarioFor(script.profile));
  }

  /// Bận xong (áp JSON / khởi tạo): chọn lại bộ nếu kết quả nhận diện đã đổi
  /// trong lúc bận.
  void _afterBusy() {
    final waiting = _reconcileAfterBusy;
    if (waiting == null) return;
    _reconcileAfterBusy = null;
    scheduleMicrotask(
      () => unawaited(_reconcileScenario().then(waiting.complete)),
    );
  }

  /// Đọc lại JSON hiện tại với bộ [scenario] và áp ngay trong phiên: ID, cooldown
  /// và mọi slot đổi theo bộ mới; bộ đếm `step` được giữ. Đang có luồng toàn
  /// màn hình hoặc màn Welcome Back thì đổi ngay sau khi chúng kết thúc.
  Future<AdResult<void>> _switchScenario(AdScriptScenario scenario) {
    if (script.isEmpty) return Future.value(const AdResult.success(null));
    if (scenario == script.scenario && _pendingScenario == null) {
      return Future.value(const AdResult.success(null));
    }
    if (_flowActive || _welcomeBackOpen) {
      _pendingScenario = scenario;
      return (_pendingSwitch ??= Completer<AdResult<void>>()).future;
    }
    return _applyJson(script.source, scenario: scenario);
  }

  void _applyPendingScenario() {
    final scenario = _pendingScenario;
    final completer = _pendingSwitch;
    if (scenario == null || _flowActive || _welcomeBackOpen) return;
    _pendingScenario = null;
    _pendingSwitch = null;
    final applying = scenario == script.scenario || script.isEmpty
        ? Future.value(const AdResult<void>.success(null))
        : _applyJson(script.source, scenario: scenario);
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
  /// `inter_gap_ignore` thì kiểu inter không bị `inter_gap_ms` chặn (vẫn chờ
  /// `open_inter_gap_ms`); `aoa` không có miễn trừ này.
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
  /// [loading]: màn chờ như của [showFullscreenAds], mặc định [AdLoadingView],
  /// không có nút đóng / Try again và chặn Back. Truyền `null`: không có màn
  /// chờ, user vẫn thao tác trên màn cũ và ad bật lên khi tải xong trong hạn.
  ///
  /// [appStateStream] thay nguồn sự kiện nền/foreground của AdMob (dùng cho
  /// test).
  void startResumeAds({
    required GlobalKey<NavigatorState> navigatorKey,
    AdWelcomeBackBuilder? welcomeBack,
    AdWelcomeBackStyle welcomeBackStyle = const AdWelcomeBackStyle(),
    Widget? loading = const AdLoadingView(),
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
  /// `open_inter_gap_ms`, kể cả khi placement reward nằm trong
  /// `inter_gap_ignore`. Đang có luồng toàn màn khác thì trả `unavailable`
  /// với mã `fullscreen_flow_active`.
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
  ///
  /// [loading] như ở [showFullscreenAds] nhưng mặc định `null`: màn Splash
  /// của app vẫn hiện trong lúc chờ.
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
    if (!_initialized) {
      // Lần khởi tạo đầu dùng đúng bộ theo kết quả đã lưu (máy test, user từ
      // quảng cáo), không khởi tạo bộ mặc định rồi mới đổi. Chỉ đọc
      // SharedPreferences, không chờ Install Referrer.
      await audience.loadStored();
      if (_disposed) return const AdResult.success(null);
      if (_busy) return _busyResult();
      await _reconcileScenario();
      if (_disposed) return const AdResult.success(null);
      if (_busy) return _busyResult();
    }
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
    _logger = AdsLogger(enabled: config.enableDebugLogs);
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
        _maybeStartNativeCheck();
      }
      return result;
    } catch (error) {
      lastError = AdFailure.unknown('Could not initialize ad scenario', error);
      return AdResult.failure(lastError!);
    } finally {
      _busy = false;
      _afterBusy();
    }
  }

  /// Đọc JSON mới và chỉ công bố script sau khi khởi tạo ID map thành công.
  ///
  /// JSON sai toàn bộ hoặc khởi tạo thất bại thì giữ script và ID map cũ.
  /// Placement sai riêng lẻ được log và tắt trong script mới.
  ///
  /// Bộ quảng cáo chọn theo `ads_profile` của [source], Premium và kết quả
  /// nhận diện user ([audience]). Lần đầu ở Splash gọi [awaitAudience] trước
  /// để user từ quảng cáo vào đúng bộ ngay.
  Future<AdResult<void>> applyRemoteJson(String source) => _applyJson(source);

  Future<AdResult<void>> _applyJson(
    String source, {
    AdScriptScenario? scenario,
  }) async {
    if (_busy) return _busyResult();
    _busy = true;
    try {
      final nextScript = AdScript.parse(
        source,
        scenario: scenario ?? _scenarioFor(AdScript.readProfile(source)),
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
      _maybeStartNativeCheck();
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
      _afterBusy();
    }
  }

  /// Lượt `native_check` của lần mở app này, như `NativeAds.preloadCheck` của
  /// base Android: tải đúng 1 native khi `ads_profile = 3` (bộ đang chạy không
  /// off, có `native_check`), sau khi khởi tạo xong (đã qua UMP). Đi qua cổng
  /// mạng và nghỉ sau no-fill như mọi lượt tải; không tải bù, không tải lại.
  /// Lượt tải bị huỷ vì khởi tạo lại thì chạy lại với cấu hình mới.
  void _maybeStartNativeCheck() {
    if (_nativeCheckStarted || _disposed || !_initialized) return;
    final step = _coordinator.nativeCheckStep;
    if (step == null) return;
    _nativeCheckStarted = true;
    unawaited(_runNativeCheck(step.placement));
  }

  Future<void> _runNativeCheck(AdPlacement placement) async {
    final result = await _startLoad(placement);
    if (_disposed) return;
    if (result case AdFailed<void>(:final failure)) {
      audience.logger.log('native_check: not loaded (${failure.code})');
      if (failure.code == 'load_cancelled') {
        _nativeCheckStarted = false;
        _maybeStartNativeCheck();
      }
      return;
    }
    final headline = await CoreAds.nativeHeadline(placement);
    if (_disposed) return;
    audience.onCheckNativeHeadline(headline);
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
    final check = coordinator.nativeCheckStep;
    return buildAdsConfig(coordinator.buildAdUnitIds())
        .withNativeCheck(
          check == null
              ? null
              : NativeCheckConfig(
                  placement: check.placement,
                  reuseKey: nativeCheckReuseKey,
                ),
        )
        .withFullscreenCooldown(
          FullscreenAdCooldownConfig(
            interstitialInterval: gaps.interGap,
            // Như base Android: inter_gap_ignore chỉ miễn inter_gap_ms cho
            // luồng kiểu Inter của chính placement đó (bước inter, native thay
            // inter, resume kiểu inter), vẫn chờ open_inter_gap_ms. Hiện xong
            // vẫn ghi mốc. Không áp cho App Open và reward.
            ignoredInterstitialPlacementKeys: {
              for (final key in gaps.interGapIgnore) '$key.inter',
            },
            // App Open của Splash (placement type splash) không xét khoảng
            // cách (lần mở đầu), như base Android; hiện xong vẫn ghi mốc.
            ignoredAppOpenPlacementKeys: {
              for (final MapEntry(:key, :value)
                  in coordinator.script.placements.entries)
                if (value.configType == AdConfigType.splash) '$key.app_open',
            },
            appOpenInterval: gaps.openGap,
            interstitialAppOpenInterval: gaps.openInterGap,
          ),
        );
  }

  @override
  void dispose() {
    _disposed = true;
    audience.removeListener(_onAudienceChanged);
    if (_ownsAudience) audience.dispose();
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

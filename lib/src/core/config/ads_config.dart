import '../enums/ad_network.dart';
import '../events/ads_callbacks.dart';
import '../fullscreen/fullscreen_ad_cooldown_config.dart';
import 'ads_consent_config.dart';
import 'ads_request_config.dart';
import 'ad_unit_ids.dart';
import 'ads_environment.dart';
import 'native_check_config.dart';

/// Runtime configuration for the ads package.
class AdsConfig {
  /// Creates a configuration used to initialize the ads package.
  const AdsConfig({
    required this.environment,
    required this.adUnitIds,
    this.network = AdNetwork.google,
    this.consent = const AdsConsentConfig(),
    this.request = const AdsRequestConfig(),
    this.fullscreenCooldown = const FullscreenAdCooldownConfig(),
    this.callbacks = const AdsCallbacks(),
    this.enableDebugLogs = false,
    this.retryInitOnNetworkRestore = true,
    this.nativeCheck,
  });

  /// The active environment.
  final AdsEnvironment environment;

  /// The ad unit IDs used by the selected environment.
  final AdUnitIds adUnitIds;

  /// The ad network implementation to use internally.
  final AdNetwork network;

  /// Consent flow configuration.
  final AdsConsentConfig consent;

  /// Global ad request configuration.
  final AdsRequestConfig request;

  /// Cooldown rules for fullscreen ads.
  final FullscreenAdCooldownConfig fullscreenCooldown;

  /// Lifecycle and analytics callbacks.
  final AdsCallbacks callbacks;

  /// Whether internal debug logging is enabled.
  final bool enableDebugLogs;

  /// Khởi tạo lỗi (xin đồng ý UMP lỗi mà máy chưa từng đồng ý, hoặc SDK
  /// không khởi tạo được) thì tự thử lại: sau 2, 4 rồi 8 giây, sau đó mỗi khi
  /// có mạng mới. Thử lại được thì các ô quảng cáo của màn đang hiện tải luôn.
  ///
  /// Chỉ áp dụng khi khởi tạo qua `AdScenarioController.initialize`. User đã
  /// trả lời form đồng ý (kể cả từ chối) thì không thử lại. `false` giữ cách
  /// cũ: lỗi thì phiên đó không có quảng cáo.
  final bool retryInitOnNetworkRestore;

  /// Lượt tải `native_check` và placement dùng lại ad của nó. Do
  /// `AdScenarioController` đặt (xem [withNativeCheck]); null = không check.
  final NativeCheckConfig? nativeCheck;

  /// Whether this config is using test behavior.
  bool get isTest => environment == AdsEnvironment.test;

  /// Returns the same ads setup with updated fullscreen cooldown rules.
  AdsConfig withFullscreenCooldown(FullscreenAdCooldownConfig cooldown) =>
      AdsConfig(
        environment: environment,
        adUnitIds: adUnitIds,
        network: network,
        consent: consent,
        request: request,
        fullscreenCooldown: cooldown,
        callbacks: callbacks,
        enableDebugLogs: enableDebugLogs,
        retryInitOnNetworkRestore: retryInitOnNetworkRestore,
        nativeCheck: nativeCheck,
      );

  /// Bản sao dùng [callbacks] khác.
  AdsConfig withCallbacks(AdsCallbacks callbacks) => AdsConfig(
    environment: environment,
    adUnitIds: adUnitIds,
    network: network,
    consent: consent,
    request: request,
    fullscreenCooldown: fullscreenCooldown,
    callbacks: callbacks,
    enableDebugLogs: enableDebugLogs,
    retryInitOnNetworkRestore: retryInitOnNetworkRestore,
    nativeCheck: nativeCheck,
  );

  /// Cùng cấu hình, với lượt tải `native_check` [nativeCheck].
  AdsConfig withNativeCheck(NativeCheckConfig? nativeCheck) => AdsConfig(
    environment: environment,
    adUnitIds: adUnitIds,
    network: network,
    consent: consent,
    request: request,
    fullscreenCooldown: fullscreenCooldown,
    callbacks: callbacks,
    enableDebugLogs: enableDebugLogs,
    retryInitOnNetworkRestore: retryInitOnNetworkRestore,
    nativeCheck: nativeCheck,
  );
}

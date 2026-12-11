import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ads/native/ads_native.dart';
import '../ads/native/native_ad_style.dart';
import '../ads/native/native_ad_template.dart';
import '../app_ads.dart';
import '../core/config/ad_placement.dart';
import '../core/l10n/ad_strings.dart';
import '../core/results/ad_failure.dart';
import '../core/results/ad_result.dart';
import '../script/ad_scenario_controller.dart';
import '../script/ad_scenario_coordinator.dart';
import '../script/ad_script.dart';

/// Chữ, ảnh và kiểu chữ của màn Welcome Back mặc định ([AdWelcomeBackScreen]).
///
/// Mặc định theo thiết kế WaveZ (Figma "WaveZ Paywall IAP template"): tiêu đề
/// Fredoka 700 cỡ 50, nút Nunito 700 cỡ 20. Hai font đi kèm package (SIL OFL),
/// app không cần khai báo.
///
/// Chữ: app dùng localization riêng thì truyền hàm lấy chữ theo context
/// (`title: (context) => S.of(context).welcomeBack`). Hàm chạy mỗi lần vẽ nên
/// app đổi ngôn ngữ thì chữ đổi theo, dù style chỉ truyền 1 lần ở
/// `startResumeAds`. Không truyền: chữ có sẵn của package theo ngôn ngữ app
/// (xem `AdLoadingView`), mặc định tiếng Anh.
@immutable
class AdWelcomeBackStyle {
  const AdWelcomeBackStyle({
    this.title,
    this.continueLabel,
    this.continueCountdownLabel,
    this.lightImage,
    this.darkImage,
    this.titleStyle,
    this.continueStyle,
  });

  /// Tiêu đề trên ảnh; null = "Welcome Back" theo ngôn ngữ app.
  final AdTextBuilder? title;

  /// Chữ nút Continue; null = "Continue" theo ngôn ngữ app.
  final AdTextBuilder? continueLabel;

  /// Chữ nút trong lúc đếm ngược; null = chữ nút kèm số giây, `Continue (3)`.
  final String Function(BuildContext context, int seconds)?
  continueCountdownLabel;

  /// Ảnh nền giao diện sáng / tối, phủ phần đầu màn cao
  /// [AdWelcomeBackScreen.headerHeight]; null = ảnh có sẵn của package.
  final ImageProvider? lightImage;
  final ImageProvider? darkImage;

  /// Gộp lên kiểu chữ mặc định của tiêu đề / nút (cả sáng lẫn tối), ví dụ đổi
  /// `fontFamily` hay `color`.
  final TextStyle? titleStyle;
  final TextStyle? continueStyle;

  String titleText(BuildContext context) =>
      title?.call(context) ?? AdStrings.welcomeBack(context);

  String continueText(BuildContext context) =>
      continueLabel?.call(context) ?? AdStrings.continueLabel(context);

  String countdownText(BuildContext context, int seconds) =>
      continueCountdownLabel?.call(context, seconds) ??
      '${continueText(context)} ($seconds)';
}

/// Màn Welcome Back mặc định khi user quay lại app (placement `type: resume`
/// có `ad_type` khác `aoa`), làm theo base Android:
/// - Chân màn: native `native_welcome_back` (tắt / không có ad thì không có
///   native, màn vẫn hiện), cao tối đa 60% màn để không đẩy Continue ra ngoài.
/// - Mở màn mới tải native chân màn và quảng cáo của nút Continue. Nút quay
///   vòng trong lúc chờ (tối đa [adWait]), có native thì đếm ngược
///   [continueWait] (tính từ lúc mở màn) mới bấm được.
/// - Continue / Back: hiện quảng cáo theo `ad_type` của placement resume nếu
///   đã tải xong (không chờ thêm), xong thì đóng màn.
///
/// Sáng / tối theo `Theme.of(context).brightness` của app.
class AdWelcomeBackScreen extends StatefulWidget {
  const AdWelcomeBackScreen({
    required this.controller,
    required this.request,
    this.style = const AdWelcomeBackStyle(),
    super.key,
  });

  /// Chờ native chân màn và quảng cáo của Continue tải tối đa chừng này.
  static const adWait = Duration(seconds: 3);

  /// Đếm ngược trước khi bấm được Continue, khi có native chân màn.
  static const continueWait = Duration(seconds: 3);

  /// Phần chiều cao màn tối đa dành cho native chân màn.
  static const nativeMaxShare = 0.6;

  /// Chiều cao cố định phần đầu màn: ảnh, tiêu đề và nút Continue đè lên
  /// đáy ảnh (thiết kế 412 × 531). Phần trên native thấp hơn thì cuộn được.
  static const headerHeight = 531.0;

  final AdScenarioController controller;
  final AdResumeRequest request;
  final AdWelcomeBackStyle style;

  @override
  State<AdWelcomeBackScreen> createState() => _AdWelcomeBackScreenState();
}

class _AdWelcomeBackScreenState extends State<AdWelcomeBackScreen> {
  static const _lightImage = AssetImage(
    'assets/welcome_back/welcome_back_light.webp',
    package: 'core_ads',
  );
  static const _darkImage = AssetImage(
    'assets/welcome_back/welcome_back_dark.webp',
    package: 'core_ads',
  );

  /// Native chân màn; null khi tắt hoặc tải lỗi.
  AdScenarioStep? _native;

  /// Sáng / tối mà native chân màn đang tải theo.
  bool? _nativeDark;
  bool _nativeSettled = false;
  bool _continueAdSettled = false;

  /// Hết chờ quảng cáo (đã xong cả hai, hoặc quá [AdWelcomeBackScreen.adWait]).
  bool _adsSettled = false;
  int _secondsLeft = 0;
  bool _continuing = false;
  Timer? _adWaitTimer;
  Timer? _countdownTimer;

  bool get _canContinue => _adsSettled && _secondsLeft == 0 && !_continuing;

  @override
  void initState() {
    super.initState();
    // Config không có `native_welcome_back` thì màn không có native, không
    // báo lỗi cấu hình.
    const key = AdScript.welcomeBackNativeKey;
    final plan = widget.controller.script[key] == null
        ? null
        : widget.controller.resolve(key);
    _native = plan != null && plan.isEnabled ? plan.native : null;
    _nativeSettled = _native == null;
    _loadContinueAd();
    _adWaitTimer = Timer(AdWelcomeBackScreen.adWait, _settleAds);
    _countdown(
      _native == null ? Duration.zero : AdWelcomeBackScreen.continueWait,
      initial: true,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _followBrightness(Theme.of(context).brightness == Brightness.dark);
  }

  /// Native vẽ màu lúc tải: đổi sáng / tối khi màn đang mở thì bỏ ad đang có
  /// để tải lại theo màu mới. Gặp cả khi màn mở đúng lúc theme đang chuyển
  /// (vd vừa đổi chế độ tối của máy rồi quay lại app: MaterialApp đổi theme có
  /// hiệu ứng, nửa đầu vẫn là chế độ cũ). Template riêng có màu cố định, không
  /// tải lại.
  void _followBrightness(bool dark) {
    final previous = _nativeDark;
    _nativeDark = dark;
    final native = _native;
    if (previous == null ||
        previous == dark ||
        native == null ||
        native.placement.nativeStyle != null) {
      return;
    }
    // Sau khung hình này AdsNative đã nhận placement màu mới; CoreAds.clear
    // xoá ad cũ (huỷ lượt tải dở) và báo AdsNative tải lại.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _native == null || _nativeDark != dark) return;
      unawaited(CoreAds.clear(native.placement));
    });
  }

  @override
  void dispose() {
    _adWaitTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  /// Tải mọi bước của placement resume; chờ bước hiện đầu tiên (inter, hoặc
  /// native với `native_as_inter`). Native sau inter tải tiếp trong lúc inter
  /// hiện.
  void _loadContinueAd() {
    final plan = widget.request.plan;
    final first = plan.interstitial ?? plan.native ?? plan.appOpen;
    Future<AdResult<void>>? firstLoad;
    for (final step in plan.steps) {
      final loading = _load(step.placement);
      if (identical(step, first)) firstLoad = loading;
    }
    if (firstLoad == null) {
      _continueAdSettled = true;
      return;
    }
    unawaited(
      firstLoad.then((_) {
        _continueAdSettled = true;
        _checkAdsSettled();
      }),
    );
  }

  Future<AdResult<void>> _load(AdPlacement placement) async {
    try {
      return await CoreAds.load(placement);
    } catch (error) {
      return AdResult.failure(
        AdFailure.unknown('Could not load ${placement.key}', error),
      );
    }
  }

  void _onNativeVisible() {
    if (_nativeSettled) return;
    _nativeSettled = true;
    _checkAdsSettled();
  }

  void _onNativeFailed(AdFailure failure) {
    if (!mounted) return;
    setState(() {
      _native = null;
      _nativeSettled = true;
    });
    _checkAdsSettled();
  }

  void _checkAdsSettled() {
    if (_nativeSettled && _continueAdSettled) _settleAds();
  }

  void _settleAds() {
    _adWaitTimer?.cancel();
    if (_adsSettled || !mounted) return;
    setState(() => _adsSettled = true);
  }

  /// Đếm ngược như native toàn màn: số giây còn lại làm tròn lên, đổi số mỗi
  /// khi qua một mốc giây.
  void _countdown(Duration remaining, {bool initial = false}) {
    if (!mounted) return;
    final seconds = remaining <= Duration.zero
        ? 0
        : (remaining.inMilliseconds + 999) ~/ 1000;
    if (initial) {
      _secondsLeft = seconds;
    } else {
      setState(() => _secondsLeft = seconds);
    }
    if (seconds == 0) return;
    final hold = remaining - Duration(seconds: seconds - 1);
    _countdownTimer = Timer(hold, () => _countdown(remaining - hold));
  }

  void _onContinue() {
    if (!_canContinue) return;
    setState(() => _continuing = true);
    unawaited(widget.request.onContinue());
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = dark ? Colors.black : Colors.white;
    final overlay = dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: background,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _onContinue();
        },
        child: Scaffold(
          backgroundColor: background,
          body: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, constraints) => Column(
                children: [
                  Expanded(child: _header(dark)),
                  if (_native case final native?)
                    _bottomNative(
                      native,
                      dark: dark,
                      maxHeight:
                          constraints.maxHeight *
                          AdWelcomeBackScreen.nativeMaxShare,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Ảnh tràn lên dưới thanh trạng thái, cao cố định
  /// [AdWelcomeBackScreen.headerHeight]; tiêu đề và nút Continue đè lên đáy
  /// ảnh, trên dải chuyển màu. Phần trên native thấp hơn chừng đó (máy nhỏ,
  /// xoay ngang) thì cuộn được và mở ra ở cuối: thấy ngay tiêu đề và nút, phần
  /// trên ảnh bị che. Cao hơn thì để trống dưới ảnh.
  Widget _header(bool dark) {
    final style = widget.style;
    final image = dark
        ? style.darkImage ?? _darkImage
        : style.lightImage ?? _lightImage;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        // Cuộn ngược: mở ra ở cuối phần đầu.
        physics: ClampingScrollPhysics(),
        reverse: true,
        child: ConstrainedBox(
          // Thừa chỗ thì phần đầu vẫn sát mép trên, chỗ trống nằm dưới.
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: double.infinity,
              height: AdWelcomeBackScreen.headerHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image(
                    image: image,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _titleAndContinue(dark),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _titleAndContinue(bool dark) {
    final style = widget.style;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: dark ? _darkGradient : _lightGradient,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 32, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Một dòng như thiết kế; chữ dài (ngôn ngữ khác) thu nhỏ cho
            // vừa bề ngang thay vì xuống dòng.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                style.titleText(context),
                textAlign: TextAlign.center,
                softWrap: false,
                style: TextStyle(
                  fontFamily: 'Fredoka',
                  package: 'core_ads',
                  // Fredoka là font variable: độ đậm theo trục wght.
                  fontVariations: const [FontVariation.weight(700)],
                  fontSize: 50,
                  height: 48 / 50,
                  fontWeight: FontWeight.w700,
                  color: dark
                      ? const Color(0xFF6D9EFF)
                      : const Color(0xFF3375FA),
                ).merge(style.titleStyle),
              ),
            ),
            const SizedBox(height: 12),
            _continueButton(dark),
          ],
        ),
      ),
    );
  }

  Widget _continueButton(bool dark) {
    final style = widget.style;
    final textStyle = TextStyle(
      fontFamily: 'Nunito',
      package: 'core_ads',
      fontSize: 20,
      height: 24 / 20,
      fontWeight: FontWeight.w700,
      color: dark ? const Color(0xFFF9F9FA) : const Color(0xFF0D1018),
    ).merge(style.continueStyle);
    final color = textStyle.color!;
    final Widget child;
    if (!_adsSettled) {
      child = SizedBox.square(
        dimension: 24,
        child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
      );
    } else {
      child = Text(
        _secondsLeft > 0
            ? style.countdownText(context, _secondsLeft)
            : style.continueText(context),
        style: textStyle,
        textAlign: TextAlign.center,
      );
    }
    // Cao 48 như thiết kế; chữ phóng to (cài đặt trợ năng) thì nút cao theo
    // chữ thay vì cắt chữ — phần trên native cuộn được nên không bị tràn.
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: _canContinue ? _onContinue : null,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          foregroundColor: color,
          disabledForegroundColor: color,
          textStyle: textStyle,
        ),
        // Đang đếm ngược: nút mờ kèm số giây.
        child: Opacity(
          opacity: _adsSettled && _secondsLeft > 0 ? 0.5 : 1,
          child: child,
        ),
      ),
    );
  }

  Widget _bottomNative(
    AdScenarioStep native, {
    required bool dark,
    required double maxHeight,
  }) {
    final screen = MediaQuery.sizeOf(context);
    final height =
        NativeAdTemplate.forFactory(
          native.placement.nativeFactoryId,
        ).heightForScreen(screen.height, screenWidth: screen.width) ??
        360;
    return SizedBox(
      width: double.infinity,
      height: height.clamp(0, maxHeight).toDouble(),
      child: AdsNative(
        placement: _themedNative(native.placement, dark: dark),
        height: height.clamp(0, maxHeight).toDouble(),
        refreshRate: native.refreshRate,
        clearOnDispose: true,
        onVisible: _onNativeVisible,
        onFailed: _onNativeFailed,
      ),
    );
  }

  /// [placement] tô theo sáng / tối của màn như thiết kế (thẻ trắng / đen,
  /// nút xanh) khi template là template gốc. Template riêng trong `templates`
  /// (có style) giữ nguyên màu của nó. Native vẽ màu lúc tải: màn đóng thì xoá
  /// ad (`clearOnDispose`), lần mở sau tải lại theo chế độ lúc đó; đổi chế độ
  /// trong lúc màn đang mở thì tải lại ad theo màu mới ([_followBrightness]).
  static AdPlacement _themedNative(
    AdPlacement placement, {
    required bool dark,
  }) {
    if (placement.nativeStyle != null) return placement;
    return AdPlacement(
      key: placement.key,
      type: placement.type,
      preloadAfterShow: placement.preloadAfterShow,
      nativeFactoryId: placement.nativeFactoryId,
      nativeStyle: dark ? _darkNativeStyle : _lightNativeStyle,
    );
  }

  static final _lightNativeStyle = NativeAdStyle.fromJson(const {
    NativeAdStyleKeys.cardBackground: '#FFFFFF',
    NativeAdStyleKeys.cardStroke: '#E5E7EB',
    NativeAdStyleKeys.titleColor: '#1D1F26',
    NativeAdStyleKeys.bodyColor: '#6B7280',
    NativeAdStyleKeys.ctaBackground: '#3375FA',
  })!;

  static final _darkNativeStyle = NativeAdStyle.fromJson(const {
    NativeAdStyleKeys.cardBackground: '#000000',
    NativeAdStyleKeys.cardStroke: '#374151',
    NativeAdStyleKeys.titleColor: '#FFFFFF',
    NativeAdStyleKeys.bodyColor: '#D1D5DB',
    NativeAdStyleKeys.ctaBackground: '#225AE3',
  })!;

  static const _lightGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x00FFFFFF), Color(0xB8FFFFFF), Color(0xFFFFFFFF)],
    stops: [0, 0.34, 0.7649],
  );

  static const _darkGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x00261D5D), Color(0xFF20174C), Color(0xFF000000)],
    stops: [0, 0.4282, 1],
  );
}

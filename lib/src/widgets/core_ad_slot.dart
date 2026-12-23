import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../ads/banner/ads_banner.dart';
import '../ads/banner/banner_ad_config.dart';
import '../ads/native/ads_collapsible_native.dart';
import '../ads/native/ads_native.dart';
import '../ads/native/native_ad_template.dart';
import '../core/enums/ad_type.dart';
import '../core/results/ad_failure.dart';
import '../script/ad_scenario_controller.dart';
import '../script/ad_scenario_coordinator.dart';
import '../script/ad_script_diagnostics.dart';

/// Trạng thái quảng cáo của một [CoreAdSlot], báo qua
/// [CoreAdSlot.onStatusChanged].
///
/// App dùng để biết ô đã có kết quả chưa, vd nút Next của trang Onboarding chờ
/// native: [loaded], [shown], [unavailable] là đã có kết quả; [pending] chưa
/// tính là không có quảng cáo (như `onPending` của base Android).
enum AdSlotStatus {
  /// Quảng cáo chưa dùng được: package đang khởi tạo (hoặc khởi tạo lỗi, đang
  /// chờ thử lại), hoặc ô đang chờ màn chứa nó hiện mới tải. Dùng được thì ô
  /// tự tải và báo [loading].
  pending,

  /// Đang tải (lần đầu, thử lại sau lỗi hoặc refresh).
  loading,

  /// Tải xong, ad đang được vẽ vào ô.
  loaded,

  /// Native đã lên màn (`AdsNative.onVisible`): vào vùng nhìn thấy và view
  /// nền tảng đã vẽ nó (chờ tối đa 2 giây). Banner và native collapsible chỉ
  /// báo tới [loaded].
  shown,

  /// Ô không có quảng cáo: placement tắt / thiếu trong JSON, Premium, plan
  /// không vẽ inline được, tải lỗi, mất mạng hoặc chuỗi ID đang nghỉ sau
  /// no-fill. Ô tự thử lại sau lỗi (theo `refresh_rate`, hoặc khi có mạng lại)
  /// thì báo [loading] lần nữa.
  unavailable,
}

/// Renders one inline ad location according to the active Remote Config script.
///
/// The app places this widget only where an ad belongs. The package chooses
/// the format and returns an empty widget when that placement is disabled.
///
/// Mẫu native co giãn theo chiều rộng ô như `TemplateScaler` của base
/// Android: số đo của mẫu là cỡ ở ô rộng 360, ô hẹp thì cả mẫu nhỏ đi, tablet
/// to lên (tối đa 1,5 lần), máy ngang giữ cỡ như máy dọc. Chiều cao native:
/// lấy [nativeHeight] hoặc chiều cao của template (Tiny, Small, Card nhân theo
/// cùng tỉ lệ), rồi với layout có media co giãn (Big, LanguageStart, Collap
/// mở rộng):
/// - không cao hơn chỗ trống khi ô bị giới hạn chiều cao, vd
///   `Column(children: [nội dung, nút, Flexible(child: CoreAdSlot(...))])`,
///   để native không đẩy nút ra ngoài màn: media co tới 120, rồi cả mẫu thu
///   nhỏ tới 70%, rồi media co tiếp tới 40, như `AdFitFrame` của base;
/// - Collap mở rộng không cao quá 75% màn;
/// - không thấp hơn phần cố định + media 120 khi còn chỗ.
///
/// Chỗ trống nhỏ hơn cả mức mẫu thu nhỏ hết cỡ
/// (`NativeAdTemplate.fitMinHeight`) thì native giữ mức đó, phần đáy bị cắt.
/// Đặt trong `Column` không bọc `Flexible` (hoặc trong danh sách cuộn) thì ô
/// không bị giới hạn và giữ chiều cao của template.
class CoreAdSlot extends StatefulWidget {
  const CoreAdSlot({
    required this.controller,
    required this.placementKey,
    super.key,
    this.template,
    this.nativeHeight,
    this.collapsedNativeHeight,
    this.bannerConfig = const BannerAdConfig.anchoredAdaptive(),
    this.expanded,
    this.closeButton,
    this.onCollapsed,
    this.onStatusChanged,
    this.safeAreaTop = false,
    this.safeAreaBottom = true,
  });

  final AdScenarioController controller;
  final String placementKey;

  /// Template của màn này trong `templates` của placement, theo tên template
  /// hoặc `desc`. Null dùng template chính (`template`).
  final String? template;

  /// Overrides the height suggested by the selected native factory.
  ///
  /// Native có media co giãn (Big, Collap mở rộng) không thấp hơn
  /// `NativeAdTemplate.minHeight` (media tối thiểu 120), kể cả khi số này nhỏ
  /// hơn. Ô bị giới hạn chiều cao (vd bọc trong `Flexible`) thì native thấp
  /// xuống vừa chỗ trống, cũng không dưới mức đó; xem [CoreAdSlot].
  final double? nativeHeight;

  /// Overrides the height suggested by the collapsed native factory.
  final double? collapsedNativeHeight;

  /// Cấu hình banner của app (kích thước). Mặc định banner adaptive rộng bằng
  /// ô, cho cả `banner` lẫn `banner_collapsible`, như base Android
  /// (`BannerAds.kt`). Với `banner_collapsible`, hướng neo lấy theo
  /// `collapsible_position` của config, không theo
  /// `bannerConfig.collapsiblePosition`; app đặt slot ở đầu hay chân màn hình
  /// theo `plan.collapsiblePosition`.
  final BannerAdConfig bannerConfig;
  final bool? expanded;
  final Widget? closeButton;
  final VoidCallback? onCollapsed;

  /// Báo mỗi khi [AdSlotStatus] của ô đổi, kể cả trạng thái đầu tiên. Gọi
  /// ngoài lượt build (sau khung hình nếu đổi trong lúc dựng), nên app gọi
  /// `setState` trong này được. Nhiều lần đổi trong một khung hình chỉ báo
  /// trạng thái cuối.
  final ValueChanged<AdSlotStatus>? onStatusChanged;

  /// Whether to avoid the top system inset around the inline ad.
  final bool safeAreaTop;

  /// Whether to avoid the bottom system inset around the inline ad.
  final bool safeAreaBottom;

  @override
  State<CoreAdSlot> createState() => _CoreAdSlotState();
}

class _CoreAdSlotState extends State<CoreAdSlot> with WidgetsBindingObserver {
  final Set<String> _reportedInvalidPlans = {};

  /// Ô được dựng lúc quảng cáo chưa dùng được (đang khởi tạo, hoặc khởi tạo
  /// lỗi và đang chờ thử lại). Khi dùng được, ô chỉ tải lúc màn chứa nó đang
  /// hiện; màn nằm dưới trong stack, tab bị ẩn, app ở nền thì chờ tới khi hiện.
  bool _waitUntilShowing = false;

  /// Trạng thái mới nhất và trạng thái đã báo cho app.
  AdSlotStatus? _status;
  AdSlotStatus? _reportedStatus;
  bool _statusReportScheduled = false;

  /// Ad đang dựng trong ô (revision, placement, kiểu). Đổi thì ô bắt đầu
  /// một lượt tải mới: báo [AdSlotStatus.loading].
  Object? _adIdentity;

  @override
  void initState() {
    super.initState();
    _waitUntilShowing = !widget.controller.isInitialized;
    widget.controller.addListener(_onScenarioChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant CoreAdSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onScenarioChanged);
      widget.controller.addListener(_onScenarioChanged);
      if (!widget.controller.isInitialized) _waitUntilShowing = true;
    }
    // App vừa gắn callback: báo trạng thái hiện tại.
    final status = _status;
    if (oldWidget.onStatusChanged == null && status != null) {
      _setStatus(status);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onScenarioChanged);
    super.dispose();
  }

  void _onScenarioChanged() => setState(() {});

  /// Ghi trạng thái; đang trong lượt build thì báo sau khung hình.
  void _setStatus(AdSlotStatus status) {
    _status = status;
    if (widget.onStatusChanged == null || status == _reportedStatus) return;
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      _reportStatus();
      return;
    }
    if (_statusReportScheduled) return;
    _statusReportScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _statusReportScheduled = false;
      _reportStatus();
    });
  }

  void _reportStatus() {
    final status = _status;
    if (!mounted || status == null || status == _reportedStatus) return;
    _reportedStatus = status;
    widget.onStatusChanged?.call(status);
  }

  /// Ô không dựng ad: lần dựng ad sau là một lượt tải mới.
  Widget _noAd(AdSlotStatus status) {
    _adIdentity = null;
    _setStatus(status);
    return const SizedBox.shrink();
  }

  void _onAdLoading() => _setStatus(AdSlotStatus.loading);
  void _onAdLoaded() => _setStatus(AdSlotStatus.loaded);
  void _onAdVisible() => _setStatus(AdSlotStatus.shown);
  void _onAdFailed(AdFailure _) => _setStatus(AdSlotStatus.unavailable);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_waitUntilShowing && state == AppLifecycleState.resumed) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.controller.isInitialized) return _noAd(AdSlotStatus.pending);
    if (_waitUntilShowing) {
      if (!_isHostShowing(context)) return _noAd(AdSlotStatus.pending);
      _waitUntilShowing = false;
    }
    final plan = widget.controller.resolve(
      widget.placementKey,
      template: widget.template,
    );
    if (!plan.isEnabled) return _noAd(AdSlotStatus.unavailable);
    if (!_canRenderInline(plan)) {
      _hideInvalidPlan(plan);
      return _noAd(AdSlotStatus.unavailable);
    }
    final identity = (
      widget.controller.revision,
      plan.key,
      plan.inlineMode,
      plan.steps.map((step) => step.placement.key).join(','),
    );
    if (identity != _adIdentity) {
      _adIdentity = identity;
      _setStatus(AdSlotStatus.loading);
    }
    final screenSize = MediaQuery.sizeOf(context);
    return _withSafeArea(
      LayoutBuilder(
        builder: (context, constraints) => _inlineAd(
          plan,
          screenSize,
          constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : screenSize.width,
          constraints.maxHeight,
        ),
      ),
    );
  }

  Widget _inlineAd(
    AdScenarioPlan plan,
    Size screenSize,
    double slotWidth,
    double maxHeight,
  ) {
    final nativeStep = switch (plan.inlineMode) {
      AdInlineMode.native || AdInlineMode.collapsibleNative => plan.native,
      null when plan.steps.single.placement.type == AdType.native =>
        plan.steps.single,
      _ => null,
    };
    final nativeHeight = nativeStep == null
        ? null
        : _nativeHeight(
            nativeStep,
            screenSize,
            slotWidth,
            maxHeight,
            collapsible: plan.inlineMode == AdInlineMode.collapsibleNative,
          );
    final Widget ad = switch (plan.inlineMode) {
      AdInlineMode.banner => AdsBanner(
        placement: plan.banner!.placement,
        config: widget.bannerConfig,
        refreshRate: plan.banner!.refreshRate,
        onLoaded: _onAdLoaded,
        onFailed: _onAdFailed,
      ),
      AdInlineMode.adMobCollapsibleBanner => AdsBanner(
        placement: plan.banner!.placement,
        // Hướng neo theo `collapsible_position` của config; app đặt slot ở
        // đầu hay chân màn hình theo cùng giá trị (`plan.collapsiblePosition`).
        config: widget.bannerConfig.withCollapsible(
          true,
          position: plan.banner!.collapsiblePosition,
        ),
        refreshRate: plan.banner!.refreshRate,
        onLoaded: _onAdLoaded,
        onFailed: _onAdFailed,
      ),
      AdInlineMode.native => AdsNative(
        placement: plan.native!.placement,
        height: nativeHeight!,
        refreshRate: plan.native!.refreshRate,
        onLoading: _onAdLoading,
        onLoaded: _onAdLoaded,
        onVisible: _onAdVisible,
        onFailed: _onAdFailed,
      ),
      AdInlineMode.collapsibleNative => AdsCollapsibleNative(
        nativePlacement: plan.native!.placement,
        collapsedFactoryId: widget.controller.collapsedNativeFactoryId,
        nativeHeight: nativeHeight!,
        nativeRefreshRate: plan.native!.refreshRate,
        collapsedNativeHeight: widget.collapsedNativeHeight,
        openAd: plan.native!.collapseOpenAd,
        collapsedAlignment: _collapsedAlignment(plan),
        expanded: widget.expanded,
        closeButton: widget.closeButton,
        onCollapsed: widget.onCollapsed,
        onNativeLoaded: _onAdLoaded,
        onNativeFailed: _onAdFailed,
        nativeClearOnDispose: false,
        bannerClearOnDispose: false,
      ),
      null => _singleFormatAd(plan.steps.single, nativeHeight),
    };
    if (nativeHeight == null || nativeHeight <= maxHeight) return ad;
    // Chỗ trống nhỏ hơn cả mức mẫu thu nhỏ hết cỡ: giữ native ở mức đó, cắt
    // phần đáy.
    // Ô vẫn chỉ cao bằng chỗ trống (thu gọn thì thấp hơn); phần tràn bị cắt.
    return UnconstrainedBox(
      constrainedAxis: Axis.horizontal,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.hardEdge,
      child: ad,
    );
  }

  /// Màn chứa ô đang hiện: app ở foreground, route trên cùng, không phải tab
  /// bị ẩn (`IndexedStack`, `Visibility`), ticker bật, không nằm trong
  /// [Offstage]. Các phép tra cứu đều chạy để ô dựng lại khi chúng đổi (pop về,
  /// đổi tab); app quay lại foreground thì nhận qua [didChangeAppLifecycleState].
  bool _isHostShowing(BuildContext context) {
    final routeIsCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    final visible = Visibility.of(context);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final appResumed =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (!routeIsCurrent || !tickerEnabled || !visible || !appResumed) {
      return false;
    }

    var offstage = false;
    context.visitAncestorElements((element) {
      if (element.widget case Offstage(offstage: true)) {
        offstage = true;
        return false;
      }
      return true;
    });
    return !offstage;
  }

  Widget _withSafeArea(Widget ad) => SafeArea(
    top: widget.safeAreaTop,
    bottom: widget.safeAreaBottom,
    child: KeyedSubtree(key: ValueKey(widget.controller.revision), child: ad),
  );

  Widget _singleFormatAd(AdScenarioStep step, double? nativeHeight) {
    return switch (step.placement.type) {
      AdType.banner => AdsBanner(
        placement: step.placement,
        config: widget.bannerConfig,
        onLoaded: _onAdLoaded,
        onFailed: _onAdFailed,
      ),
      AdType.native => AdsNative(
        placement: step.placement,
        height: nativeHeight!,
        refreshRate: step.refreshRate,
        onLoading: _onAdLoading,
        onLoaded: _onAdLoaded,
        onVisible: _onAdVisible,
        onFailed: _onAdFailed,
      ),
      _ => const SizedBox.shrink(),
    };
  }

  /// `collapsible_position`: thu gọn về mép trên / dưới của khung ban đầu; app
  /// đặt slot ở cùng phía màn hình.
  Alignment _collapsedAlignment(AdScenarioPlan plan) =>
      plan.collapsiblePosition == AdCollapsiblePosition.top
      ? Alignment.topCenter
      : Alignment.bottomCenter;

  bool _canRenderInline(AdScenarioPlan plan) => switch (plan.inlineMode) {
    AdInlineMode.banner ||
    AdInlineMode.adMobCollapsibleBanner => plan.banner != null,
    AdInlineMode.native || AdInlineMode.collapsibleNative =>
      plan.native != null && _isInlineNative(plan.native!),
    null =>
      plan.steps.length == 1 &&
          (plan.steps.single.placement.type == AdType.native &&
                  _isInlineNative(plan.steps.single) ||
              plan.steps.single.placement.type == AdType.banner) &&
          plan.steps.single.branch != 'native_inter',
  };

  bool _isInlineNative(AdScenarioStep step) =>
      NativeAdTemplate.forFactory(
        step.placement.nativeFactoryId,
      ).skeletonKind !=
      NativeAdSkeletonKind.full;

  void _hideInvalidPlan(AdScenarioPlan plan) {
    final reportKey = '${widget.controller.revision}:${plan.key}';
    if (_reportedInvalidPlans.add(reportKey)) {
      logAdScriptError(
        plan.key,
        'CoreAdSlot cannot render this plan inline; use showFullscreenAds for '
        'fullscreen ads or check this placement config',
        action: 'inline ad hidden',
      );
    }
  }

  /// Chiều cao native, xem [CoreAdSlot] và `NativeAdTemplate.slotHeight`.
  /// [collapsible]: Collap mở rộng không cao quá
  /// [AdsCollapsibleNative.maxScreenShare] màn.
  double _nativeHeight(
    AdScenarioStep step,
    Size screenSize,
    double slotWidth,
    double maxHeight, {
    required bool collapsible,
  }) {
    final template = NativeAdTemplate.forFactory(
      step.placement.nativeFactoryId,
    );
    return template.slotHeight(
          screen: screenSize,
          slotWidth: slotWidth,
          preferred: widget.nativeHeight,
          mediaHeight: step.placement.nativeStyle?.mediaHeight,
          maxHeight: collapsible
              ? math.min(
                  maxHeight,
                  screenSize.height * AdsCollapsibleNative.maxScreenShare,
                )
              : maxHeight,
        ) ??
        360;
  }
}

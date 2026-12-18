import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../ads/banner/ads_banner.dart';
import '../ads/banner/banner_ad_config.dart';
import '../ads/native/ads_collapsible_native.dart';
import '../ads/native/ads_native.dart';
import '../ads/native/native_ad_template.dart';
import '../core/enums/ad_type.dart';
import '../script/ad_scenario_controller.dart';
import '../script/ad_scenario_coordinator.dart';
import '../script/ad_script_diagnostics.dart';

/// Renders one inline ad location according to the active Remote Config script.
///
/// The app places this widget only where an ad belongs. The package chooses
/// the format and returns an empty widget when that placement is disabled.
///
/// Chiều cao native: lấy [nativeHeight] hoặc chiều cao của template, rồi
/// - không cao hơn chỗ trống khi ô bị giới hạn chiều cao, vd
///   `Column(children: [nội dung, nút, Flexible(child: CoreAdSlot(...))])`,
///   để native không đẩy nút ra ngoài màn; phần bị bớt nằm ở media;
/// - không thấp hơn phần cố định + media 120 (layout có media co giãn). Chỗ
///   trống nhỏ hơn mức này thì native giữ mức này và phần đáy bị cắt, như
///   `AdFitFrame` của base Android.
///
/// Đặt trong `Column` không bọc `Flexible` (hoặc trong danh sách cuộn) thì ô
/// không bị giới hạn và giữ chiều cao của template như trước.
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
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onScenarioChanged);
    super.dispose();
  }

  void _onScenarioChanged() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_waitUntilShowing && state == AppLifecycleState.resumed) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.controller.isInitialized) return const SizedBox.shrink();
    if (_waitUntilShowing) {
      if (!_isHostShowing(context)) return const SizedBox.shrink();
      _waitUntilShowing = false;
    }
    final plan = widget.controller.resolve(
      widget.placementKey,
      template: widget.template,
    );
    if (!plan.isEnabled) return const SizedBox.shrink();
    if (!_canRenderInline(plan)) {
      return _hideInvalidPlan(plan);
    }
    final screenSize = MediaQuery.sizeOf(context);
    return _withSafeArea(
      LayoutBuilder(
        builder: (context, constraints) =>
            _inlineAd(plan, screenSize, constraints.maxHeight),
      ),
    );
  }

  Widget _inlineAd(AdScenarioPlan plan, Size screenSize, double maxHeight) {
    final nativeStep = switch (plan.inlineMode) {
      AdInlineMode.native || AdInlineMode.collapsibleNative => plan.native,
      null when plan.steps.single.placement.type == AdType.native =>
        plan.steps.single,
      _ => null,
    };
    final nativeHeight = nativeStep == null
        ? null
        : _nativeHeight(nativeStep, screenSize, maxHeight);
    final Widget ad = switch (plan.inlineMode) {
      AdInlineMode.banner => AdsBanner(
        placement: plan.banner!.placement,
        config: widget.bannerConfig,
        refreshRate: plan.banner!.refreshRate,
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
      ),
      AdInlineMode.native => AdsNative(
        placement: plan.native!.placement,
        height: nativeHeight!,
        refreshRate: plan.native!.refreshRate,
      ),
      AdInlineMode.collapsibleNative => AdsCollapsibleNative(
        nativePlacement: plan.native!.placement,
        collapsedFactoryId: widget.controller.collapsedNativeFactoryId,
        nativeHeight: nativeHeight!,
        nativeRefreshRate: plan.native!.refreshRate,
        collapsedNativeHeight: widget.collapsedNativeHeight,
        collapseClickCounts: plan.native!.collapseClickCounts,
        collapsedAlignment: _collapsedAlignment(plan),
        expanded: widget.expanded,
        closeButton: widget.closeButton,
        onCollapsed: widget.onCollapsed,
        nativeClearOnDispose: false,
        bannerClearOnDispose: false,
      ),
      null => _singleFormatAd(plan.steps.single, nativeHeight),
    };
    if (nativeHeight == null || nativeHeight <= maxHeight) return ad;
    // Chỗ trống nhỏ hơn mức tối thiểu: giữ native ở mức đó, cắt phần đáy.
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
      ),
      AdType.native => AdsNative(
        placement: step.placement,
        height: nativeHeight!,
        refreshRate: step.refreshRate,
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

  Widget _hideInvalidPlan(AdScenarioPlan plan) {
    final reportKey = '${widget.controller.revision}:${plan.key}';
    if (_reportedInvalidPlans.add(reportKey)) {
      logAdScriptError(
        plan.key,
        'CoreAdSlot cannot render this plan inline; use showFullscreenAds for '
        'fullscreen ads or check this placement config',
        action: 'inline ad hidden',
      );
    }
    return const SizedBox.shrink();
  }

  /// Chiều cao native: ưu tiên [CoreAdSlot.nativeHeight] rồi chiều cao
  /// template. Layout có media co giãn thì không cao hơn [maxHeight] (chỗ
  /// trống) và không thấp hơn mức tối thiểu; mức tối thiểu thắng khi hai giới
  /// hạn chồng nhau. Layout khác (Small, Tiny, Card, factory riêng) có nội
  /// dung cố định nên giữ nguyên chiều cao.
  double _nativeHeight(AdScenarioStep step, Size screenSize, double maxHeight) {
    final template = NativeAdTemplate.forFactory(
      step.placement.nativeFactoryId,
    );
    final preferred =
        widget.nativeHeight ??
        template.heightForScreen(
          screenSize.height,
          screenWidth: screenSize.width,
        ) ??
        360;
    final floor = template.minHeight();
    if (floor == null) return preferred;
    return math.max(math.min(preferred, maxHeight), floor);
  }
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/scheduler.dart' show SchedulerPhase;

import '../../app_ads.dart';

import '../../ads/banner/ads_banner.dart';
import '../../ads/banner/banner_ad_config.dart';
import '../ad_host_showing.dart';
import '../exclusive_ad_mount.dart'
    show AdMountAcquiredNotification, AdPlacementUsers, ExclusiveAdMount;
import '../../core/config/ad_placement.dart';
import '../../core/events/ad_click_signal.dart';
import '../../core/enums/ad_type.dart';
import '../../core/results/ad_failure.dart';
import '../../core/network/ads_network.dart';
import 'ads_native.dart';
import 'collapse_open_ad.dart';
import 'native_ad_collapse_button.dart';
import 'native_ad_close_button.dart';
import 'native_ad_collapse_service.dart';
import 'native_ad_shimmer.dart';
import 'native_ad_template.dart';
import 'native_ad_type.dart';

/// Hiển thị native ad và cho phép thu gọn thành banner hoặc native nhỏ.
///
/// Ad ở trạng thái mở rộng được tải qua [AdsNative]. Khi thu gọn, widget chuyển
/// sang [bannerPlacement] hoặc [collapsedNativePlacement] và tải ad tương ứng.
/// Nếu không có cả hai, widget giữ nguyên native ad của [nativePlacement] và
/// đổi layout native tại chỗ, không tải lại khi thu gọn hoặc mở rộng.
/// Tới [nativeRefreshRate] (tính từ lúc native hiện), widget tải native mới và
/// mở rộng lại, kể cả khi đang thu gọn. Chỉ tải khi màn đang hiện (xem
/// [isAdHostShowing]): tới hạn lúc màn bị che hay app ở nền thì chờ, màn hiện
/// lại mới tải. Với [bannerPlacement], native không
/// tải được thì widget hiện luôn banner và thử native lại ở lần refresh sau.
/// Không có [bannerPlacement] (và không có [nativeError] / [nativeErrorBuilder]
/// / [showRetryButton]) thì native lỗi hoặc bị tắt làm khung co về cao 0;
/// [AdsNative] vẫn nằm trong cây để tự thử lại theo [nativeRefreshRate], tải
/// được thì khung mở rộng lại.
///
/// Khi dùng chung native của [nativePlacement] (không có placement thu gọn),
/// mỗi widget giữ trạng thái thu gọn / mở rộng riêng, và native view đổi layout
/// theo widget đang hiện nó: lúc ad về một chỗ (mở màn, Back về, đổi tab),
/// view được đưa về trạng thái của chỗ đó trước khi gắn lại. Widget cuối cùng
/// dùng view bị huỷ mà ad còn trong cache thì view về layout mở rộng.
///
/// Nút collapse mở quảng cáo theo [openAd] (xem [CollapseOpenAdPolicy]): kịch
/// bản ads truyền `open_ad_on_clicks` (file version 1) hoặc
/// `open_ad_click_from` / `open_ad_percent` / `open_ad_percent_step` (version
/// 2). Lượt bấm nút collapse được chọn mở quảng cáo thì nút bỏ qua pointer: ad
/// native bên dưới nhận lượt bấm và widget vẫn mở rộng; lượt khác thì widget
/// thu gọn và gọi [onCollapsed].
///
/// - Version 1: đếm mọi lượt bấm nút collapse khi native đang mở rộng (cả lượt
///   đi xuống native), trong vòng đời widget; đặt lại khi đổi native placement
///   hoặc tạo widget mới. Ví dụ `open_ad_on_clicks = [2]`: lần 1 thu gọn; sau
///   khi mở rộng lại, lần 2 đi xuống native; lần 3 thu gọn.
/// - Version 2: bộ đếm theo vị trí, giữ trong phiên app; native của widget
///   được bấm (thẻ, CTA) cũng làm bộ đếm về 0.
class AdsCollapsibleNative extends StatefulWidget {
  /// Creates a collapsible native ad.
  const AdsCollapsibleNative({
    required this.nativePlacement,
    super.key,
    this.bannerPlacement,
    this.collapsedNativePlacement,
    this.collapsedFactoryId,
    this.nativeLoading,
    this.nativeError,
    this.nativeErrorBuilder,
    this.bannerLoading,
    this.bannerError,
    this.bannerErrorBuilder,
    this.bannerConfig = const BannerAdConfig.banner(),
    this.bannerBackgroundColor,
    this.width = double.infinity,
    this.nativeHeight = 120,
    this.nativeRefreshRate,
    this.collapsedNativeHeight,
    this.collapsedAlignment = Alignment.bottomCenter,
    this.closeButton,
    this.expanded,
    this.nativeClearOnDispose = true,
    this.bannerClearOnDispose = true,
    this.showRetryButton = false,
    this.onNativeLoaded,
    this.onNativeFailed,
    this.onBannerLoaded,
    this.onBannerFailed,
    this.onCollapsed,
    this.openAd = CollapseOpenAdPolicy.off,
  });

  /// Native placement shown while expanded.
  final AdPlacement nativePlacement;

  /// Banner placement shown after collapse for `enable=2`.
  final AdPlacement? bannerPlacement;

  /// Small native placement shown after collapse for `enable=4`.
  /// Khi bỏ trống cùng [bannerPlacement], widget dùng ad unit của native lớn.
  final AdPlacement? collapsedNativePlacement;

  /// Factory nhỏ mặc định khi factory lớn không định nghĩa layout thu gọn.
  final String? collapsedFactoryId;

  /// Widget shown while the native ad is loading.
  final Widget? nativeLoading;

  /// Widget shown when the native ad fails to load.
  final Widget? nativeError;

  /// Builder shown when the native ad fails to load.
  final Widget Function(BuildContext context, VoidCallback retry)?
  nativeErrorBuilder;

  /// Widget shown while the fallback banner is loading.
  final Widget? bannerLoading;

  /// Widget shown when the fallback banner fails to load.
  final Widget? bannerError;

  /// Builder shown when the fallback banner fails to load.
  final Widget Function(BuildContext context, VoidCallback retry)?
  bannerErrorBuilder;

  /// Banner configuration used while collapsed.
  final BannerAdConfig bannerConfig;

  ///
  final Color? bannerBackgroundColor;

  /// Expanded widget width.
  final double width;

  /// Expanded native ad height; không cao quá [maxScreenShare] chiều cao màn.
  final double nativeHeight;

  /// Native mở rộng cao tối đa chừng này chiều cao màn, như
  /// `NativeCollapseAd.LARGE_MAX_SHARE` của base Android: máy ngang không bị
  /// native che gần hết màn (mẫu tự thu nhỏ cho vừa).
  static const maxScreenShare = 0.75;

  /// Chu kỳ tải lại native, tính từ lúc native hiện; tới hạn thì tải native
  /// mới và mở rộng lại, kể cả khi đang thu gọn.
  final Duration? nativeRefreshRate;

  /// Height of the small native shown after collapse; defaults to its factory height.
  final double? collapsedNativeHeight;

  /// Alignment for the collapsed banner inside the original native ad bounds.
  final AlignmentGeometry collapsedAlignment;

  /// Custom collapse button shown at the top-right of the native ad.
  final Widget? closeButton;

  /// Whether the native ad is expanded.
  ///
  /// When this value changes, the widget syncs its internal expanded state.
  /// The close button can still collapse the ad locally.
  final bool? expanded;

  /// Whether the native ad is cleared when its widget is disposed.
  final bool nativeClearOnDispose;

  /// Whether the banner ad is cleared when its widget is disposed.
  final bool bannerClearOnDispose;

  /// Whether child ad widgets show their default retry button.
  final bool showRetryButton;

  /// Called when the native ad loads.
  final VoidCallback? onNativeLoaded;

  /// Called when the native ad fails to load.
  final void Function(AdFailure failure)? onNativeFailed;

  /// Called when the fallback banner loads.
  final VoidCallback? onBannerLoaded;

  /// Called when the fallback banner fails to load.
  final void Function(AdFailure failure)? onBannerFailed;

  /// Called when the user collapses the native ad.
  final VoidCallback? onCollapsed;

  /// Nút collapse mở trang quảng cáo thay vì thu gọn (`open_ad_*`).
  final CollapseOpenAdPolicy openAd;

  @override
  State<AdsCollapsibleNative> createState() => _AdsCollapsibleNativeState();
}

class _AdsCollapsibleNativeState extends State<AdsCollapsibleNative>
    with WidgetsBindingObserver {
  bool _expanded = true;
  bool _showCollapseButton = false;
  bool _nativeReady = false;

  /// Native lỗi / bị tắt; xoá khi tải được ad.
  bool _nativeFailed = false;

  /// Chỗ gắn ad trong cây con đã nhận view gần nhất (xem [_holdsView]).
  Object? _viewMount;
  StreamSubscription<String>? _adClicks;

  /// Bộ đếm `open_ad_on_clicks` (version 1) của widget này.
  CollapseOpenAdCounter _clickListCounter = CollapseOpenAdCounter();
  final GlobalKey _closeButtonKey = GlobalKey();
  final Set<int> _ignoredPointers = <int>{};

  /// Đã hiện 1 native: lần tải sau là refresh.
  bool _loadedOnce = false;

  /// Lúc native đang có bắt đầu hiện, để tính hạn refresh khi thu gọn sang
  /// placement khác.
  DateTime? _nativeVisibleAt;

  /// Hạn refresh khi đang thu gọn sang banner / native nhỏ (native lớn không
  /// còn trên màn nên không tự đếm).
  Timer? _collapsedRefreshTimer;

  /// Hạn refresh lúc thu gọn tới khi màn không hiện: refresh khi màn hiện lại.
  bool _collapsedRefreshDue = false;

  CollapseOpenAdCounter get _openAdCounter => widget.openAd.usesClickList
      ? _clickListCounter
      : CollapseOpenAdCounter.of(
          widget.openAd.counterKey ?? widget.nativePlacement.key,
        );

  bool get _ignoreNextCollapseTap =>
      _openAdCounter.nextTapOpensAd(widget.openAd);

  bool get _reuseExpandedPlacement =>
      widget.bannerPlacement == null && widget.collapsedNativePlacement == null;

  /// Native lỗi mà không có banner dự phòng hay UI lỗi: khung co về 0 thay vì
  /// để trống bằng chiều cao mở rộng. Đang thu gọn sang native nhỏ riêng thì
  /// không ẩn, vì native nhỏ là ad khác.
  bool get _hideFailedNative =>
      _nativeFailed &&
      (_expanded || _reuseExpandedPlacement) &&
      widget.bannerPlacement == null &&
      widget.nativeError == null &&
      widget.nativeErrorBuilder == null &&
      !widget.showRetryButton;

  bool get _isIosCollap1 =>
      defaultTargetPlatform == TargetPlatform.iOS &&
      widget.nativePlacement.nativeFactoryId ==
          NativeAdType.collap1Expanded.factoryId;

  bool get _useCloseButton =>
      _isIosCollap1 ||
      (defaultTargetPlatform == TargetPlatform.android &&
          widget.nativePlacement.nativeFactoryId ==
              NativeAdType.collap2Expanded.factoryId);

  Widget _buildCollapseControl() => _useCloseButton
      ? NativeAdCloseButton(
          key: _closeButtonKey,
          onPressed: _collapse,
          dimension: 40,
          // iOS Collap1: nút X cùng cỡ nút thu gọn của Collap2.
          circleDimension: _isIosCollap1
              ? NativeAdCollapseButton.circleDimension
              : 28,
          child: widget.closeButton,
        )
      : NativeAdCollapseButton(
          key: _closeButtonKey,
          onPressed: _collapse,
          child: widget.closeButton,
        );

  AdPlacement get _collapsedNativePlacement {
    final expanded = widget.nativePlacement;
    return widget.collapsedNativePlacement ??
        AdPlacement(
          key: expanded.key,
          type: AdType.native,
          nativeFactoryId:
              NativeAdTemplate.forFactory(
                expanded.nativeFactoryId,
              ).collapsedFactoryId ??
              widget.collapsedFactoryId ??
              (Platform.isAndroid
                  ? NativeAdType.tiny1.factoryId
                  : NativeAdType.small1.factoryId),
        );
  }

  /// Chiều cao dải thu gọn; dải nhân theo chiều rộng ô [slotWidth] như mẫu
  /// native (xem `NativeAdType.resolveHeight`).
  double _collapsedHeight(BuildContext context, double slotWidth) {
    if (widget.collapsedNativeHeight case final height?) return height;
    final size = MediaQuery.maybeSizeOf(context);
    return NativeAdTemplate.forFactory(
          _collapsedNativePlacement.nativeFactoryId,
        ).heightForScreen(
          size?.height ?? 0,
          screenWidth: size?.width,
          slotWidth: slotWidth.isFinite ? slotWidth : size?.width,
        ) ??
        60;
  }

  @override
  void initState() {
    super.initState();
    assert(
      widget.nativePlacement.type == AdType.native,
      'nativePlacement must use AdType.native',
    );
    assert(
      widget.bannerPlacement == null || widget.collapsedNativePlacement == null,
      'Provide at most one collapsed placement',
    );
    assert(
      widget.bannerPlacement == null ||
          widget.bannerPlacement!.type == AdType.banner,
    );
    assert(
      widget.collapsedNativePlacement == null ||
          widget.collapsedNativePlacement!.type == AdType.native,
    );
    _expanded = widget.expanded ?? true;
    if (_reuseExpandedPlacement) _addSharedViewUser(widget.nativePlacement.key);
    _syncCollapseLayout();
    WidgetsBinding.instance.addObserver(this);
    _adClicks = AdClickSignal.stream.listen(_onAdClicked);
  }

  /// Native của widget được bấm (thẻ, CTA, hay lượt bấm nút collapse đi
  /// xuống native): trang quảng cáo mở nên version 2 đếm lại từ đầu.
  void _onAdClicked(String placementKey) {
    if (!mounted ||
        !widget.openAd.isEnabled ||
        placementKey != widget.nativePlacement.key) {
      return;
    }
    setState(() => _openAdCounter.onAdClicked(widget.openAd));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Luôn gọi để nghe route / ticker: màn hiện lại thì hàm này chạy lại.
    if (isAdHostShowing(context) && _collapsedRefreshDue) {
      unawaited(_refresh());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _collapsedRefreshDue) {
      unawaited(_refresh());
    }
  }

  @override
  void dispose() {
    unawaited(_adClicks?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    _collapsedRefreshTimer?.cancel();
    if (_reuseExpandedPlacement) {
      // AdsNative con đã bị huỷ trước widget này: ad chỉ rời cache khi
      // nativeClearOnDispose và không còn widget nào dùng placement.
      _releaseSharedView(
        widget.nativePlacement,
        adKept:
            !widget.nativeClearOnDispose ||
            AdPlacementUsers.count(widget.nativePlacement) > 0,
      );
    }
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AdsCollapsibleNative oldWidget) {
    super.didUpdateWidget(oldWidget);

    final expanded = widget.expanded;
    if (expanded != null && expanded != oldWidget.expanded) {
      final changed = expanded != _expanded;
      _expanded = expanded;
      _showCollapseButton = _reuseExpandedPlacement && expanded && _nativeReady;
      if (changed) _syncCollapseLayoutAfterResize();
      if (expanded) {
        _collapsedRefreshTimer?.cancel();
      } else if (changed) {
        _startCollapsedRefresh();
      }
    }
    final oldReuse =
        oldWidget.bannerPlacement == null &&
        oldWidget.collapsedNativePlacement == null;
    if (oldWidget.nativePlacement != widget.nativePlacement ||
        oldReuse != _reuseExpandedPlacement) {
      if (oldReuse) {
        // AdsNative con chưa cập nhật nên vẫn tính là 1 người dùng placement cũ.
        _releaseSharedView(
          oldWidget.nativePlacement,
          adKept:
              !oldWidget.nativeClearOnDispose ||
              AdPlacementUsers.count(oldWidget.nativePlacement) > 1,
        );
      }
      if (_reuseExpandedPlacement) {
        _addSharedViewUser(widget.nativePlacement.key);
      }
    }
    if (oldWidget.nativePlacement != widget.nativePlacement) {
      _clickListCounter = CollapseOpenAdCounter();
      _ignoredPointers.clear();
      _showCollapseButton = false;
      _nativeReady = false;
      _nativeFailed = false;
      _viewMount = null;
      _loadedOnce = false;
      _nativeVisibleAt = null;
      _collapsedRefreshTimer?.cancel();
      _collapsedRefreshDue = false;
      _syncCollapseLayout();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _build(
      _expandedHeight(context),
      _collapsedHeight(
        context,
        widget.width.isFinite ? widget.width : constraints.maxWidth,
      ),
    ),
  );

  /// [AdsCollapsibleNative.nativeHeight], không quá
  /// [AdsCollapsibleNative.maxScreenShare] chiều cao màn.
  double _expandedHeight(BuildContext context) {
    final screen = MediaQuery.maybeSizeOf(context)?.height ?? 0;
    if (screen <= 0) return widget.nativeHeight;
    final cap = (screen * AdsCollapsibleNative.maxScreenShare).floorToDouble();
    return widget.nativeHeight < cap ? widget.nativeHeight : cap;
  }

  Widget _build(double expandedHeight, double collapsedHeight) {
    return SizedBox(
      width: widget.width,
      height: _hideFailedNative
          ? 0
          : _expanded
          ? expandedHeight
          : widget.bannerPlacement != null
          ? widget.bannerConfig.resolvedHeight
          : collapsedHeight,
      child: _reuseExpandedPlacement
          ? _buildSharedNative(expandedHeight, collapsedHeight)
          : _expanded
          ? _buildExpanded(expandedHeight)
          : _buildCollapsed(collapsedHeight),
    );
  }

  Widget _buildSharedNative(double expandedHeight, double collapsedHeight) {
    final height = _expanded ? expandedHeight : collapsedHeight;
    final content = Container(
      color: _expanded ? null : widget.bannerBackgroundColor,
      alignment: widget.collapsedAlignment,
      child: Listener(
        onPointerDown: _trackIgnoredPointerDown,
        onPointerUp: _trackIgnoredPointerUp,
        onPointerCancel: (event) => _ignoredPointers.remove(event.pointer),
        child: Stack(
          fit: StackFit.expand,
          children: [
            AdsNative(
              placement: widget.nativePlacement,
              loading: _hideFailedNative
                  ? const SizedBox.shrink()
                  : widget.nativeLoading ??
                        NativeAdShimmer(
                          factoryId: _expanded
                              ? widget.nativePlacement.nativeFactoryId
                              : _collapsedNativePlacement.nativeFactoryId,
                          width: widget.width,
                          height: height,
                        ),
              error: widget.nativeError,
              errorBuilder: widget.nativeErrorBuilder,
              width: widget.width,
              height: height,
              // Đếm cả khi đang thu gọn: tới hạn thì tải ad mới và mở rộng lại.
              refreshRate: widget.nativeRefreshRate,
              showRetryButton: widget.showRetryButton,
              onLoading: _onExpandedLoading,
              onVisible: _onExpandedVisible,
              onLoaded: _onExpandedLoaded,
              onFailed: _onExpandedFailed,
              clearOnDispose: widget.nativeClearOnDispose,
            ),
            if (_expanded && _showCollapseButton)
              Positioned(
                top: 6,
                left: _isIosCollap1 ? 6 : null,
                right: _isIosCollap1 ? null : 6,
                child: IgnorePointer(
                  ignoring: _ignoreNextCollapseTap,
                  child: _buildCollapseControl(),
                ),
              ),
          ],
        ),
      ),
    );
    return NotificationListener<AdMountAcquiredNotification>(
      onNotification: _onViewAcquired,
      child: content,
    );
  }

  Widget _buildExpanded(double nativeHeight) {
    return Listener(
      onPointerDown: _trackIgnoredPointerDown,
      onPointerUp: _trackIgnoredPointerUp,
      onPointerCancel: (event) => _ignoredPointers.remove(event.pointer),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AdsNative(
            placement: widget.nativePlacement,
            loading: _hideFailedNative
                ? const SizedBox.shrink()
                : widget.nativeLoading ??
                      NativeAdShimmer(
                        factoryId: widget.nativePlacement.nativeFactoryId,
                        width: widget.width,
                        height: nativeHeight,
                      ),
            error: widget.nativeError,
            errorBuilder: widget.nativeErrorBuilder,
            width: widget.width,
            height: nativeHeight,
            refreshRate: widget.nativeRefreshRate,
            showRetryButton: widget.showRetryButton,
            onLoading: _onExpandedLoading,
            onVisible: _onExpandedVisible,
            onLoaded: _onExpandedLoaded,
            onFailed: _onExpandedFailed,
            clearOnDispose:
                !_reuseExpandedPlacement && widget.nativeClearOnDispose,
          ),
          if (_showCollapseButton)
            Positioned(
              top: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: _ignoreNextCollapseTap,
                child: _buildCollapseControl(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCollapsed(double collapsedHeight) {
    if (widget.bannerPlacement == null) {
      final collapsedNative = _collapsedNativePlacement;
      return Container(
        color: widget.bannerBackgroundColor,
        alignment: widget.collapsedAlignment,
        child: AdsNative(
          placement: collapsedNative,
          loading:
              widget.nativeLoading ??
              NativeAdShimmer(
                factoryId: collapsedNative.nativeFactoryId,
                width: widget.width,
                height: collapsedHeight,
              ),
          error: widget.nativeError,
          errorBuilder: widget.nativeErrorBuilder,
          width: widget.width,
          height: collapsedHeight,
          showRetryButton: widget.showRetryButton,
          onLoaded: widget.onNativeLoaded,
          onFailed: widget.onNativeFailed,
          clearOnDispose:
              !_reuseExpandedPlacement && widget.nativeClearOnDispose,
        ),
      );
    }
    return Container(
      color: widget.bannerBackgroundColor,
      alignment: widget.collapsedAlignment,
      child: AdsBanner(
        placement: widget.bannerPlacement!,
        loading: widget.bannerLoading,
        error: widget.bannerError,
        errorBuilder: widget.bannerErrorBuilder,
        config: widget.bannerConfig,
        showRetryButton: widget.showRetryButton,
        onLoaded: widget.onBannerLoaded,
        onFailed: widget.onBannerFailed,
        clearOnDispose: widget.bannerClearOnDispose,
      ),
    );
  }

  void _collapse() {
    if (!_expanded) {
      return;
    }

    _openAdCounter.onCollapseTap(widget.openAd, openedAd: false);

    setState(() {
      _expanded = false;
      _showCollapseButton = false;
    });
    _syncCollapseLayoutAfterResize();
    _startCollapsedRefresh();
    widget.onCollapsed?.call();
  }

  /// Thu gọn sang banner / native nhỏ: native lớn không còn trên màn nên widget
  /// tự đếm hạn refresh (tính từ lúc native hiện). Dùng chung native thì
  /// [AdsNative] vẫn trên màn và tự đếm. [after]: hẹn sau khoảng này (chờ
  /// hết nghỉ sau no-fill).
  void _startCollapsedRefresh({Duration? after}) {
    _collapsedRefreshTimer?.cancel();
    _collapsedRefreshDue = false;
    final rate = widget.nativeRefreshRate;
    if (_reuseExpandedPlacement || rate == null || rate <= Duration.zero) {
      return;
    }
    final shownAt = _nativeVisibleAt;
    var remaining =
        after ??
        (shownAt == null ? rate : rate - DateTime.now().difference(shownAt));
    // Quá hạn (lúc mở rộng ad không hiện đủ lâu để refresh): đếm lại từ đầu
    // để không mở rộng ngay sau khi user vừa thu gọn.
    if (remaining <= Duration.zero) remaining = rate;
    _collapsedRefreshTimer = Timer(remaining, () => unawaited(_refresh()));
  }

  /// Tới hạn refresh khi đang thu gọn: tải native mới và mở rộng lại; banner /
  /// native nhỏ được tải mới ở lần thu gọn sau.
  Future<void> _refresh() async {
    if (!mounted || _expanded) return;
    // Màn không hiện (bị che, tab ẩn, app ở nền): không tải native không ai
    // xem; giữ khung thu gọn, màn hiện lại mới refresh.
    if (!isAdHostShowing(context)) {
      _collapsedRefreshDue = true;
      return;
    }
    _collapsedRefreshDue = false;
    // Mạng chưa ra internet: giữ khung thu gọn đang hiện, hẹn lại sau
    // refreshRate (native mới chắc không về).
    if (!AdsNetwork.instance.isOnline) {
      _nativeVisibleAt = null;
      _startCollapsedRefresh();
      return;
    }
    // Chuỗi ID của native đang nghỉ sau no-fill: native mới chắc không về.
    // Giữ khung thu gọn, hẹn lại lúc hết nghỉ.
    final backoff = CoreAds.loadBackoffRemaining(widget.nativePlacement);
    if (backoff > Duration.zero) {
      _startCollapsedRefresh(after: backoff);
      return;
    }
    await CoreAds.clear(widget.nativePlacement);
    if (!mounted || _expanded) return;
    setState(() {
      _expanded = true;
      _showCollapseButton = false;
      _nativeVisibleAt = null;
    });
    // Xóa sau khi khung thu gọn đã rời cây widget, để không xóa ad đang hiện.
    final collapsed = widget.bannerPlacement ?? widget.collapsedNativePlacement;
    if (collapsed != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(CoreAds.clear(collapsed)),
      );
    }
  }

  /// Native mới bắt đầu tải khi đang thu gọn (refresh của native dùng chung):
  /// hiện lại ở dạng mở rộng.
  void _expandForNewAd() {
    if (!mounted || _expanded) return;
    setState(() {
      _expanded = true;
      _showCollapseButton = false;
    });
    // Native mới gắn vào view sẽ dùng layout mở rộng.
    _syncCollapseLayout();
  }

  void _runOutsideBuild(VoidCallback callback) {
    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => callback());
    } else {
      callback();
    }
  }

  void _syncCollapseLayoutAfterResize() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncCollapseLayout();
    });
  }

  /// Widget đang mount dùng chung native view, theo placement key (cùng key
  /// với binding phía native).
  static final Map<String, Set<_AdsCollapsibleNativeState>> _sharedViewUsers =
      {};

  void _addSharedViewUser(String key) =>
      (_sharedViewUsers[key] ??= <_AdsCollapsibleNativeState>{}).add(this);

  /// Widget này thôi dùng native view của [placement].
  ///
  /// Ad bị xoá thì chỉ bỏ binding; ad mới tạo view mới và bind lại. Ad còn
  /// trong cache mà còn widget khác dùng chung view thì để nguyên: widget nào
  /// nhận view sẽ tự đưa view về trạng thái của mình. Không còn ai thì view về
  /// layout mở rộng cho lần mount sau, binding giữ nguyên để vẫn thu gọn được.
  void _releaseSharedView(AdPlacement placement, {required bool adKept}) {
    final key = placement.key;
    final users = _sharedViewUsers[key];
    users?.remove(this);
    if (users != null && users.isEmpty) _sharedViewUsers.remove(key);
    if (!adKept) {
      NativeAdCollapseService.clear(key);
      return;
    }
    if (_sharedViewUsers.containsKey(key)) return;
    NativeAdCollapseService.reset(key);
  }

  /// Còn widget khác đang mount dùng chung native view với widget này.
  bool get _sharesViewWithOthers =>
      (_sharedViewUsers[widget.nativePlacement.key]?.length ?? 0) > 1;

  /// [ExclusiveAdMount] trong cây con của widget này đang giữ ad.
  bool get _holdsView {
    final mount = _viewMount;
    return mount != null &&
        ExclusiveAdMount.isHolding(widget.nativePlacement, mount);
  }

  /// Ad vừa về chỗ của widget này (mở màn, Back về, đổi tab): đưa view về
  /// trạng thái thu gọn / mở rộng của widget này trước khi `AdWidget` gắn lại.
  bool _onViewAcquired(AdMountAcquiredNotification notification) {
    if (notification.placement != widget.nativePlacement) return false;
    _viewMount = notification.mount;
    _syncCollapseLayout();
    return true;
  }

  void _syncCollapseLayout() {
    if (!_reuseExpandedPlacement) return;
    // Nhiều widget dùng chung 1 view: chỉ widget đang giữ view đổi layout,
    // widget còn lại đồng bộ khi nhận view (xem [_onViewAcquired]).
    if (_sharesViewWithOthers && !_holdsView) return;
    NativeAdCollapseService.setCollapsed(
      placementKey: widget.nativePlacement.key,
      collapsed: !_expanded,
      collapsedFactoryId: _collapsedNativePlacement.nativeFactoryId,
    );
  }

  void _onExpandedLoading() {
    _nativeReady = false;
    _nativeVisibleAt = null;
    if (!mounted) return;
    // Refresh (`refresh_ms`) khi đang thu gọn: ad mới hiện ở dạng mở rộng.
    if (_loadedOnce && !_expanded) {
      _runOutsideBuild(_expandForNewAd);
      return;
    }
    if (_showCollapseButton) {
      setState(() => _showCollapseButton = false);
    }
  }

  void _onExpandedVisible() {
    _nativeVisibleAt ??= DateTime.now();
  }

  void _onExpandedLoaded() {
    _nativeReady = true;
    _loadedOnce = true;
    if (mounted && (_nativeFailed || (_expanded && !_showCollapseButton))) {
      setState(() {
        _nativeFailed = false;
        if (_expanded) _showCollapseButton = true;
      });
    }
    _syncCollapseLayout();
    widget.onNativeLoaded?.call();
  }

  void _onExpandedFailed(AdFailure failure) {
    _nativeReady = false;
    if (mounted && (_showCollapseButton || !_nativeFailed)) {
      setState(() {
        _showCollapseButton = false;
        // Không có banner: khung co về 0 (xem [_hideFailedNative]); AdsNative
        // vẫn ở trong cây để thử lại theo refresh_ms.
        _nativeFailed = true;
      });
    }
    // Có banner: native không tải được thì hiện luôn banner, lần refresh sau
    // thử native lại.
    if (mounted && _expanded && widget.bannerPlacement != null) {
      setState(() => _expanded = false);
      _startCollapsedRefresh();
    }
    widget.onNativeFailed?.call(failure);
  }

  void _trackIgnoredPointerDown(PointerDownEvent event) {
    if (_ignoreNextCollapseTap && _isInsideCloseButton(event.position)) {
      _ignoredPointers.add(event.pointer);
    }
  }

  void _trackIgnoredPointerUp(PointerUpEvent event) {
    if (!_ignoredPointers.remove(event.pointer) ||
        !_isInsideCloseButton(event.position)) {
      return;
    }
    setState(() => _openAdCounter.onCollapseTap(widget.openAd, openedAd: true));
  }

  bool _isInsideCloseButton(Offset globalPosition) {
    final box = _closeButtonKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    return (box.localToGlobal(Offset.zero) & box.size).contains(globalPosition);
  }
}

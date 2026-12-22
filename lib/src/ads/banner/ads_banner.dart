import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/config/ad_placement.dart';
import '../../core/enums/ad_load_status.dart';
import '../../core/enums/ad_type.dart';
import '../../core/network/ads_network.dart';
import '../../core/reload/ads_reload_notifier.dart';
import '../../core/results/ad_failure.dart';
import '../../core/results/ad_result.dart';
import '../../app_ads.dart';
import '../ad_host_showing.dart';
import '../exclusive_ad_mount.dart';
import '../../widgets/ads_loading_widget.dart';
import 'banner_ad_config.dart';
import 'banner_cover_check.dart';
import 'banner_refresh_notifier.dart';

/// Widget that loads and renders a banner ad for an app-defined placement.
class AdsBanner extends StatefulWidget {
  /// Creates a banner widget.
  const AdsBanner({
    required this.placement,
    super.key,
    this.loading,
    this.error,
    this.errorBuilder,
    this.config = const BannerAdConfig.banner(),
    this.refreshRate,
    this.showRetryButton = false,
    this.onLoaded,
    this.onFailed,
    this.onRefreshed,
    this.onRefreshFailed,
    this.clearOnDispose = false,
  });

  /// Banner placement to render.
  final AdPlacement placement;

  /// Widget shown while the banner is loading.
  final Widget? loading;

  /// Widget shown when the banner fails to load.
  final Widget? error;

  /// Builder shown when the banner fails to load.
  ///
  /// Use [retry] to request the banner again.
  final Widget Function(BuildContext context, VoidCallback retry)? errorBuilder;

  /// Banner placeholder configuration.
  final BannerAdConfig config;

  /// Tải lại banner sau khoảng này (tính từ lúc tải xong); null hoặc
  /// Duration.zero sẽ không tự tải.
  ///
  /// Chỉ tải lại khi màn đang hiện (xem [isAdHostShowing]): tới hạn lúc màn
  /// bị màn khác che, tab đang ẩn hay app ở nền thì chờ, màn hiện lại mới tải
  /// ngay. Tới hạn mà mạng chưa ra internet thì không tải lại: ô giữ banner
  /// đang hiện, hẹn lại sau khoảng này. Ô đang trống vì tải lỗi thì tải lại
  /// ngay khi có mạng lại (màn đang ẩn thì chờ màn hiện).
  ///
  /// Chuỗi ID vừa không ra ad thì nghỉ ([CoreAds.loadBackoffRemaining]): sau
  /// lượt lỗi, ô hẹn tải lại theo cái dài hơn giữa khoảng này và khoảng nghỉ
  /// còn lại; tới hạn mà vẫn còn nghỉ thì giữ banner đang hiện, hẹn lại lúc
  /// hết nghỉ.
  final Duration? refreshRate;

  /// Whether to show a small default retry button when loading fails.
  final bool showRetryButton;

  /// Called when this banner widget finishes loading successfully.
  final VoidCallback? onLoaded;

  /// Called when this banner widget fails to load.
  final void Function(AdFailure failure)? onFailed;

  /// SDK tự refresh banner đang hiện thành công (refresh bật trên AdMob
  /// console, khác [refreshRate] do package tự đếm). Sau lượt refresh lỗi,
  /// đây là lúc placement hết lỗi ([CoreAds.bannerRefreshFailure] về null).
  final VoidCallback? onRefreshed;

  /// SDK tự refresh banner đang hiện mà lỗi. Banner cũ vẫn hiện, không bị huỷ,
  /// và SDK tự thử lại ở chu kỳ refresh sau, nên đừng ẩn ô ở đây (khác
  /// [onFailed]: lượt tải không ra banner, ô trống). Lỗi giữ ở
  /// [CoreAds.bannerRefreshFailure] tới lượt refresh thành công kế tiếp.
  final void Function(AdFailure failure)? onRefreshFailed;

  /// Whether to clear the cached banner ad when this widget is disposed.
  ///
  /// Banner collapsible (`config.collapsible`) luôn bị xoá khỏi cache khi
  /// widget cuối cùng dùng placement rời đi (pop màn, ô bị gỡ), như base
  /// Android huỷ `AdView` khi đóng Activity: SDK chỉ đóng phần bung ra (cửa
  /// sổ popup trên Android) khi banner bị huỷ, giữ lại thì phần bung ra nổi
  /// trên màn khác.
  ///
  /// Banner collapsible bị UI Flutter khác nằm trên (dialog, bottom sheet, màn
  /// khác, màn ad toàn màn của package) cũng bị huỷ, vì phần bung ra nằm ngoài
  /// Flutter nên luôn nổi trên mọi thứ Flutter vẽ: ô bỏ `AdWidget`, giữ khoảng
  /// trống đúng kích thước, rồi xoá ad khỏi cache; hết che thì tải banner mới.
  /// Biết bị che nhờ route của banner không còn trên cùng, hoặc hit test dải
  /// banner sau mỗi frame (dialog mở ở Navigator khác). Ad tải xong lúc đang
  /// bị che thì chờ, hết che mới gắn.
  final bool clearOnDispose;

  /// Rời đi thì xoá ad khỏi cache (xem [clearOnDispose]).
  bool get _clearsOnDispose => clearOnDispose || config.collapsible;

  @override
  State<AdsBanner> createState() => _AdsBannerState();
}

class _AdsBannerState extends State<AdsBanner> with WidgetsBindingObserver {
  Future<AdResult<void>>? _loadFuture;
  BannerAdConfig? _resolvedConfig;
  BannerAdConfig? _scheduledLoadConfig;
  int _loadToken = 0;
  Timer? _refreshTimer;

  /// Lượt tải gần nhất đã lỗi: ô đang hiện phần lỗi (thường là trống).
  bool _failed = false;

  /// Lần đọc mạng trước, để biết lúc có mạng lại.
  bool _wasOnline = true;

  /// Tới hạn tải lại (refresh, hoặc có mạng lại khi ô trống) lúc màn không
  /// hiện: tải khi màn hiện lại.
  bool _reloadDue = false;

  /// Các banner đang dựng theo placement, để biết placement còn banner khác
  /// đang hiện (ad sẽ chuyển sang đó, không huỷ).
  static final Map<AdPlacement, Set<_AdsBannerState>> _users = {};

  // Theo dõi bị che: chỉ banner collapsible (xem [AdsBanner.clearOnDispose]).

  /// Dải banner đang bị che (đã xác nhận): không gắn `AdWidget`.
  bool _covered = false;

  /// Lần đọc hit test gần nhất và số lần liên tiếp ra cùng kết quả: đổi
  /// trạng thái sau 2 lần liên tiếp, tránh nhảy theo 1 frame lẻ.
  bool? _lastReading;
  int _readingStreak = 0;

  /// Đã xác nhận không bị che kể từ lúc ad tải xong: được gắn `AdWidget`.
  bool _mountAllowed = false;

  /// Lần build gần nhất có gắn `AdWidget`.
  bool _adMounted = false;

  /// Kích thước ô lúc đang gắn ad, giữ cho khoảng trống khi bị che.
  Size? _adSize;

  /// Ad đã bị huỷ (hoặc có yêu cầu tải lại) lúc bị che: hết che thì tải lại.
  bool _reloadOnUncover = false;

  /// Ô này đã huỷ ad của placement lúc bị che.
  bool _clearedByCover = false;

  bool _coverCheckScheduled = false;

  bool get _tracksCover => widget.config.collapsible;

  /// Màn đang hiện và dải banner không bị che.
  bool get _showing => isAdHostShowing(context) && !(_tracksCover && _covered);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wasOnline = AdsNetwork.instance.isOnline;
    AdsNetwork.instance.addListener(_onNetworkChanged);
    AdPlacementUsers.add(widget.placement);
    _users.putIfAbsent(widget.placement, () => {}).add(this);
    AdsReloadNotifier.instance.addPlacementListener(_handlePlacementReload);
    AdsReloadNotifier.instance.addTypeListener(_handleTypeReload);
    BannerRefreshNotifier.instance.addListener(_handleSdkRefresh);
    if (!widget.config.needsResolvedWidth) {
      _resolvedConfig = widget.config;
      _loadFuture = _load(widget.config);
    }
    _scheduleCoverCheck();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AdsNetwork.instance.removeListener(_onNetworkChanged);
    _refreshTimer?.cancel();
    AdsReloadNotifier.instance.removePlacementListener(_handlePlacementReload);
    AdsReloadNotifier.instance.removeTypeListener(_handleTypeReload);
    BannerRefreshNotifier.instance.removeListener(_handleSdkRefresh);
    _removeUser(widget.placement);
    // Màn khác còn dùng placement thì giữ ad trong cache cho màn đó. Đã huỷ
    // lúc bị che (vd lúc bắt đầu pop) mà chưa ai tải lại thì không xoá nữa.
    if (AdPlacementUsers.remove(widget.placement) &&
        widget._clearsOnDispose &&
        !(_clearedByCover &&
            CoreAds.getStatus(widget.placement) == AdLoadStatus.idle)) {
      CoreAds.clear(widget.placement);
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Luôn gọi để nghe route / ticker: màn hiện lại thì hàm này chạy lại. Build
    // chạy ngay sau nên không cần setState.
    final showing = isAdHostShowing(context);
    // Route bị đè: bỏ `AdWidget` ngay frame này. Hết đè thì chờ hit test sau
    // frame xác nhận (route trên cùng mà vẫn có thể bị dialog của Navigator
    // khác che).
    if (_tracksCover && isAdRouteCovered(context)) {
      _setCovered(rebuild: false);
    }
    if (showing && _reloadDue && !(_tracksCover && _covered)) {
      _runDueReload(rebuild: false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    if (_reloadDue) {
      _runDueReload(rebuild: true);
    }
  }

  @override
  void didUpdateWidget(covariant AdsBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    final placementChanged = oldWidget.placement != widget.placement;
    if (placementChanged) {
      AdPlacementUsers.add(widget.placement);
      _users.putIfAbsent(widget.placement, () => {}).add(this);
      _removeUser(oldWidget.placement);
      if (AdPlacementUsers.remove(oldWidget.placement) &&
          oldWidget._clearsOnDispose) {
        CoreAds.clear(oldWidget.placement);
      }
    }
    if (!_tracksCover) {
      _covered = false;
      _reloadOnUncover = false;
    }
    _scheduleCoverCheck();

    if (placementChanged ||
        oldWidget.config != widget.config ||
        oldWidget.refreshRate != widget.refreshRate) {
      _refreshTimer?.cancel();
      _resolvedConfig = null;
      _scheduledLoadConfig = null;
      if (widget.config.needsResolvedWidth) {
        _loadFuture = null;
      } else {
        _resolvedConfig = widget.config;
        _loadFuture = _load(widget.config);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return BannerCoverProbe(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final resolvedConfig = _resolveConfig(constraints);
          if (_resolvedConfig != resolvedConfig) {
            _resolvedConfig = resolvedConfig;
            _loadFuture = null;
            _scheduleLoad(resolvedConfig);
          }

          return FutureBuilder<AdResult<void>>(
            future: _loadFuture,
            builder: (context, snapshot) {
              _adMounted = false;
              if (snapshot.connectionState != ConnectionState.done) {
                return widget.loading ??
                    AdsLoadingWidget(
                      width: resolvedConfig.resolvedWidth,
                      height: resolvedConfig.resolvedHeight,
                    );
              }

              final result = snapshot.data;
              if (result == null || result.isFailure) {
                return _buildError(context, resolvedConfig);
              }

              if (_tracksCover && _covered) {
                return SizedBox.fromSize(
                  size:
                      _adSize ??
                      Size(
                        resolvedConfig.resolvedWidth,
                        resolvedConfig.resolvedHeight,
                      ),
                );
              }
              // Ad vừa tải xong: chờ hit test sau frame xác nhận không bị che.
              if (_tracksCover && !_mountAllowed) {
                return widget.loading ??
                    AdsLoadingWidget(
                      width: resolvedConfig.resolvedWidth,
                      height: resolvedConfig.resolvedHeight,
                    );
              }

              _adMounted = true;
              return CoreAds.banner(widget.placement);
            },
          );
        },
      ),
    );
  }

  BannerAdConfig _resolveConfig(BoxConstraints constraints) {
    if (!widget.config.needsResolvedWidth) {
      return widget.config;
    }

    final width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : MediaQuery.sizeOf(context).width;

    return widget.config.resolveWidth(width);
  }

  Future<AdResult<void>> _load(BannerAdConfig config) {
    final token = ++_loadToken;
    _failed = false;
    _reloadDue = false;
    return CoreAds.load(widget.placement, bannerConfig: config).then((result) {
      if (!mounted || token != _loadToken) {
        return result;
      }

      // Gắn ad chỉ sau khi hit test (từ frame tới) xác nhận không bị che. App
      // ở nền thì không có frame: chờ app mở lại.
      _mountAllowed = false;
      _lastReading = null;
      _readingStreak = 0;
      if (_tracksCover) {
        _scheduleCoverCheck();
        WidgetsBinding.instance.scheduleFrame();
      }

      switch (result) {
        case AdSuccess<void>():
          widget.onLoaded?.call();
        case AdFailed<void>(failure: final failure):
          _failed = true;
          widget.onFailed?.call(failure);
      }

      _scheduleRefresh(config);

      return result;
    });
  }

  /// Hẹn tải lại sau [AdsBanner.refreshRate], hoặc sau [after] nếu có (chờ
  /// hết nghỉ sau no-fill).
  void _scheduleRefresh(BannerAdConfig config, {Duration? after}) {
    _refreshTimer?.cancel();
    final rate = widget.refreshRate;
    if (rate == null || rate <= Duration.zero) return;
    _refreshTimer = Timer(after ?? rate, () {
      if (!mounted || _resolvedConfig != config) return;
      // Màn không hiện: không tải banner không ai xem, chờ màn hiện lại.
      if (!_showing) {
        _reloadDue = true;
        return;
      }
      _refreshNow(config, rebuild: true);
    });
  }

  /// Tới hạn refresh lúc màn đang hiện: bỏ banner cũ, tải banner mới. Mạng
  /// chưa ra internet thì giữ banner đang hiện (ô trống thì giữ trống, có mạng
  /// lại sẽ tự tải) và hẹn lại sau refreshRate. Chuỗi ID đang nghỉ sau
  /// no-fill thì cũng giữ, hẹn lại lúc hết nghỉ.
  void _refreshNow(BannerAdConfig config, {required bool rebuild}) {
    if (!AdsNetwork.instance.isOnline) {
      _scheduleRefresh(config);
      return;
    }
    final backoff = CoreAds.loadBackoffRemaining(widget.placement);
    if (backoff > Duration.zero) {
      _scheduleRefresh(config, after: backoff);
      return;
    }
    CoreAds.clear(widget.placement);
    if (rebuild) {
      setState(() {
        _loadFuture = _load(config);
      });
    } else {
      _loadFuture = _load(config);
    }
  }

  /// Màn hiện lại sau khi đã tới hạn tải lại lúc màn ẩn. [rebuild] false khi
  /// gọi từ [didChangeDependencies] (build chạy ngay sau).
  void _runDueReload({required bool rebuild}) {
    final config = _resolvedConfig;
    if (config == null || !_showing) return;
    _reloadDue = false;
    _refreshNow(config, rebuild: rebuild);
  }

  void _scheduleLoad(BannerAdConfig config) {
    if (_scheduledLoadConfig == config) {
      return;
    }

    _scheduledLoadConfig = config;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _resolvedConfig != config) {
        return;
      }

      _scheduledLoadConfig = null;
      setState(() {
        _loadFuture = _load(config);
      });
    });
  }

  void _retry() {
    _reload();
  }

  /// Ô đang trống vì tải lỗi mà có mạng lại: tải ngay, không chờ
  /// [AdsBanner.refreshRate].
  void _onNetworkChanged() {
    final online = AdsNetwork.instance.isOnline;
    final reconnected = online && !_wasOnline;
    _wasOnline = online;
    if (!reconnected || !_failed || !mounted) return;
    _refreshTimer?.cancel();
    if (!_showing) {
      _reloadDue = true;
      return;
    }
    _reload();
  }

  void _handlePlacementReload(AdPlacement placement) {
    if (placement == widget.placement) {
      _reloadUnlessCovered();
    }
  }

  void _handleTypeReload(AdType type) {
    if (type == widget.placement.type) {
      _reloadUnlessCovered();
    }
  }

  /// SDK tự refresh banner của placement: chỉ báo cho app, ô giữ nguyên (lỗi
  /// thì banner cũ vẫn hiện). Bỏ qua khi ô không đang hiện banner của lượt tải
  /// này (đang tải, lỗi, đang tải lại).
  void _handleSdkRefresh(AdPlacement placement, AdFailure? failure) {
    if (placement != widget.placement || !mounted) return;
    if (CoreAds.getStatus(placement) != AdLoadStatus.ready) return;
    if (failure == null) {
      widget.onRefreshed?.call();
    } else {
      widget.onRefreshFailed?.call(failure);
    }
  }

  /// Ad bị xoá / yêu cầu tải lại (kể cả do chính ô này huỷ lúc bị che): đang
  /// bị che thì chờ hết che mới tải.
  void _reloadUnlessCovered() {
    if (_tracksCover && _covered) {
      _reloadOnUncover = true;
      return;
    }
    _reload();
  }

  void _removeUser(AdPlacement placement) {
    final users = _users[placement];
    users?.remove(this);
    if (users != null && users.isEmpty) _users.remove(placement);
  }

  /// Kiểm tra bị che sau mỗi frame, chỉ khi banner collapsible. Đăng ký lại
  /// cho frame sau mỗi lần chạy; không tự tạo frame (UI đứng yên thì không có
  /// gì đổi để kiểm).
  void _scheduleCoverCheck() {
    if (_coverCheckScheduled || !_tracksCover || !mounted) return;
    _coverCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback(_checkCover);
  }

  void _checkCover(Duration _) {
    _coverCheckScheduled = false;
    if (!mounted || !_tracksCover) return;
    _scheduleCoverCheck();

    // Route bị đè (kể cả route của banner đang pop): áp dụng ngay.
    if (isAdRouteCovered(context)) {
      _lastReading = null;
      _readingStreak = 0;
      _setCovered();
      return;
    }

    final probe = context.findRenderObject();
    if (probe is! RenderBannerCoverProbe) return;
    if (_adMounted && probe.hasSize && !probe.size.isEmpty) {
      _adSize = probe.size;
    }
    final reading = readBannerCovered(context, probe);
    if (reading == null) return;
    if (reading == _lastReading) {
      if (_readingStreak >= 2) return;
      _readingStreak++;
    } else {
      _lastReading = reading;
      _readingStreak = 1;
    }
    if (_readingStreak < 2) {
      // Cần thêm 1 lần đọc để xác nhận, kể cả khi UI đã đứng yên.
      WidgetsBinding.instance.scheduleFrame();
      return;
    }
    if (reading) {
      _setCovered();
    } else {
      _setUncovered();
    }
  }

  /// Bỏ `AdWidget` (giữ khoảng trống), sau frame thì huỷ ad nếu đã gắn: SDK
  /// chỉ đóng phần bung ra khi banner bị huỷ.
  void _setCovered({bool rebuild = true}) {
    if (_covered) return;
    _covered = true;
    _mountAllowed = false;
    final hadAd = _adMounted;
    if (rebuild) setState(() {});
    if (hadAd) _destroyAfterFrame();
  }

  void _destroyAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_covered || _adMounted) return;
      // Placement dùng chung với banner khác đang hiện (vd màn mới đè lên
      // cũng dùng placement này): ad chuyển sang đó, không huỷ.
      final others = _users[widget.placement] ?? const {};
      if (others.any((user) => !identical(user, this) && !user._covered)) {
        return;
      }
      _reloadOnUncover = true;
      _clearedByCover = true;
      CoreAds.clear(widget.placement);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _setUncovered() {
    final wasCovered = _covered;
    final wasAllowed = _mountAllowed;
    _covered = false;
    _mountAllowed = true;
    if (wasCovered && _reloadOnUncover) {
      // Ad đã bị huỷ: tải banner mới (mạng lỗi thì ô lỗi, có mạng lại tự tải).
      _reloadOnUncover = false;
      _reload();
      return;
    }
    if (wasCovered && _reloadDue) {
      _runDueReload(rebuild: true);
      return;
    }
    if (wasCovered || !wasAllowed) setState(() {});
  }

  void _reload() {
    final resolvedConfig = _resolvedConfig;
    if (resolvedConfig == null || !mounted) {
      return;
    }

    setState(() {
      _loadFuture = _load(resolvedConfig);
    });
  }

  Widget _buildError(BuildContext context, BannerAdConfig config) {
    final errorBuilder = widget.errorBuilder;
    if (errorBuilder != null) {
      return errorBuilder(context, _retry);
    }

    final error = widget.error;
    if (error != null) {
      return error;
    }

    if (!widget.showRetryButton) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      width: config.resolvedWidth,
      height: config.resolvedHeight,
      child: Center(
        child: GestureDetector(onTap: _retry, child: const Text('Retry ad')),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/config/ad_placement.dart';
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
  final Duration? refreshRate;

  /// Whether to show a small default retry button when loading fails.
  final bool showRetryButton;

  /// Called when this banner widget finishes loading successfully.
  final VoidCallback? onLoaded;

  /// Called when this banner widget fails to load.
  final void Function(AdFailure failure)? onFailed;

  /// Whether to clear the cached banner ad when this widget is disposed.
  final bool clearOnDispose;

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

  /// Màn đang hiện (xem [isAdHostShowing]).
  bool get _showing => isAdHostShowing(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wasOnline = AdsNetwork.instance.isOnline;
    AdsNetwork.instance.addListener(_onNetworkChanged);
    AdPlacementUsers.add(widget.placement);
    AdsReloadNotifier.instance.addPlacementListener(_handlePlacementReload);
    AdsReloadNotifier.instance.addTypeListener(_handleTypeReload);
    if (!widget.config.needsResolvedWidth) {
      _resolvedConfig = widget.config;
      _loadFuture = _load(widget.config);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AdsNetwork.instance.removeListener(_onNetworkChanged);
    _refreshTimer?.cancel();
    AdsReloadNotifier.instance.removePlacementListener(_handlePlacementReload);
    AdsReloadNotifier.instance.removeTypeListener(_handleTypeReload);
    // Màn khác còn dùng placement thì giữ ad trong cache cho màn đó.
    if (AdPlacementUsers.remove(widget.placement) && widget.clearOnDispose) {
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
    if (showing && _reloadDue) {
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
      if (AdPlacementUsers.remove(oldWidget.placement) &&
          oldWidget.clearOnDispose) {
        CoreAds.clear(oldWidget.placement);
      }
    }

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
    return LayoutBuilder(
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

            return CoreAds.banner(widget.placement);
          },
        );
      },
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

  void _scheduleRefresh(BannerAdConfig config) {
    _refreshTimer?.cancel();
    final rate = widget.refreshRate;
    if (rate == null || rate <= Duration.zero) return;
    _refreshTimer = Timer(rate, () {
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
  /// lại sẽ tự tải) và hẹn lại sau refreshRate.
  void _refreshNow(BannerAdConfig config, {required bool rebuild}) {
    if (!AdsNetwork.instance.isOnline) {
      _scheduleRefresh(config);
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
      _reload();
    }
  }

  void _handleTypeReload(AdType type) {
    if (type == widget.placement.type) {
      _reload();
    }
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

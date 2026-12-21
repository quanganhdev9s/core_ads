import 'dart:async';

import 'package:flutter/rendering.dart';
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
import 'native_ad_shimmer.dart';

/// Tải và hiển thị native ad của một [AdPlacement].
///
/// - Khi widget được tạo, [CoreAds.load] tải ad hoặc lấy ad đã có trong cache.
///   [onLoaded] chỉ báo tải thành công, chưa có nghĩa ad đã xuất hiện.
/// - Khi ad được vẽ trong route và vùng nhìn thấy, [onVisible] được gọi.
///   Lần đầu của mỗi ad, widget chờ view nền tảng vẽ khung đầu
///   ([CoreAds.nativeDrawn], tối đa 2 giây): Flutter thấy ô sớm hơn lúc
///   platform view của `AdWidget` vẽ xong. Trong lúc chờ, [loading] (mặc định
///   shimmer) vẫn phủ lên ad để ô không trống. Nếu có [refreshRate], thời
///   gian tải lại bắt đầu từ thời điểm này; timer dừng khi ad khuất màn hình
///   hoặc app không còn ở foreground.
/// - Hết [refreshRate], widget xóa ad hiện tại qua [CoreAds.clear]. Thông báo
///   reload từ CoreAds khiến widget tải ad mới và bắt đầu chu kỳ tiếp theo
///   sau khi ad mới xuất hiện. Lỗi tải hiển thị [error] hoặc [errorBuilder].
/// - Tải lỗi mà có [refreshRate]: hết [refreshRate] tính từ lúc lỗi, widget
///   tải lại. Nếu lúc đó màn không hiện (route bị che, app ở nền) thì đợi màn
///   hiện lại mới tải. Trong lúc thử lại, widget vẫn hiện phần lỗi thay vì
///   [loading], để khung không nháy shimmer mỗi lần thử.
/// - Mất mạng (mạng chưa ra internet): hết [refreshRate] thì không xoá ad, ô
///   giữ ad đang hiện và hẹn lại sau [refreshRate]. Ô đang trống vì tải lỗi
///   thì tải lại ngay khi có mạng lại, không chờ [refreshRate].
/// - Nghỉ sau no-fill ([CoreAds.loadBackoffRemaining]): tải lỗi thì thử lại
///   sau cái dài hơn giữa [refreshRate] và khoảng nghỉ còn lại. Hết
///   [refreshRate] mà chuỗi ID đang nghỉ thì giữ ad đang hiện, hẹn lại lúc hết
///   nghỉ.
/// - Widget cuối cùng dùng placement rời đi: mặc định theo impression (màn
///   đóng thì ad đã có impression bị bỏ, ad chưa có được giữ cho lần sau, xem
///   [clearOnDispose]).
/// - `open_ad_on_clicks` không thuộc widget này. [AdsCollapsibleNative] nhận các
///   lần bấm cần bỏ qua qua `collapseClickCounts` và quản lý nút thu gọn.
class AdsNative extends StatefulWidget {
  /// Temporary visual aid for the example app. Disabled by default.
  static bool debugShowPlacementLabel = false;

  /// Creates a native ad widget.
  const AdsNative({
    required this.placement,
    super.key,
    this.loading,
    this.error,
    this.errorBuilder,
    this.width = double.infinity,
    this.height = 120,
    this.showRetryButton = false,
    this.onLoaded,
    this.onLoading,
    this.onVisible,
    this.onFailed,
    this.clearOnDispose = false,
    this.refreshRate,
  });

  /// Native ad placement to render.
  final AdPlacement placement;

  /// Widget shown while the native ad is loading, and after it loads over the
  /// ad until the platform view has drawn it (so the slot never shows an empty
  /// box in between). Defaults to a [NativeAdShimmer] of the placement's
  /// template.
  final Widget? loading;

  /// Widget shown when the native ad fails to load.
  final Widget? error;

  /// Builder shown when the native ad fails to load.
  ///
  /// Use [retry] to request the native ad again.
  final Widget Function(BuildContext context, VoidCallback retry)? errorBuilder;

  /// Loading placeholder width.
  final double width;

  /// Loading placeholder height.
  final double height;

  /// Whether to show a small default retry button when loading fails.
  final bool showRetryButton;

  /// Called when this native widget finishes loading successfully.
  final VoidCallback? onLoaded;

  /// Called whenever an initial load, retry, or refresh starts.
  final VoidCallback? onLoading;

  /// Called when the loaded native ad enters the visible viewport and, the
  /// first time for each ad, its platform view has drawn it (waits at most 2
  /// seconds for that report).
  final VoidCallback? onVisible;

  /// Called when this native widget fails to load.
  final void Function(AdFailure failure)? onFailed;

  /// Luôn xoá ad khỏi cache khi widget cuối cùng dùng placement bị huỷ.
  ///
  /// Mặc định (false) theo impression, như base Android: màn chứa ô đóng thì
  /// ad đã có impression bị bỏ (lần mở sau tải ad mới), ad chưa có impression
  /// được giữ cho lần sau ([CoreAds.releaseNative]). Ô bị huỷ khi màn vẫn mở
  /// (cuộn khỏi danh sách, đổi tab) thì giữ ad tới lúc màn đóng.
  final bool clearOnDispose;

  /// Reloads while visible, measured from each successful render. After a
  /// failed load, retries once this interval has passed since the failure.
  final Duration? refreshRate;

  @override
  State<AdsNative> createState() => _AdsNativeState();
}

/// Chờ view nền tảng vẽ native lâu nhất bao lâu rồi vẫn gọi `onVisible`.
const _nativeDrawWait = Duration(seconds: 2);

class _AdsNativeState extends State<AdsNative> with WidgetsBindingObserver {
  final GlobalKey _adKey = GlobalKey();
  Future<AdResult<void>>? _loadFuture;
  Timer? _refreshTimer;

  /// Hẹn thử lại sau khi tải lỗi (theo [AdsNative.refreshRate]).
  Timer? _failureRetryTimer;

  /// Đã tới hạn thử lại nhưng màn đang không hiện: thử khi màn hiện lại.
  bool _failureRetryDue = false;

  /// Lượt tải đang chạy là lượt tự thử lại sau lỗi: giữ phần hiển thị lỗi.
  bool _retryingAfterFailure = false;
  ScrollPosition? _scrollPosition;

  /// Route chứa ô: màn đóng thì trả ad ([_NativeRelease]).
  ModalRoute<Object?>? _route;
  DateTime? _lastVisibleAt;
  bool _appResumed = true;
  bool _visibilityCheckScheduled = false;
  int _loadToken = 0;
  int _loadedToken = -1;

  /// Lượt tải gần nhất đã lỗi: ô đang hiện phần lỗi (thường là trống).
  bool _failed = false;

  /// Lượt tải mà view nền tảng đã vẽ trên màn (hoặc đã hết chờ).
  int _drawnToken = -1;

  /// Lượt tải đang chờ báo vẽ: mỗi lượt chỉ hỏi một lần.
  int _drawWaitToken = -1;

  /// Lần đọc mạng trước, để biết lúc có mạng lại.
  bool _wasOnline = true;

  @override
  void initState() {
    super.initState();
    AdPlacementUsers.add(widget.placement);
    WidgetsBinding.instance.addObserver(this);
    _wasOnline = AdsNetwork.instance.isOnline;
    AdsNetwork.instance.addListener(_onNetworkChanged);
    _appResumed =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    AdsReloadNotifier.instance.addPlacementListener(_handlePlacementReload);
    AdsReloadNotifier.instance.addTypeListener(_handleTypeReload);
    _loadFuture = _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AdsNetwork.instance.removeListener(_onNetworkChanged);
    _refreshTimer?.cancel();
    _cancelFailureRetry();
    _scrollPosition?.removeListener(_scheduleVisibilityCheck);
    AdsReloadNotifier.instance.removePlacementListener(_handlePlacementReload);
    AdsReloadNotifier.instance.removeTypeListener(_handleTypeReload);
    // Màn khác còn dùng placement thì giữ ad trong cache cho màn đó.
    if (AdPlacementUsers.remove(widget.placement)) {
      if (widget.clearOnDispose) {
        CoreAds.clear(widget.placement);
      } else {
        _NativeRelease.whenHostCloses(widget.placement, _route);
      }
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A route becoming current can make an already loaded ad visible.
    _route = ModalRoute.of(context);
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _scrollPosition) {
      _scrollPosition?.removeListener(_scheduleVisibilityCheck);
      _scrollPosition = position;
      position?.addListener(_scheduleVisibilityCheck);
    }
    _scheduleVisibilityCheck();
  }

  @override
  void didUpdateWidget(covariant AdsNative oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.placement != widget.placement) {
      _refreshTimer?.cancel();
      _cancelFailureRetry();
      _retryingAfterFailure = false;
      _lastVisibleAt = null;
      _loadedToken = -1;
      AdPlacementUsers.add(widget.placement);
      if (AdPlacementUsers.remove(oldWidget.placement)) {
        // Ô không hiện ad cũ nữa: bỏ nếu đã có impression, chưa có thì giữ.
        if (oldWidget.clearOnDispose) {
          CoreAds.clear(oldWidget.placement);
        } else {
          CoreAds.releaseNative(oldWidget.placement);
        }
      }
      _loadFuture = _load();
    } else if (oldWidget.refreshRate != widget.refreshRate) {
      if (oldWidget.refreshRate == null &&
          widget.refreshRate != null &&
          _lastVisibleAt != null) {
        // Resume the refresh interval from when this ad becomes active again.
        _lastVisibleAt = DateTime.now();
      }
      _startRefreshTimer();
      if (_failureRetryTimer != null || _failureRetryDue) {
        _startFailureRetryTimer();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    if (!_appResumed) {
      _refreshTimer?.cancel();
      _lastVisibleAt = null;
    } else {
      _scheduleVisibilityCheck();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ad = FutureBuilder<AdResult<void>>(
      future: _loadFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          if (_retryingAfterFailure) return _buildError(context);
          return _buildLoading();
        }

        if (snapshot.hasError) {
          return _buildError(context);
        }

        final result = snapshot.data;
        if (result == null || result.isFailure) {
          return _buildError(context);
        }

        return _NativePaintObserver(
          onPaint: () {
            if (_lastVisibleAt == null) _scheduleVisibilityCheck();
          },
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              SizedBox(
                key: _adKey,
                width: widget.width,
                height: widget.height,
                child: CoreAds.nativeAd(widget.placement),
              ),
              // Platform view của AdWidget cần thêm một lúc mới vẽ khung đầu:
              // giữ khung chờ phủ lên tới khi nền tảng báo đã vẽ (hoặc hết
              // chờ), để ô không trống giữa lúc tải xong và lúc ad hiện.
              if (_drawnToken != _loadedToken)
                Positioned.fill(child: _buildLoading()),
            ],
          ),
        );
      },
    );
    if (!AdsNative.debugShowPlacementLabel) return ad;
    return ad;
  }

  Widget _buildLoading() =>
      widget.loading ??
      NativeAdShimmer(
        factoryId: widget.placement.nativeFactoryId,
        width: widget.width,
        height: widget.height,
        style: widget.placement.nativeStyle,
      );

  Future<AdResult<void>> _load() {
    final token = ++_loadToken;
    _failed = false;
    widget.onLoading?.call();
    return CoreAds.load(widget.placement).then((result) {
      if (!mounted || token != _loadToken) {
        return result;
      }

      switch (result) {
        case AdSuccess<void>():
          _loadedToken = token;
          widget.onLoaded?.call();
          // Hỏi ngay, không đợi ô vào vùng nhìn thấy: native ở tab ẩn / chưa
          // cuộn tới cũng được gỡ khung chờ (hết vẽ hoặc hết chờ), không để
          // shimmer chạy mãi.
          _awaitDrawn();
        case AdFailed<void>(failure: final failure):
          _failed = true;
          _refreshTimer?.cancel();
          _lastVisibleAt = null;
          _startFailureRetryTimer();
          widget.onFailed?.call(failure);
      }

      return result;
    });
  }

  void _retry() => _reload(afterFailure: false);

  void _reload({required bool afterFailure}) {
    if (!mounted) {
      return;
    }

    _refreshTimer?.cancel();
    _cancelFailureRetry();
    _lastVisibleAt = null;
    _loadedToken = -1;
    setState(() {
      _retryingAfterFailure = afterFailure;
      _loadFuture = _load();
    });
  }

  void _startFailureRetryTimer() {
    _cancelFailureRetry();
    final rate = widget.refreshRate;
    if (rate == null || rate <= Duration.zero) return;
    // Chuỗi ID đang nghỉ sau no-fill: thử lại lúc hết nghỉ nếu lâu hơn.
    final backoff = CoreAds.loadBackoffRemaining(widget.placement);
    final delay = backoff > rate ? backoff : rate;
    _failureRetryTimer = Timer(delay, () {
      _failureRetryTimer = null;
      if (!mounted) return;
      _failureRetryDue = true;
      _retryAfterFailureIfShowing();
    });
  }

  void _cancelFailureRetry() {
    _failureRetryTimer?.cancel();
    _failureRetryTimer = null;
    _failureRetryDue = false;
  }

  /// Ô đang trống vì tải lỗi mà có mạng lại: tải ngay (màn không hiện thì
  /// đợi màn hiện lại), không chờ [AdsNative.refreshRate].
  void _onNetworkChanged() {
    final online = AdsNetwork.instance.isOnline;
    final reconnected = online && !_wasOnline;
    _wasOnline = online;
    if (!reconnected || !_failed || !mounted) return;
    _failureRetryTimer?.cancel();
    _failureRetryTimer = null;
    _failureRetryDue = true;
    _retryAfterFailureIfShowing();
  }

  /// Tới hạn thử lại sau lỗi: tải lại nếu màn đang hiện, nếu không thì đợi
  /// [_scheduleVisibilityCheck] (route hiện lại, app resume) gọi lại.
  void _retryAfterFailureIfShowing() {
    if (!_failureRetryDue || !mounted || !isAdHostShowing(context)) return;
    // Còn nghỉ sau no-fill (vd ô khác cùng chuỗi ID vừa lỗi): tải lúc này
    // chắc chắn bị chặn, hẹn lại thay vì gửi lượt tải chỉ để báo lỗi.
    if (CoreAds.loadBackoffRemaining(widget.placement) > Duration.zero) {
      _startFailureRetryTimer();
      return;
    }
    _reload(afterFailure: true);
  }

  void _scheduleVisibilityCheck() {
    if (_visibilityCheckScheduled || !mounted) return;
    _visibilityCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibilityCheckScheduled = false;
      _checkVisibility();
    });
  }

  void _checkVisibility() {
    if (!mounted) return;
    if (_failureRetryDue) {
      _retryAfterFailureIfShowing();
      return;
    }
    if (_loadedToken != _loadToken || !_isAdVisible()) {
      _refreshTimer?.cancel();
      _lastVisibleAt = null;
      return;
    }
    if (_lastVisibleAt != null) return;
    if (_drawnToken != _loadedToken) {
      _awaitDrawn();
      return;
    }
    _lastVisibleAt = DateTime.now();
    widget.onVisible?.call();
    if (mounted && _loadedToken == _loadToken) _startRefreshTimer();
  }

  /// Platform view của `AdWidget` vẽ khung đầu chậm hơn lúc Flutter thấy ô
  /// (ô trống vài trăm ms). Chờ nền tảng báo đã vẽ, tối đa [_nativeDrawWait],
  /// rồi gỡ khung chờ và kiểm tra lại để gọi `onVisible`. Gọi lúc tải xong;
  /// mỗi lượt tải chỉ hỏi một lần.
  void _awaitDrawn() {
    final token = _loadedToken;
    if (_drawWaitToken == token) return;
    _drawWaitToken = token;
    CoreAds.nativeDrawn(widget.placement)
        .timeout(_nativeDrawWait, onTimeout: () => null)
        .catchError((Object _) => null)
        .then((_) {
          if (!mounted || token != _loadedToken) return;
          setState(() => _drawnToken = token);
          _checkVisibility();
        });
  }

  bool _isAdVisible() {
    final adContext = _adKey.currentContext;
    final renderObject = adContext?.findRenderObject();
    if (adContext == null ||
        renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize ||
        !isAdHostShowing(adContext)) {
      return false;
    }

    final adBounds =
        renderObject.localToGlobal(Offset.zero) & renderObject.size;
    if (adBounds.isEmpty) return false;
    final screenSize = MediaQuery.maybeSizeOf(adContext);
    if (screenSize != null && !adBounds.overlaps(Offset.zero & screenSize)) {
      return false;
    }
    final viewport = _scrollPosition?.context.storageContext.findRenderObject();
    if (viewport is RenderBox && viewport.hasSize) {
      final viewportBounds =
          viewport.localToGlobal(Offset.zero) & viewport.size;
      if (!adBounds.overlaps(viewportBounds)) return false;
    }
    return true;
  }

  /// Hẹn refresh sau [AdsNative.refreshRate] tính từ lúc ad hiện, hoặc sau
  /// [after] nếu có (chờ hết nghỉ sau no-fill).
  void _startRefreshTimer({Duration? after}) {
    _refreshTimer?.cancel();
    final delay = widget.refreshRate;
    final lastVisibleAt = _lastVisibleAt;
    if (!_appResumed ||
        delay == null ||
        delay <= Duration.zero ||
        lastVisibleAt == null) {
      return;
    }
    final remaining = after ?? delay - DateTime.now().difference(lastVisibleAt);
    _refreshTimer = Timer(
      remaining > Duration.zero ? remaining : Duration.zero,
      () async {
        if (!mounted) return;
        if (!_isAdVisible()) {
          _lastVisibleAt = null;
          return;
        }
        // Mạng chưa ra internet: ad mới chắc không về, xoá ad cũ chỉ làm ô
        // biến mất. Giữ ad đang hiện, hẹn lại sau refreshRate.
        if (!AdsNetwork.instance.isOnline) {
          _lastVisibleAt = DateTime.now();
          _startRefreshTimer();
          return;
        }
        // Chuỗi ID đang nghỉ sau no-fill (ô khác cùng ID, lượt tải sẵn vừa
        // lỗi): tải lại lúc này trả lỗi ngay, xoá ad cũ chỉ làm ô trống. Giữ
        // ad đang hiện, hẹn lại lúc hết nghỉ.
        final backoff = CoreAds.loadBackoffRemaining(widget.placement);
        if (backoff > Duration.zero) {
          _startRefreshTimer(after: backoff);
          return;
        }
        await CoreAds.clear(widget.placement);
      },
    );
  }

  void _handlePlacementReload(AdPlacement placement) {
    if (placement == widget.placement) {
      _retry();
    }
  }

  void _handleTypeReload(AdType type) {
    if (type == widget.placement.type) {
      _retry();
    }
  }

  Widget _buildError(BuildContext context) {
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
      width: widget.width,
      height: widget.height,
      child: Center(
        child: GestureDetector(onTap: _retry, child: const Text('Retry ad')),
      ),
    );
  }
}

/// Trả ad native khi màn chứa ô đóng ([CoreAds.releaseNative]).
///
/// Ô bị huỷ lúc màn đã đóng (pop, thay màn) thì trả ngay. Ô bị huỷ khi màn vẫn
/// mở (cuộn khỏi danh sách, đổi tab) thì chưa trả, quay lại vẫn thấy ad đó như
/// RecyclerView của base Android; màn đó đóng mà không còn ô nào dùng
/// placement thì trả.
abstract final class _NativeRelease {
  static final Map<ModalRoute<Object?>, Set<AdPlacement>> _pending = {};

  static void whenHostCloses(
    AdPlacement placement,
    ModalRoute<Object?>? route,
  ) {
    if (route == null || !route.isActive) {
      unawaited(CoreAds.releaseNative(placement));
      return;
    }
    final placements = _pending[route];
    if (placements != null) {
      placements.add(placement);
      return;
    }
    _pending[route] = {placement};
    route.popped.whenComplete(() {
      for (final placement in _pending.remove(route) ?? const <AdPlacement>{}) {
        if (AdPlacementUsers.count(placement) == 0) {
          unawaited(CoreAds.releaseNative(placement));
        }
      }
    });
  }
}

class _NativePaintObserver extends SingleChildRenderObjectWidget {
  const _NativePaintObserver({required this.onPaint, required super.child});

  final VoidCallback onPaint;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderNativePaintObserver(onPaint);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderNativePaintObserver renderObject,
  ) {
    renderObject.onPaint = onPaint;
  }
}

class _RenderNativePaintObserver extends RenderProxyBox {
  _RenderNativePaintObserver(this.onPaint);

  VoidCallback onPaint;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    onPaint();
  }
}

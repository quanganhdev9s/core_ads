import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../core/config/ad_placement.dart';

/// Giữ cho ad đã tải của 1 placement chỉ hiển thị ở 1 chỗ tại 1 thời điểm.
///
/// Mỗi placement có đúng 1 ad trong cache, và AdMob không cho gắn 1 ad vào 2
/// `AdWidget` ("This AdWidget is already in the Widget tree"). Hai màn cùng nằm
/// trong stack, 2 tab, hay 2 slot trên 1 màn có thể cùng dùng 1 placement, nên
/// mọi chỗ gắn ad đều đi qua widget này:
///
/// - Chỗ đang hiện được ưu tiên giữ ad: route current, `TickerMode` bật, không
///   bị ẩn bởi `IndexedStack` / `Visibility`, và không phải trang keep-alive
///   của `PageView` / `TabBarView` đã cuộn khỏi màn.
/// - Chỗ đang giữ chỉ nhường khi có chỗ active khác cần ad của cùng placement.
///   Dialog / bottom sheet dùng placement khác không làm ad bên dưới biến mất.
/// - Chỗ không giữ ad hiện khoảng trống đúng kích thước ad để layout không nhảy.
/// - Đổi chỗ qua 2 frame: chỗ cũ bỏ `AdWidget` trước, frame sau chỗ mới mới gắn,
///   vì trong 1 frame widget mới `initState` trước khi widget cũ bị dispose.
/// - Chỗ nhận ad phát [AdMountAcquiredNotification] lên các widget cha.
class ExclusiveAdMount extends StatefulWidget {
  const ExclusiveAdMount({
    required this.placement,
    required this.child,
    super.key,
  });

  final AdPlacement placement;

  /// Widget chứa `AdWidget` của placement.
  final Widget child;

  /// [mount] (lấy từ [AdMountAcquiredNotification]) còn giữ ad của [placement].
  static bool isHolding(AdPlacement placement, Object mount) =>
      identical(_AdMountRegistry.instance._owners[placement], mount);

  @override
  State<ExclusiveAdMount> createState() => _ExclusiveAdMountState();
}

/// Một [ExclusiveAdMount] vừa nhận ad của [placement]: `AdWidget` sẽ gắn ở đó.
///
/// Phát sau frame (ngoài lúc build), trước khi `AdWidget` của chỗ mới được
/// gắn khi ad đổi chỗ, nên widget cha kịp đưa native view về layout của mình.
class AdMountAcquiredNotification extends Notification {
  const AdMountAcquiredNotification(this.placement, this.mount);

  final AdPlacement placement;

  /// Định danh chỗ giữ ad, dùng với [ExclusiveAdMount.isHolding].
  final Object mount;
}

class _ExclusiveAdMountState extends State<ExclusiveAdMount> {
  late AdPlacement _placement;
  bool _owns = false;
  bool _active = true;
  bool _visible = true;
  ModalRoute<Object?>? _route;
  List<ScrollPosition> _scrollPositions = const [];

  @override
  void initState() {
    super.initState();
    _placement = widget.placement;
    _owns = _AdMountRegistry.instance.add(this);
    if (_owns) _notifyAcquiredAfterFrame();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (!identical(route, _route)) {
      _route?.animation?.removeStatusListener(_onRouteAnimation);
      _route = route;
      _route?.animation?.addStatusListener(_onRouteAnimation);
    }
    // IndexedStack (bottom nav giữ state) không tắt TickerMode của tab ẩn,
    // chỉ báo ẩn qua Visibility.of; Visibility(maintainState) báo cả hai.
    _visible = TickerMode.valuesOf(context).enabled && Visibility.of(context);
    _listenToScrollables();
    _updateActive();
  }

  // Trang keep-alive của PageView / TabBarView chỉ ra khỏi màn (hay quay lại)
  // khi cuộn, nên nghe mọi Scrollable bên trên để xét lại chỗ giữ ad.
  void _listenToScrollables() {
    final positions = <ScrollPosition>[];
    var scrollable = Scrollable.maybeOf(context);
    while (scrollable != null) {
      positions.add(scrollable.position);
      scrollable = scrollable.context
          .findAncestorStateOfType<ScrollableState>();
    }
    if (listEquals(positions, _scrollPositions)) return;
    for (final position in _scrollPositions) {
      position.removeListener(_onScroll);
    }
    _scrollPositions = positions;
    for (final position in positions) {
      position.addListener(_onScroll);
    }
  }

  void _onScroll() => _AdMountRegistry.instance.scheduleIfShared(_placement);

  bool get _scrolling =>
      _scrollPositions.any((position) => position.isScrollingNotifier.value);

  /// Đang hiện: active và không phải trang keep-alive đã cuộn khỏi màn.
  /// Chỉ gọi sau layout (post-frame).
  bool get _showing => _active && !_inKeepAliveBucket();

  /// Sliver (PageView, TabBarView, ListView) giữ state trang keep-alive đã
  /// cuộn khỏi màn nhưng không vẽ trang đó.
  bool _inKeepAliveBucket() {
    RenderObject? child = context.findRenderObject();
    var parent = child?.parent;
    while (child != null && parent != null) {
      if (parent is RenderSliverMultiBoxAdaptor &&
          child is RenderBox &&
          !parent.paintsChild(child)) {
        return true;
      }
      child = parent;
      parent = parent.parent;
    }
    return false;
  }

  // Route bị pop không được dựng lại trong lúc animation chạy ngược, nên
  // nghe animation để nhường ad ngay cho màn bên dưới.
  void _onRouteAnimation(AnimationStatus status) {
    if (mounted) _updateActive();
  }

  void _updateActive() {
    final route = _route;
    final active =
        _visible &&
        (route == null ||
            route.isCurrent &&
                route.animation?.status != AnimationStatus.reverse);
    if (active == _active) return;
    _active = active;
    _AdMountRegistry.instance.schedule(_placement);
  }

  @override
  void didUpdateWidget(covariant ExclusiveAdMount oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.placement == widget.placement) return;
    // AdWidget của placement cũ còn trong cây đến hết frame này.
    _AdMountRegistry.instance.remove(this, stillMounted: _owns);
    _placement = widget.placement;
    _owns = _AdMountRegistry.instance.add(this);
    if (_owns) _notifyAcquiredAfterFrame();
  }

  @override
  void dispose() {
    _route?.animation?.removeStatusListener(_onRouteAnimation);
    for (final position in _scrollPositions) {
      position.removeListener(_onScroll);
    }
    _AdMountRegistry.instance.remove(this, stillMounted: false);
    super.dispose();
  }

  /// Gọi từ post-frame của registry (ngoài lúc build).
  void _setOwns(bool owns) {
    if (!mounted || _owns == owns) return;
    setState(() => _owns = owns);
    if (owns) _notifyAcquired();
  }

  /// Nhận ad ngay lúc tạo / đổi placement (đang build): báo sau frame.
  void _notifyAcquiredAfterFrame() {
    SchedulerBinding.instance.addPostFrameCallback((_) => _notifyAcquired());
  }

  void _notifyAcquired() {
    if (!mounted || !_owns) return;
    AdMountAcquiredNotification(_placement, this).dispatch(context);
  }

  @override
  Widget build(BuildContext context) {
    if (_owns) {
      return _SizeRecorder(
        onSize: (size) =>
            _AdMountRegistry.instance.recordSize(_placement, size),
        child: widget.child,
      );
    }
    return SizedBox.fromSize(
      size: _AdMountRegistry.instance.sizeOf(_placement) ?? Size.zero,
    );
  }
}

/// Đếm widget ad (`AdsBanner`, `AdsNative`) đang dùng mỗi placement.
///
/// Placement dùng chung giữa các màn chỉ được xoá khỏi cache (`clearOnDispose`)
/// khi widget cuối cùng dùng nó rời đi; nếu không, pop màn trên sẽ xoá mất ad
/// mà màn dưới vừa nhận lại và buộc tải lại.
abstract final class AdPlacementUsers {
  static final Map<AdPlacement, int> _counts = {};

  static void add(AdPlacement placement) =>
      _counts.update(placement, (count) => count + 1, ifAbsent: () => 1);

  /// Số widget đang dùng [placement].
  static int count(AdPlacement placement) => _counts[placement] ?? 0;

  /// Bỏ 1 widget; trả true khi không còn widget nào dùng [placement].
  static bool remove(AdPlacement placement) {
    final count = (_counts[placement] ?? 1) - 1;
    if (count > 0) {
      _counts[placement] = count;
      return false;
    }
    _counts.remove(placement);
    return true;
  }
}

/// Ai đang giữ ad của từng placement.
final class _AdMountRegistry {
  _AdMountRegistry._();

  static final instance = _AdMountRegistry._();

  final Map<AdPlacement, Set<_ExclusiveAdMountState>> _slots = {};
  final Map<AdPlacement, _ExclusiveAdMountState> _owners = {};

  /// Placement vừa có chỗ bỏ `AdWidget`; chưa giao cho chỗ khác đến frame sau.
  final Set<AdPlacement> _cooling = {};
  final Map<AdPlacement, Size> _sizes = {};
  final Set<AdPlacement> _pending = {};
  final Set<AdPlacement> _warned = {};
  bool _flushScheduled = false;

  /// Đăng ký 1 chỗ; trả true khi chỗ đó được giữ ad ngay (chưa ai giữ).
  bool add(_ExclusiveAdMountState slot) {
    final placement = slot._placement;
    (_slots[placement] ??= <_ExclusiveAdMountState>{}).add(slot);
    if (_owners[placement] == null && !_cooling.contains(placement)) {
      _owners[placement] = slot;
      return true;
    }
    schedule(placement);
    return false;
  }

  /// Bỏ 1 chỗ. [stillMounted]: `AdWidget` của chỗ đó còn trong cây đến hết
  /// frame hiện tại, nên chỗ khác phải đợi frame sau mới được gắn.
  void remove(_ExclusiveAdMountState slot, {required bool stillMounted}) {
    final placement = slot._placement;
    final slots = _slots[placement];
    slots?.remove(slot);
    if (slots != null && slots.isEmpty) _slots.remove(placement);
    if (_owners[placement] == slot) {
      _owners.remove(placement);
      if (stillMounted) {
        _cooling.add(placement);
        _afterNextFrame(placement);
        return;
      }
    }
    schedule(placement);
  }

  void recordSize(AdPlacement placement, Size size) {
    _sizes[placement] = size;
  }

  Size? sizeOf(AdPlacement placement) => _sizes[placement];

  /// Khi cuộn: chỉ xét lại placement đang có từ 2 chỗ trở lên.
  void scheduleIfShared(AdPlacement placement) {
    if ((_slots[placement]?.length ?? 0) > 1) schedule(placement);
  }

  /// Xét lại chỗ giữ ad của [placement] sau frame hiện tại.
  void schedule(AdPlacement placement) {
    _pending.add(placement);
    if (_flushScheduled) return;
    _flushScheduled = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) => _flush())
      ..ensureVisualUpdate();
  }

  /// Hết "nguội" sau khi `AdWidget` cũ đã bị dispose: gọi trong lúc build thì
  /// callback chạy sau frame này (dispose xảy ra cuối frame, trước
  /// post-frame); gọi trong post-frame thì callback chạy sau frame kế tiếp,
  /// lúc chỗ cũ đã dựng lại thành khoảng trống.
  void _afterNextFrame(AdPlacement placement) {
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _cooling.remove(placement);
        _reconcile(placement);
      })
      ..ensureVisualUpdate();
  }

  void _flush() {
    _flushScheduled = false;
    final placements = _pending.toList();
    _pending.clear();
    placements.forEach(_reconcile);
  }

  void _reconcile(AdPlacement placement) {
    final slots = _slots[placement];
    if (slots == null || slots.isEmpty) {
      if (_owners[placement] == null && !_cooling.contains(placement)) {
        _sizes.remove(placement);
      }
      return;
    }
    if (_cooling.contains(placement)) return;
    final owner = _owners[placement];
    final active = slots.where((slot) => slot._showing).toList();
    _warnIfShared(placement, active.length);

    final _ExclusiveAdMountState desired;
    if (owner != null && (active.isEmpty || active.contains(owner))) {
      desired = owner;
    } else {
      desired = active.isNotEmpty ? active.first : owner ?? slots.first;
    }
    if (desired == owner) return;

    if (owner != null) {
      // Bỏ AdWidget ở chỗ cũ frame này, giao cho chỗ mới ở frame sau.
      _owners.remove(placement);
      owner._setOwns(false);
      _cooling.add(placement);
      _afterNextFrame(placement);
      return;
    }
    _owners[placement] = desired;
    desired._setOwns(true);
  }

  /// Cảnh báo khi 2+ chỗ active dùng chung placement vẫn còn ở frame sau
  /// (lúc chuyển màn có thể trùng 1 frame trước khi màn cũ thôi current).
  void _warnIfShared(AdPlacement placement, int activeCount) {
    if (!kDebugMode || activeCount < 2 || _warned.contains(placement)) return;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        final showing =
            _slots[placement]?.where((slot) => slot._showing).toList() ??
            const <_ExclusiveAdMountState>[];
        // Đang vuốt / chuyển tab thì 2 trang cùng hiện là bình thường.
        if (showing.length < 2 ||
            showing.any((slot) => slot._scrolling) ||
            !_warned.add(placement)) {
          return;
        }
        debugPrint(
          '[CORE_ADS] ${placement.key} is shown in ${showing.length} places '
          'at once; only one shows the ad. Use a separate placement for each '
          'position.',
        );
      })
      ..ensureVisualUpdate();
  }
}

/// Ghi lại kích thước ad để chỗ không giữ ad chừa đúng khoảng trống.
class _SizeRecorder extends SingleChildRenderObjectWidget {
  const _SizeRecorder({required this.onSize, required super.child});

  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeRecorder(onSize);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderSizeRecorder renderObject,
  ) {
    renderObject.onSize = onSize;
  }
}

class _RenderSizeRecorder extends RenderProxyBox {
  _RenderSizeRecorder(this.onSize);

  ValueChanged<Size> onSize;

  @override
  void performLayout() {
    super.performLayout();
    onSize(size);
  }
}

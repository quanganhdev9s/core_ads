import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../../app_ads.dart';
import '../../core/enums/ad_type.dart';
import '../../core/l10n/ad_strings.dart';
import '../../core/results/ad_failure.dart';
import '../../core/network/ads_network.dart';
import '../../script/ad_scenario_coordinator.dart';
import 'ads_native.dart';
import 'full_screen_native_backdrop.dart';
import 'native_ad_type.dart';
import 'native_ad_close_button.dart';

/// Hiển thị native ad toàn màn hình của một bước trong kịch bản ads.
///
/// [AdsNative] tải ad; khi ad thật sự xuất hiện, `waitTime` (`wait_ms`) bắt
/// đầu đếm ngược ở góc trên phải (5000 → 5, 4, 3, 2, 1, như base Android; số
/// ở giữa, viền là vòng tiến trình chạy theo thời gian chờ), hết giờ mới hiện
/// nút đóng; `waitTime` bằng 0 thì hiện nút ngay. Mỗi lần ad mới xuất hiện, `refreshRate` bắt đầu đếm để tải
/// lại trong lúc màn hình còn mở. Native phủ vùng Safe Area, nền màn hình cùng
/// màu với template Full đang dùng. App quyết định điều hướng qua [onClose].
///
/// Android (như base 1.1.1): nút đóng / Next / đếm ngược vùng bấm 56, vòng tròn
/// 40 viền trắng, trong vành đệm 8 nuốt chạm; cả cụm nằm trong dải 72 trên
/// cùng mà mẫu Full Android chừa trống, không đè lên quảng cáo (xem
/// [FullScreenCloseMetrics]). iOS: nút 48 / tròn 28 đè lên góc ad.
class AdsFullScreenNative extends StatefulWidget {
  const AdsFullScreenNative({
    required this.step,
    required this.onClose,
    super.key,
    this.loading,
    this.error,
    this.closeButton,
    this.textCloseButton,
    this.nextLabel,
    this.onVisible,
    this.onFailed,
  });

  final AdScenarioStep step;
  final VoidCallback onClose;
  final Widget? loading;
  final Widget? error;
  final Widget? closeButton;
  final bool? textCloseButton;

  /// Chữ của nút đóng dạng chữ ([textCloseButton]); null = "Next" có sẵn của
  /// package theo ngôn ngữ app.
  final AdTextBuilder? nextLabel;
  final VoidCallback? onVisible;
  final void Function(AdFailure failure)? onFailed;

  @override
  State<AdsFullScreenNative> createState() => _AdsFullScreenNativeState();
}

class _AdsFullScreenNativeState extends State<AdsFullScreenNative>
    with WidgetsBindingObserver {
  Timer? _closeTimer;
  Timer? _refreshTimer;
  bool _firstAdAppeared = false;
  bool _showClose = false;

  /// Số giây đếm ngược đang hiện trước khi có nút đóng; null = không đếm.
  int? _secondsLeft;
  bool _appResumed = true;
  DateTime? _firstVisibleAt;
  DateTime? _lastVisibleAt;

  @override
  void initState() {
    super.initState();
    assert(widget.step.placement.type == AdType.native);
    WidgetsBinding.instance.addObserver(this);
    _appResumed =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didUpdateWidget(covariant AdsFullScreenNative oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.step.placement != widget.step.placement) {
      _closeTimer?.cancel();
      _refreshTimer?.cancel();
      _firstAdAppeared = false;
      _showClose = false;
      _secondsLeft = null;
      _firstVisibleAt = null;
      _lastVisibleAt = null;
    } else if (oldWidget.step.waitTime != widget.step.waitTime ||
        oldWidget.step.refreshRate != widget.step.refreshRate) {
      _closeTimer?.cancel();
      if (_firstAdAppeared && !_showClose) _startCloseTimer();
      if (_firstAdAppeared) _startRefreshTimer();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _closeTimer?.cancel();
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    if (!_appResumed) {
      _refreshTimer?.cancel();
    } else if (_firstAdAppeared) {
      _lastVisibleAt = DateTime.now();
      _startRefreshTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final factoryId = widget.step.placement.nativeFactoryId;
    final textClose =
        widget.textCloseButton ??
        switch (defaultTargetPlatform) {
          TargetPlatform.android => factoryId == NativeAdType.full5.factoryId,
          TargetPlatform.iOS => factoryId == NativeAdType.full3.factoryId,
          _ => false,
        };
    return FullScreenNativeBackdrop(
      placement: widget.step.placement,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => Stack(
            fit: StackFit.expand,
            children: [
              AdsNative(
                placement: widget.step.placement,
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                loading: widget.loading,
                error: widget.error,
                // Đóng màn: ad đã có impression thì bỏ, chưa kịp hiện thì giữ
                // cho lần sau (mặc định của AdsNative).
                onVisible: _onNativeVisible,
                onFailed: _onNativeFailed,
              ),
              if (_closeControl(textClose) case final control?)
                Positioned(
                  top: 0,
                  right: _largeClose || !textClose ? 0 : 12,
                  child: _largeClose
                      ? FullScreenCloseRing(child: control)
                      : control,
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Nút đóng cỡ lớn trong dải trên cùng của mẫu Full Android (base 1.1.1).
  bool get _largeClose => defaultTargetPlatform == TargetPlatform.android;

  /// Nút đóng, hoặc số đếm ngược trước khi có nút; null khi chưa có gì.
  Widget? _closeControl(bool textClose) {
    final large = _largeClose;
    final dimension = large ? FullScreenCloseMetrics.button : 48.0;
    final circle = large ? FullScreenCloseMetrics.circle : 28.0;
    final textWidth = large ? FullScreenCloseMetrics.textButtonWidth : 56.0;
    if (_showClose) {
      return NativeAdCloseButton(
        onPressed: widget.onClose,
        textButton: textClose,
        label: widget.nextLabel,
        dimension: dimension,
        circleDimension: circle,
        textButtonWidth: textWidth,
        emphasized: large,
        child: widget.closeButton,
      );
    }
    if (_secondsLeft case final seconds?) {
      return NativeAdCountdown(
        seconds: seconds,
        total: widget.step.waitTime,
        startedAt: _firstVisibleAt,
        textButton: textClose,
        dimension: dimension,
        circleDimension: circle,
        textButtonWidth: textWidth,
        emphasized: large,
      );
    }
    return null;
  }

  void _onNativeVisible() {
    if (!mounted) return;
    widget.onVisible?.call();
    final now = DateTime.now();
    _lastVisibleAt = now;
    if (!_firstAdAppeared) {
      _firstAdAppeared = true;
      _firstVisibleAt = now;
      _startCloseTimer();
    }
    _startRefreshTimer();
  }

  void _onNativeFailed(AdFailure failure) {
    _refreshTimer?.cancel();
    if (!_firstAdAppeared && !_showClose) {
      _closeTimer?.cancel();
      setState(() {
        _secondsLeft = null;
        _showClose = true;
      });
    }
    widget.onFailed?.call(failure);
  }

  /// Đếm ngược `waitTime` tính từ lúc ad hiện lần đầu: hiện số giây còn lại
  /// (làm tròn lên), đổi số mỗi khi qua một mốc giây, hết giờ thì hiện nút
  /// đóng. 2500 ms → 3 (0,5 s), 2, 1. Lịch tính một lần lúc bắt đầu; các nhịp
  /// sau chỉ dựa vào hẹn giờ.
  void _startCloseTimer() {
    _closeTimer?.cancel();
    final delay = widget.step.waitTime;
    final elapsed = DateTime.now().difference(_firstVisibleAt!);
    final remaining = delay == null ? Duration.zero : delay - elapsed;
    _countdown(remaining);
  }

  void _countdown(Duration remaining) {
    if (!mounted) return;
    if (remaining <= Duration.zero) {
      setState(() {
        _secondsLeft = null;
        _showClose = true;
      });
      return;
    }
    final seconds = (remaining.inMilliseconds + 999) ~/ 1000;
    setState(() => _secondsLeft = seconds);
    final hold = remaining - Duration(seconds: seconds - 1);
    _closeTimer = Timer(hold, () => _countdown(remaining - hold));
  }

  /// Hẹn refresh sau `refreshRate` tính từ lúc ad hiện, hoặc sau [after]
  /// nếu có (chờ hết nghỉ sau no-fill).
  void _startRefreshTimer({Duration? after}) {
    _refreshTimer?.cancel();
    final delay = widget.step.refreshRate;
    if (!_appResumed || delay == null || delay <= Duration.zero) return;
    final elapsed = DateTime.now().difference(_lastVisibleAt!);
    final remaining = after ?? delay - elapsed;
    _refreshTimer = Timer(
      remaining > Duration.zero ? remaining : Duration.zero,
      () async {
        if (!mounted) return;
        // Màn bị che, hoặc mạng chưa ra internet (ad mới chắc không về): giữ
        // ad đang hiện, hẹn lại sau refreshRate.
        if (ModalRoute.of(context)?.isCurrent == false ||
            !AdsNetwork.instance.isOnline) {
          _lastVisibleAt = DateTime.now();
          _startRefreshTimer();
          return;
        }
        // Chuỗi ID đang nghỉ sau no-fill: giữ ad đang hiện, hẹn lại lúc hết
        // nghỉ.
        final backoff = CoreAds.loadBackoffRemaining(widget.step.placement);
        if (backoff > Duration.zero) {
          _startRefreshTimer(after: backoff);
          return;
        }
        await CoreAds.clear(widget.step.placement);
      },
    );
  }
}

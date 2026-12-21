import 'dart:async';

import 'package:core_ads/core_ads.dart';
import 'package:flutter/material.dart';

import '../../ads/demo_ad_keys.dart';
import '../../ads/demo_ads_controller.dart';
import 'demo_screen_widgets.dart';
import 'home_screen.dart';

/// Onboarding 4 trang, như `feature/onboarding` của base Android:
/// - mỗi trang có native riêng (`native_onboarding_<trang>`); chấm chỉ trang
///   và nút Next nằm trong từng trang nên trượt cùng trang, xếp theo
///   `onboarding_pages` của chính trang đó;
/// - Next hiện khi xong cả `next_delay_ms` lẫn native của trang
///   ([_IntroScreenState._afterDelay]); chưa hiện thì vẫn giữ chỗ, để lúc hiện
///   không đẩy nội dung;
/// - vuốt (`onboarding_swipe`) chỉ được khi Next của trang đang xem đã hiện;
/// - đi tiếp từ trang nằm trong `native_full_onboarding.pages` thì hiện native
///   toàn màn giữa hai trang (package lo).
///
/// Logic nút Next là của app. Package chỉ báo trạng thái native của ô
/// (`CoreAdSlot.onStatusChanged`).
class IntroScreen extends StatefulWidget {
  const IntroScreen({required this.ads, super.key});

  final DemoAdsController ads;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  static const _pageCount = 4;

  /// Chờ native của trang tối đa bao lâu, tính từ lúc vào trang (chạy song
  /// song với `next_delay_ms`), như `NATIVE_WAIT_MS` của base Android.
  static const _nativeWait = Duration(seconds: 3);

  /// Chỗ dành cho native khi trang có native, như `minHeight` của
  /// `native_container` bên Android: native không có thì nội dung không nhảy
  /// hết cỡ.
  static const _nativeMinHeight = 120.0;

  static const _slide = Duration(milliseconds: 300);

  final _pages = PageController();
  final _clock = Stopwatch()..start();

  /// Trang đang xem, đếm từ 1.
  int _page = 1;

  /// Trang đã hiện Next: quay lại thì hiện ngay.
  final _revealed = <int>{};

  /// Trang mà native đã có kết quả: đã hiện (`shown`) hoặc chắc chắn không có
  /// (`unavailable`), như `onShown` / `onUnavailable` của base Android. Tải
  /// xong (`loaded`) chưa tính: ad chưa nằm trên màn, Next hiện lúc đó sẽ hiện
  /// trước native.
  final _nativeSettled = <int>{};

  /// Trạng thái native gần nhất của mỗi trang (hiện trong demo).
  final _nativeStatus = <int, AdSlotStatus>{};

  /// Hết `next_delay_ms` mà native chưa có kết quả: vòng xoay ở chỗ nút Next.
  bool _waitingNative = false;
  Timer? _revealTimer;
  Duration _pageEnteredAt = Duration.zero;

  AdScriptSettings get _settings => widget.ads.ads.script.settings;

  @override
  void initState() {
    super.initState();
    // Lần đầu app tải sẵn native toàn màn, các trang sau package tự lo.
    widget.ads.preloadOnboardingAds();
    _enterPage(1);
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  /// Native cuối trang [page] đang bật (không Premium, có trong JSON): Next
  /// chờ native. Như `waitsForNative` của base Android.
  bool _waitsForNative(int page) =>
      widget.ads.ads.resolve(DemoAdKeys.nativeOnboarding(page)).isEnabled;

  /// Vào trang [page]: trang đã hiện Next thì thôi; chưa thì bắt đầu chờ.
  /// Chỉ đổi trường, người gọi tự `setState`.
  void _enterPage(int page) {
    _revealTimer?.cancel();
    _waitingNative = false;
    _page = page;
    if (_revealed.contains(page)) return;
    _pageEnteredAt = _clock.elapsed;
    _revealTimer = Timer(
      _settings.onboardingPage(page).nextDelay,
      () => _afterDelay(page),
    );
  }

  /// Hết `next_delay_ms`. Next hiện ngay nếu trang không chờ native hoặc
  /// native đã có kết quả; không thì chờ native tới hết 3 giây tính từ lúc
  /// vào trang. Tổng thời gian chờ là
  /// max(`next_delay_ms`, min(native có kết quả, 3 giây)). Native `pending`
  /// (quảng cáo chưa dùng được) chưa tính là có kết quả.
  ///
  /// Mạng chỉ tính qua trạng thái ô: mất mạng hẳn thì package không gửi
  /// request, ô báo `unavailable` ngay nên Next chỉ chờ `next_delay_ms`; Wi-Fi
  /// không ra internet thì request vẫn gửi, Next chờ native như thường. Khác
  /// `awaitReveal` của base Android (không chờ khi mạng chưa `VALIDATED`, dù
  /// request vẫn gửi).
  void _afterDelay(int page) {
    if (!mounted || page != _page) return;
    if (!_waitsForNative(page) || _nativeSettled.contains(page)) {
      _reveal(page);
      return;
    }
    final left = _nativeWait - (_clock.elapsed - _pageEnteredAt);
    if (left <= Duration.zero) {
      _reveal(page);
      return;
    }
    setState(() => _waitingNative = true);
    _revealTimer = Timer(left, () => _reveal(page));
  }

  void _reveal(int page) {
    _revealTimer?.cancel();
    if (!mounted || page != _page || _revealed.contains(page)) return;
    final waited = _clock.elapsed - _pageEnteredAt;
    // Như log `AdsOnboarding` của base Android.
    widget.ads.log(
      'intro $page: Next after ${waited.inMilliseconds} ms · next_delay_ms: '
      '${_settings.onboardingPage(page).nextDelay.inMilliseconds} · native: '
      '${_nativeStatus[page]?.name ?? '-'} · online=${CoreAds.isOnline}',
    );
    setState(() {
      _revealed.add(page);
      _waitingNative = false;
    });
  }

  void _onNativeStatus(int page, AdSlotStatus status) {
    if (!mounted) return;
    setState(() => _nativeStatus[page] = status);
    if (status != AdSlotStatus.shown && status != AdSlotStatus.unavailable) {
      return;
    }
    if (_nativeSettled.add(page) &&
        status == AdSlotStatus.shown &&
        page < _pageCount) {
      // Native trang này đã hiện thì tải trước native trang sau. Base Android
      // tải trước cả khi trang này không có native. Placement tắt thì
      // preloadNative không làm gì.
      unawaited(
        widget.ads.ads.preloadNative(DemoAdKeys.nativeOnboarding(page + 1)),
      );
    }
    if (page == _page && _waitingNative) _reveal(page);
  }

  bool get _canSwipe =>
      _settings.onboardingSwipe &&
      _revealed.contains(_page) &&
      !widget.ads.isBusy;

  Future<void> _next() async {
    final page = _page;
    if (widget.ads.isBusy || !_revealed.contains(page)) return;
    if (page < _pageCount) {
      // Truyền số trang vừa xong (từ 1); package chèn native full khi số
      // trang nằm trong `pages`. Không gọi sau trang cuối.
      await widget.ads.showOnboardingAds(context, page);
      if (!mounted || _page != page) return;
      setState(() => _enterPage(page + 1));
      await _pages.animateToPage(page, duration: _slide, curve: Curves.easeOut);
      return;
    }
    await widget.ads.showFullscreenAds(
      context,
      DemoAdKeys.interOnboarding,
      onComplete: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => HomeScreen(ads: widget.ads),
        ),
      ),
    );
  }

  /// Vuốt xong và dừng ở trang mới. Vuốt tới thì hiện native toàn màn giữa
  /// hai trang như khi bấm Next; trang mới bắt đầu chờ Next sau đó.
  Future<void> _onPageSettled(int page) async {
    final previous = _page;
    if (page == previous) return;
    if (page > previous) {
      await widget.ads.showOnboardingAds(context, previous);
      if (!mounted) return;
    }
    setState(() => _enterPage(page));
  }

  @override
  Widget build(BuildContext context) => DemoScreenScaffold(
    ads: widget.ads,
    title: 'Intro',
    scrollable: false,
    body: (context) => NotificationListener<ScrollEndNotification>(
      onNotification: (notification) {
        final metrics = notification.metrics;
        if (notification.depth == 0 && metrics is PageMetrics) {
          final page = metrics.page;
          if (page != null) unawaited(_onPageSettled(page.round() + 1));
        }
        return false;
      },
      child: PageView.builder(
        controller: _pages,
        physics: _canSwipe ? null : const NeverScrollableScrollPhysics(),
        itemCount: _pageCount,
        itemBuilder: (context, index) => _IntroPage(
          page: index + 1,
          pageCount: _pageCount,
          setup: _settings.onboardingPage(index + 1),
          native: _native(context, index + 1),
          nativeStatus: _nativeStatus[index + 1],
          nextShown: _revealed.contains(index + 1),
          waitingNative: index + 1 == _page && _waitingNative,
          onNext: _next,
        ),
      ),
    ),
  );

  Widget _native(BuildContext context, int page) {
    final waitsForNative = _waitsForNative(page);
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: waitsForNative ? _nativeMinHeight : 0,
        // Native không chiếm quá 40% màn, như `AdFitFrame` của base Android.
        maxHeight: MediaQuery.sizeOf(context).height * 0.4,
      ),
      child: CoreAdSlot(
        controller: widget.ads.ads,
        placementKey: DemoAdKeys.nativeOnboarding(page),
        safeAreaBottom: false,
        onStatusChanged: (status) => _onNativeStatus(page, status),
      ),
    );
  }
}

/// Một trang nội dung: minh hoạ co theo chỗ trống, tiêu đề, mô tả, native và
/// cụm chấm + Next của trang.
class _IntroPage extends StatelessWidget {
  const _IntroPage({
    required this.page,
    required this.pageCount,
    required this.setup,
    required this.native,
    required this.nativeStatus,
    required this.nextShown,
    required this.waitingNative,
    required this.onNext,
  });

  final int page;
  final int pageCount;
  final AdOnboardingPageSettings setup;
  final Widget native;
  final AdSlotStatus? nativeStatus;
  final bool nextShown;
  final bool waitingNative;
  final VoidCallback onNext;

  static const _icons = [
    Icons.auto_awesome,
    Icons.bolt,
    Icons.favorite,
    Icons.rocket_launch,
  ];

  bool get _isLast => page == pageCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final useText = setup.nextStyle == AdNextButtonStyle.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: FittedBox(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Icon(
                          _icons[(page - 1) % _icons.length],
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 0),
          child: Column(
            children: [
              Text(
                'Intro $page / $pageCount',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              Text(
                'next_delay_ms: ${setup.nextDelay.inMilliseconds} · '
                'next_style: ${setup.nextStyle.key} · '
                'indicator: ${setup.indicatorPosition.key}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              Text(
                '${DemoAdKeys.nativeOnboarding(page)}: '
                '${nativeStatus?.name ?? '-'}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        if (useText) ...[
          // Design "Button text": một hàng trên native, chấm trái, Next phải.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _dots(theme),
                  ),
                ),
                _nextSlot(
                  TextButton(
                    onPressed: onNext,
                    child: Text(_isLast ? 'Get Started' : 'Next'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          native,
        ] else ...[
          const SizedBox(height: 16),
          native,
          // Design "Button dài": cụm ở cuối trang theo `indicator_position`.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: _buttonControls(theme),
          ),
        ],
      ],
    );
  }

  Widget _buttonControls(ThemeData theme) {
    final label = Text(_isLast ? 'Get Started' : 'Next');
    final position = setup.indicatorPosition;
    final inRow =
        position == AdIndicatorPosition.left ||
        position == AdIndicatorPosition.right;
    // Nút dài rộng hết hàng khi xếp cột, vừa chữ khi chung hàng với chấm.
    final button = _nextSlot(
      inRow
          ? FilledButton(onPressed: onNext, child: label)
          : SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: onNext, child: label),
            ),
    );
    final dots = _dots(theme);
    return switch (position) {
      AdIndicatorPosition.above => Column(
        children: [
          if (setup.showDots) ...[dots, const SizedBox(height: 8)],
          button,
        ],
      ),
      AdIndicatorPosition.below => Column(
        children: [
          button,
          if (setup.showDots) ...[const SizedBox(height: 8), dots],
        ],
      ),
      AdIndicatorPosition.left => Row(
        children: [
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: dots),
          ),
          button,
        ],
      ),
      AdIndicatorPosition.right => Row(
        children: [
          button,
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: dots),
          ),
        ],
      ),
    };
  }

  /// Chấm chỉ trang; `show_dots: false` thì giữ chỗ trống trong hàng.
  Widget _dots(ThemeData theme) => Visibility(
    visible: setup.showDots,
    maintainSize: true,
    maintainAnimation: true,
    maintainState: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 1; index <= pageCount; index++)
          Padding(
            padding: const EdgeInsets.all(3),
            child: Icon(
              index == page ? Icons.circle : Icons.circle_outlined,
              size: 10,
              color: theme.colorScheme.primary,
            ),
          ),
      ],
    ),
  );

  /// Next chưa hiện thì giữ chỗ (như INVISIBLE bên Android); đang chờ native
  /// thì vòng xoay nằm ở chỗ nút.
  Widget _nextSlot(Widget button) => Stack(
    alignment: Alignment.center,
    children: [
      Visibility(
        visible: nextShown,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: button,
      ),
      if (waitingNative)
        const SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
    ],
  );
}

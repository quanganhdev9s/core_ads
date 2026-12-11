import 'dart:async';

import 'package:core_ads/core_ads.dart';
import 'package:flutter/material.dart';

import '../../ads/demo_ad_keys.dart';
import '../../ads/demo_ads_controller.dart';
import 'demo_screen_widgets.dart';
import 'home_screen.dart';

/// Onboarding 4 trang. Mỗi trang có native riêng (`native_onboarding_<trang>`)
/// và thiết lập nút Next / chấm chỉ trang theo `onboarding_pages`.
class IntroScreen extends StatefulWidget {
  const IntroScreen({required this.ads, super.key});

  final DemoAdsController ads;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  static const _pageCount = 4;

  int page = 1;
  bool _nextReady = true;
  Timer? _nextTimer;

  AdScriptSettings get _settings => widget.ads.ads.script.settings;

  @override
  void initState() {
    super.initState();
    // Lần đầu app tải sẵn native toàn màn, các trang sau package tự lo.
    widget.ads.preloadOnboardingAds();
    _scheduleNext();
  }

  @override
  void dispose() {
    _nextTimer?.cancel();
    super.dispose();
  }

  void _scheduleNext() {
    _nextTimer?.cancel();
    final delay = _settings.onboardingPage(page).nextDelay;
    _nextReady = delay == Duration.zero;
    if (!_nextReady) {
      _nextTimer = Timer(delay, () {
        if (mounted) setState(() => _nextReady = true);
      });
    }
  }

  Future<void> _advance() async {
    if (widget.ads.isBusy || !_nextReady) return;
    if (page < _pageCount) {
      // Truyền số trang vừa xong (từ 1); package chèn native full khi số
      // trang nằm trong `pages`. Không gọi sau trang cuối.
      await widget.ads.showOnboardingAds(context, page);
      if (mounted) {
        setState(() {
          page++;
          _scheduleNext();
        });
      }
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

  @override
  Widget build(BuildContext context) => DemoScreenScaffold(
    ads: widget.ads,
    title: 'Intro',
    body: (context) {
      final pageSettings = _settings.onboardingPage(page);
      final canAdvance = !widget.ads.isBusy && _nextReady;
      final dots = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var index = 1; index <= _pageCount; index++)
            Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                index == page ? Icons.circle : Icons.circle_outlined,
                size: 10,
              ),
            ),
        ],
      );
      final next = Center(
        child: pageSettings.nextStyle == AdNextButtonStyle.icon
            ? IconButton.filled(
                onPressed: canAdvance ? _advance : null,
                icon: const Icon(Icons.arrow_forward),
              )
            : FilledButton(
                onPressed: canAdvance ? _advance : null,
                child: Text(page < _pageCount ? 'Next' : 'Get Started'),
              ),
      );
      return GestureDetector(
        onHorizontalDragEnd: _settings.onboardingSwipe
            ? (details) {
                if ((details.primaryVelocity ?? 0) < 0) _advance();
              }
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Intro $page / $_pageCount'),
            DemoInlineAdCard(
              key: ValueKey(page),
              ads: widget.ads,
              placementKey: DemoAdKeys.nativeOnboarding(page),
            ),
            const SizedBox(height: 12),
            ...switch (pageSettings.indicatorPosition) {
              _ when !pageSettings.showDots => [next],
              AdIndicatorPosition.above => [dots, next],
              AdIndicatorPosition.below => [next, dots],
              AdIndicatorPosition.left => [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [dots, next],
                ),
              ],
              AdIndicatorPosition.right => [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [next, dots],
                ),
              ],
            },
          ],
        ),
      );
    },
  );
}

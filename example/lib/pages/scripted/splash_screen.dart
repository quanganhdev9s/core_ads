import 'package:flutter/material.dart';

import '../../ads/demo_ad_keys.dart';
import '../../ads/demo_ads_controller.dart';
import 'demo_screen_widgets.dart';
import 'language_screen.dart';

/// Màn Splash: native ở chân màn hình và quảng cáo `ads_splash`.
///
/// App chờ tải tối đa `splash_timeout_ms` (truyền làm `readyTimeout`); quá hạn
/// hoặc không tải được thì vào app luôn, package đánh dấu để bù 1 inter ở
/// `splash_fallback`.
class SplashScreen extends StatefulWidget {
  const SplashScreen({required this.ads, super.key});

  final DemoAdsController ads;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.ads.showSplash(context, onComplete: _advance);
    });
  }

  void _advance() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => LanguageScreen(ads: widget.ads),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DemoScreenScaffold(
    ads: widget.ads,
    title: 'Splash',
    body: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Splash: native_splash + ads_splash '
          '(timeout ${widget.ads.ads.script.settings.splashTimeout.inSeconds}s)',
        ),
        DemoInlineAdCard(
          ads: widget.ads,
          placementKey: DemoAdKeys.nativeSplash,
        ),
        const SizedBox(height: 12),
        const Center(child: CircularProgressIndicator()),
      ],
    ),
  );
}

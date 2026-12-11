import 'package:core_ads/core_ads.dart';
import 'package:flutter/material.dart';

import '../../ads/demo_ads_controller.dart';

/// Màn Welcome Back riêng của app, dùng khi `on_resume` có `custom_ui: true`
/// (và `ad_type` khác `aoa`). Nút Continue hiện quảng cáo resume.
/// `custom_ui: false` thì package dùng màn mặc định `AdWelcomeBackScreen`.
///
/// Màn này không đặt native chân màn; muốn có thì đặt
/// `CoreAdSlot(DemoAdKeys.nativeWelcomeBack)`.
class DemoWelcomeBackScreen extends StatelessWidget {
  const DemoWelcomeBackScreen({
    required this.ads,
    required this.request,
    super.key,
  });

  final DemoAdsController ads;
  final AdResumeRequest request;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFFDF6F6),
    appBar: AppBar(title: const Text('Welcome back')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('on_resume · ${request.plan.format?.key}'),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: request.onContinue,
          child: const Text('Continue'),
        ),
      ],
    ),
  );
}

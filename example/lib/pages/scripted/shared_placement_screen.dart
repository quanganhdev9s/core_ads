import 'package:flutter/material.dart';

import '../../ads/demo_ad_keys.dart';
import '../../ads/demo_ads_controller.dart';
import 'demo_screen_widgets.dart';

/// Kiểm tra 2 màn chồng nhau dùng chung placement: màn này push chính nó.
/// Màn trên giữ ad, màn dưới để trống đúng kích thước; pop thì ad quay về.
class SharedPlacementScreen extends StatelessWidget {
  const SharedPlacementScreen({required this.ads, this.depth = 1, super.key});

  final DemoAdsController ads;
  final int depth;

  @override
  Widget build(BuildContext context) => DemoScreenScaffold(
    ads: ads,
    title: 'Shared placement #$depth',
    body: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SharedPlacementScreen(ads: ads, depth: depth + 1),
            ),
          ),
          child: const Text('Push màn cùng placement'),
        ),
        const SizedBox(height: 12),
        DemoInlineAdCard(ads: ads, placementKey: DemoAdKeys.nativeWelcomeBack),
        DemoInlineAdCard(
          ads: ads,
          placementKey: DemoAdKeys.bannerTestNativeBanner,
        ),
      ],
    ),
  );
}

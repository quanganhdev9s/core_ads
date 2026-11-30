import 'package:core_ads/core_ads.dart';
import 'package:flutter/material.dart';

import '../../ads/demo_ads_controller.dart';

/// Màn mẫu cho tầng app: đặt slot ở đầu hay chân màn hình theo
/// `plan.collapsiblePosition`.
///
/// - `banner_collapsible` (collapsible banner của AdMob) và
///   `native_as_banner_collap`: theo `collapsible_position`. `top` → slot ở
///   đầu màn, thu gọn về mép trên của khung ban đầu; `bottom` → slot ở chân
///   màn, thu gọn về mép dưới.
/// - Ad type khác (`null`): slot ở chỗ màn này thiết kế (chân màn).
class DemoAnchoredBannerScreen extends StatelessWidget {
  const DemoAnchoredBannerScreen({
    required this.ads,
    required this.placementKey,
    super.key,
  });

  final DemoAdsController ads;
  final String placementKey;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(placementKey)),
    // Config có thể đổi giữa phiên (JSON mới, đổi FULL / BASIC): dựng lại để
    // slot chuyển đầu / chân màn theo giá trị mới.
    body: ListenableBuilder(
      listenable: ads.ads,
      builder: (context, _) {
        final plan = ads.ads.resolve(placementKey);
        final position = plan.collapsiblePosition;
        final top = position == AdCollapsiblePosition.top;
        final slot = CoreAdSlot(
          controller: ads.ads,
          placementKey: placementKey,
          safeAreaTop: top,
          safeAreaBottom: !top,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (top) slot,
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'ad_type: ${plan.format?.key ?? '-'} · '
                    'collapsiblePosition: ${position?.key ?? 'null'}',
                  ),
                  const SizedBox(height: 8),
                  Text(switch (position) {
                    AdCollapsiblePosition.top =>
                      'Slot ở đầu màn: thu gọn về mép trên của khung ban đầu.',
                    AdCollapsiblePosition.bottom =>
                      'Slot ở chân màn: thu gọn về mép dưới của khung ban đầu.',
                    null =>
                      'Không thu gọn: slot ở chỗ màn thiết kế (chân màn).',
                  }),
                  for (var i = 1; i <= 20; i++)
                    ListTile(title: Text('Nội dung $i')),
                ],
              ),
            ),
            if (!top) slot,
          ],
        );
      },
    ),
  );
}

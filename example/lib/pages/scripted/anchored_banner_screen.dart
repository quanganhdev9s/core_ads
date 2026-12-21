import 'package:core_ads/core_ads.dart';
import 'package:flutter/material.dart';

import '../../ads/demo_ad_keys.dart';
import '../../ads/demo_ads_controller.dart';

/// Màn mẫu cho tầng app: đặt slot ở đầu hay chân màn hình theo
/// `plan.collapsiblePosition`.
///
/// - `banner_collapsible` (collapsible banner của AdMob) và
///   `native_as_banner_collap`: theo `collapsible_position`. `top` → slot ở
///   đầu màn, thu gọn về mép trên của khung ban đầu; `bottom` → slot ở chân
///   màn, thu gọn về mép dưới.
/// - Ad type khác (`null`): slot ở chỗ màn này thiết kế (chân màn).
///
/// Các ô bên dưới mở dialog / bottom sheet / màn khác / ad toàn màn đè lên
/// banner collapsible AdMob đang bung: `AdsBanner` bỏ và huỷ banner, đóng lại
/// thì tải banner mới. [nested]: màn nằm trong Navigator lồng (như mỗi tab một
/// Navigator), các ô mở ở Navigator gốc, case chỉ hit test bắt được.
class DemoAnchoredBannerScreen extends StatelessWidget {
  const DemoAnchoredBannerScreen({
    required this.ads,
    required this.placementKey,
    this.nested = false,
    super.key,
  });

  final DemoAdsController ads;
  final String placementKey;
  final bool nested;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(nested ? '$placementKey (Navigator lồng)' : placementKey),
      // Route đầu của Navigator lồng không có nút back.
      leading: nested
          ? CloseButton(
              onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
            )
          : null,
    ),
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
                  // Thử màn / dialog / bottom sheet của app mở đè lên banner
                  // collapsible AdMob đang bung.
                  if (!nested)
                    ListTile(
                      leading: const Icon(Icons.account_tree_outlined),
                      title: const Text(
                        'Mở màn có banner trong Navigator lồng',
                      ),
                      subtitle: const Text(
                        'Dialog / sheet / màn mở ở Navigator gốc: hit test bắt.',
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Navigator(
                            onGenerateRoute: (_) => MaterialPageRoute<void>(
                              builder: (_) => DemoAnchoredBannerScreen(
                                ads: ads,
                                placementKey: placementKey,
                                nested: true,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ListTile(
                    leading: const Icon(Icons.chat_bubble_outline),
                    title: const Text('Mở dialog của app'),
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Dialog của app'),
                        content: const Text(
                          'Dialog app tự mở đè lên màn có banner.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Đóng'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.vertical_align_top),
                    title: const Text('Mở bottom sheet của app'),
                    onTap: () => showModalBottomSheet<void>(
                      context: context,
                      useRootNavigator: nested,
                      builder: (context) => const SizedBox(
                        height: 240,
                        child: Center(
                          child: Text('Bottom sheet đè lên màn có banner.'),
                        ),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.layers_outlined),
                    title: const Text('Mở màn khác có banner collapsible'),
                    subtitle: const Text('Hai banner collapsible chồng nhau.'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => DemoAnchoredBannerScreen(
                          ads: ads,
                          placementKey:
                              placementKey ==
                                  DemoAdKeys.bannerTestNativeBannerCollapsible
                              ? DemoAdKeys.bannerTestCollapsible
                              : DemoAdKeys.bannerTestNativeBannerCollapsible,
                        ),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.open_in_new),
                    title: const Text('Mở màn khác của app'),
                    onTap: () =>
                        Navigator.of(context, rootNavigator: nested).push(
                          MaterialPageRoute<void>(
                            builder: (_) => Scaffold(
                              appBar: AppBar(
                                title: const Text('Màn khác của app'),
                              ),
                              body: ListView(
                                padding: const EdgeInsets.all(16),
                                children: [
                                  const Text(
                                    'Màn app tự mở đè lên màn có banner.',
                                  ),
                                  for (var i = 1; i <= 12; i++)
                                    ListTile(
                                      title: Text('Mục $i của màn khác'),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.fullscreen),
                    title: const Text('Native toàn màn'),
                    onTap: () => ads.showFullscreenAds(
                      context,
                      DemoAdKeys.interTestNativeFull,
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.waving_hand_outlined),
                    title: const Text('Welcome Back'),
                    onTap: ads.showResumeNow,
                  ),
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

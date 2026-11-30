import 'package:flutter/material.dart';

import '../../ads/demo_ad_keys.dart';
import '../../ads/demo_ads_controller.dart';
import 'anchored_banner_screen.dart';

/// Các case `collapsible_position` với JSON mẫu. Mỗi case mở 1 màn mẫu đặt
/// slot ở đầu hay chân màn hình theo `plan.collapsiblePosition`.
class CollapsibleCasesScreen extends StatelessWidget {
  const CollapsibleCasesScreen({required this.ads, super.key});

  final DemoAdsController ads;

  static const _cases = [
    (
      DemoAdKeys.nativeTestCollap,
      'Native thu gọn · top',
      'Slot ở đầu màn. Bấm thu gọn: native nhỏ nằm ở mép trên, nội dung dồn '
          'lên.',
    ),
    (
      DemoAdKeys.nativeTestCollapBottom,
      'Native thu gọn · bottom · refresh 30s',
      'Slot ở chân màn, thu gọn về mép dưới. 30 giây sau khi native hiện: tải '
          'native mới và mở rộng lại, kể cả khi đang thu gọn.',
    ),
    (
      DemoAdKeys.bannerHome,
      'Native thu gọn · không có key',
      'Thiếu collapsible_position: như bottom.',
    ),
    (
      DemoAdKeys.bannerTestCollapsible,
      'AdMob collapsible · bottom · refresh 30s',
      'Banner AdMob bung từ chân màn, bấm ⌄ thu về banner. Tới refresh: tải '
          'banner mới và bung lại.',
    ),
    (
      DemoAdKeys.bannerTestNativeBannerCollapsible,
      'AdMob collapsible · top',
      'Slot ở đầu màn; banner AdMob neo đầu màn, bung xuống dưới.',
    ),
    (
      DemoAdKeys.bannerTestNative,
      'Native as banner (không thu gọn)',
      'collapsiblePosition = null: slot theo thiết kế màn (chân màn).',
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Collapsible cases')),
    body: ListenableBuilder(
      listenable: ads.ads,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'JSON mẫu: lib/ads/demo_ad_config.dart. Các placement test chỉ bật '
            'ở bộ FULL: bật Marketing user ở Overview trước.',
          ),
          const SizedBox(height: 12),
          for (final (key, title, expected) in _cases)
            Card(
              child: ListTile(
                title: Text(title),
                subtitle: Text('$key · ${_planText(key)}\n$expected'),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        DemoAnchoredBannerScreen(ads: ads, placementKey: key),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  String _planText(String key) {
    final plan = ads.ads.resolve(key);
    if (!plan.isEnabled) return 'đang tắt';
    return '${plan.format?.key} · ${plan.collapsiblePosition?.key ?? 'null'}';
  }
}

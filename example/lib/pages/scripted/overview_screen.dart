import 'package:core_ads/core_ads.dart';
import 'package:flutter/material.dart';

import '../../ads/demo_ad_keys.dart';
import '../../ads/demo_ads_controller.dart';
import '../../ads/demo_audience_timeline.dart';
import 'back_screen.dart';
import 'collapsible_cases_screen.dart';
import 'collection_screen.dart';
import 'config_cases_screen.dart';
import 'demo_screen_widgets.dart';
import 'device_preview_chips.dart';
import 'get_start_screen.dart';
import 'home_screen.dart';
import 'icon_screen.dart';
import 'intro_screen.dart';
import 'language_screen.dart';
import 'native_catalog_screen.dart';
import 'native_fit_screen.dart';
import 'native_ui_gallery_screen.dart';
import 'network_simulation_chips.dart';
import 'result_screen.dart';
import 'settings_screen.dart';
import 'shared_placement_screen.dart';
import 'splash_screen.dart';
import 'theme_screen.dart';
import 'wallpaper_screen.dart';

/// Entry point for inspecting config v2 and opening independent test routes.
class OverviewScreen extends StatelessWidget {
  const OverviewScreen({required this.ads, super.key});

  final DemoAdsController ads;

  @override
  Widget build(BuildContext context) => DemoScreenScaffold(
    ads: ads,
    title: 'core_ads · overview',
    actions: [
      IconButton(
        tooltip: 'Reload JSON and reset counters',
        onPressed: ads.isBusy ? null : () => ads.initialize(),
        icon: const Icon(Icons.refresh),
      ),
    ],
    body: (context) {
      final scenarios = ads.scenarios;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Config ${scenarios.script.configVersion} · lib/ads/demo_ad_config.dart',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            '${scenarios.script.placements.length} placements · '
            'ads_profile=${scenarios.script.profile.value} · '
            'scenario=${scenarios.script.scenario.name} · '
            'on_resume=${scenarios.resolve(DemoAdKeys.onResume).format?.key ?? 'off'} · '
            'rewards earned=${ads.rewardCount}',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              // Package tự nhận diện; chip giả lập kết quả để thử đổi bộ.
              FilterChip(
                label: Text(
                  'Marketing user (${ads.isMarketingUser ?? 'unknown'})',
                ),
                selected: ads.isMarketingUser == true,
                onSelected: (value) =>
                    ads.simulateAttribution(marketing: value),
              ),
              FilterChip(
                label: Text(
                  'Test ad device (${ads.isTestAdDevice ?? 'unknown'})',
                ),
                selected: ads.isTestAdDevice == true,
                onSelected: ads.simulateTestAdDevice,
              ),
              FilterChip(
                label: const Text('Premium'),
                selected: ads.isPremium,
                onSelected: ads.setPremium,
              ),
            ],
          ),
          const SizedBox(height: 8),
          _AudienceTimelineCard(timeline: ads.timeline),
          const SizedBox(height: 8),
          const Text('Open a route below to test its placements.'),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => _open(context, SplashScreen(ads: ads)),
            child: const Text('Start screen flow'),
          ),
          OutlinedButton(
            onPressed: ads.isBusy ? null : ads.applyConfigLive,
            child: const Text('Apply config live (keep inter counts)'),
          ),
          const SizedBox(height: 12),
          // Bộ FULL (bật Marketing user): on_resume inter_then_native,
          // custom_ui: false → màn Welcome Back mặc định của package.
          Text('Device tests', style: Theme.of(context).textTheme.titleLarge),
          Wrap(
            spacing: 8,
            children: [
              ActionChip(
                label: const Text('Welcome Back now'),
                onPressed: ads.showResumeNow,
              ),
              ActionChip(
                label: const Text('Inter → native (orientation)'),
                onPressed: ads.isBusy
                    ? null
                    : () => ads.showFullscreenAds(
                        context,
                        DemoAdKeys.interTestOrientation,
                      ),
              ),
              ActionChip(
                label: const Text('Native full only'),
                onPressed: ads.isBusy
                    ? null
                    : () => ads.showFullscreenAds(
                        context,
                        DemoAdKeys.interTestNativeFull,
                      ),
              ),
              // UMP: chỉ có form khi chạy với `--dart-define=DEMO_CONSENT=true`.
              ActionChip(
                label: const Text('Privacy options'),
                onPressed: ads.showPrivacyOptions,
              ),
            ],
          ),
          // Máy giả lập (chỉ bản debug): Welcome Back sáng / tối, màn ngắn.
          DevicePreviewChips(onWelcomeBack: ads.showWelcomeBackNow),
          // Giả lập mạng (chỉ bản debug): mất mạng / Wi-Fi không ra internet.
          const NetworkSimulationChips(),
          const SizedBox(height: 12),
          Text('Screens', style: Theme.of(context).textTheme.titleLarge),
          Wrap(
            spacing: 8,
            children: [
              for (final screen in _allScreens())
                ActionChip(
                  label: Text(screen.$1),
                  onPressed: () => _open(context, screen.$2),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Placement plans',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          for (final key in scenarios.script.placements.keys)
            _placementTile(context, scenarios, key),
        ],
      );
    },
  );

  Widget _placementTile(
    BuildContext context,
    AdScenarioCoordinator scenarios,
    String key,
  ) {
    final plan = scenarios.resolve(key);
    return Card(
      child: ListTile(
        dense: true,
        title: Text(key),
        subtitle: Text(
          plan.steps.isEmpty
              ? 'disabled / no ad step'
              : plan.steps
                    .map((step) {
                      final factory = step.placement.nativeFactoryId;
                      return factory == null
                          ? step.branch
                          : '${step.branch} ($factory)';
                    })
                    .join(', '),
        ),
        trailing: Text('${plan.enable}'),
        onTap: () => _open(context, _screenForKey(key)),
      ),
    );
  }

  List<(String, Widget)> _allScreens() => [
    ('Splash', SplashScreen(ads: ads)),
    ('Language', LanguageScreen(ads: ads)),
    ('Intro', IntroScreen(ads: ads)),
    ('Home', HomeScreen(ads: ads)),
    ('Get Start', GetStartScreen(ads: ads)),
    ('Theme', ThemeScreen(ads: ads)),
    ('Icon', IconScreen(ads: ads)),
    ('Collection', CollectionScreen(ads: ads)),
    ('Result', ResultScreen(ads: ads)),
    ('Wallpaper', WallpaperScreen(ads: ads)),
    ('Settings', SettingsScreen(ads: ads)),
    ('Config v2 cases', ConfigCasesScreen(ads: ads)),
    ('Collapsible cases', CollapsibleCasesScreen(ads: ads)),
    ('Back', BackScreen(ads: ads)),
    ('Shared placement', SharedPlacementScreen(ads: ads)),
    ('Native Catalog', NativeCatalogScreen(ads: ads)),
    ('Native UI gallery', NativeUiGalleryScreen(ads: ads)),
    ('Native fit', NativeFitScreen(ads: ads)),
  ];

  Widget _screenForKey(String key) => switch (key) {
    DemoAdKeys.nativeSplash || DemoAdKeys.adsSplash => SplashScreen(ads: ads),
    DemoAdKeys.nativeLanguage ||
    DemoAdKeys.nativeLanguage2 ||
    DemoAdKeys.nativeLanguageSmall ||
    DemoAdKeys.interLanguage => LanguageScreen(ads: ads),
    DemoAdKeys.nativeFullOnboarding ||
    DemoAdKeys.interOnboarding => IntroScreen(ads: ads),
    _ when DemoAdKeys.isNativeOnboarding(key) => IntroScreen(ads: ads),
    DemoAdKeys.nativeGetStart ||
    DemoAdKeys.nativeGetStart2 ||
    DemoAdKeys.interStart => GetStartScreen(ads: ads),
    DemoAdKeys.bannerHome ||
    DemoAdKeys.nativeHomeFeed ||
    DemoAdKeys.interHome ||
    DemoAdKeys.onResume ||
    DemoAdKeys.nativeWelcomeBack => HomeScreen(ads: ads),
    DemoAdKeys.nativeThemeSetup ||
    DemoAdKeys.rewardThemeSetup => ThemeScreen(ads: ads),
    DemoAdKeys.interIcon ||
    DemoAdKeys.rewardIconSetup ||
    DemoAdKeys.nativeDialogIcon ||
    DemoAdKeys.nativeIconSetup ||
    DemoAdKeys.rewardWidget => IconScreen(ads: ads),
    DemoAdKeys.interCollection => CollectionScreen(ads: ads),
    DemoAdKeys.bannerResult ||
    DemoAdKeys.nativeResult => ResultScreen(ads: ads),
    DemoAdKeys.bannerWallpaper => WallpaperScreen(ads: ads),
    DemoAdKeys.bannerSetting ||
    DemoAdKeys.nativeSetting => SettingsScreen(ads: ads),
    DemoAdKeys.adsTestAoa ||
    DemoAdKeys.adsTestInter ||
    DemoAdKeys.interTestNativeFull ||
    DemoAdKeys.bannerTestCollapsible ||
    DemoAdKeys.bannerTestNativeBanner ||
    DemoAdKeys.bannerTestNativeBannerCollapsible ||
    DemoAdKeys.bannerTestNative ||
    DemoAdKeys.nativeTestCollap ||
    DemoAdKeys.nativeTestDisabled ||
    DemoAdKeys.rewardTest ||
    DemoAdKeys.rewardInterTest => ConfigCasesScreen(ads: ads),
    DemoAdKeys.nativeTestCollapBottom => CollapsibleCasesScreen(ads: ads),
    DemoAdKeys.interBack => BackScreen(ads: ads),
    _ => NativeCatalogScreen(ads: ads),
  };

  void _open(BuildContext context, Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (context) => screen));
}

/// Luồng nhận diện user từ lúc mở app: bước của app (`app`) và của package
/// (`pkg`), mốc tính bằng ms.
class _AudienceTimelineCard extends StatelessWidget {
  const _AudienceTimelineCard({required this.timeline});

  final DemoAudienceTimeline timeline;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: ListenableBuilder(
        listenable: timeline,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Luồng nhận diện user',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            for (final entry in timeline.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  entry,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

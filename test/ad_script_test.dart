import 'dart:io';

import 'package:core_ads/core_ads.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_test/flutter_test.dart';

// Config demo mà example khởi động cùng.
// ignore: avoid_relative_lib_imports
import '../example/lib/ads/demo_ad_config.dart';
import 'support/ad_config_json.dart';

/// JSON thật của version 111 (mục cuối tài liệu cấu hình).
final String v111 = File(
  'test/fixtures/ad_config_v111.json',
).readAsStringSync();

AdScenarioCoordinator coordinatorFor(AdScript script) => AdScenarioCoordinator(
  script: script,
  resolveAdUnitIds: (name, type) => ['test-$name'],
);

/// Gom log lỗi cấu hình trong [body].
List<String> captureConfigErrors(void Function() body) {
  final logs = <String>[];
  final previous = debugPrint;
  debugPrint = (message, {wrapWidth}) {
    if (message != null && message.contains('REMOTE_CONFIG_ERROR')) {
      logs.add(message);
    }
  };
  try {
    body();
  } finally {
    debugPrint = previous;
  }
  return logs;
}

void main() {
  group('version 111 fixture', () {
    test('parses both profiles without any config error', () {
      for (final scenario in [AdScriptScenario.full, AdScriptScenario.basic]) {
        late AdScript script;
        final errors = captureConfigErrors(() {
          script = AdScript.parse(v111, scenario: scenario);
          final coordinator = coordinatorFor(script);
          for (final key in script.placements.keys) {
            coordinator.resolve(key);
          }
          coordinator.buildAdUnitIds();
        });
        expect(errors, isEmpty, reason: '$scenario');
        expect(script.configVersion, '111');
        expect(script.formatVersion, 1);
        expect(script.profile, AdsProfile.fullMarketing);
        expect(script.placements, hasLength(24));
      }
    });

    test('ads_profile 2 picks FULL only for marketing users', () {
      AdScriptScenario select({
        bool premium = false,
        bool? marketing,
        bool? testDevice,
      }) => AdScript.readProfile(v111).scenarioFor(
        isPremium: premium,
        isMarketingUser: marketing,
        isTestAdDevice: testDevice,
      );
      expect(select(marketing: true), AdScriptScenario.full);
      expect(select(), AdScriptScenario.basic);
      expect(select(marketing: false), AdScriptScenario.basic);
      expect(select(testDevice: true), AdScriptScenario.basic);
      expect(select(marketing: true, premium: true), AdScriptScenario.off);
    });

    test('shared settings follow the document', () {
      final settings = AdScript.parse(v111).settings;
      expect(settings.splashTimeout, const Duration(seconds: 10));
      expect(settings.splashFallback, ['inter_language']);
      expect(settings.languageNextStyle, AdNextButtonStyle.icon);
      expect(settings.languageNextDelay, const Duration(milliseconds: 800));
      expect(settings.languageShowLoading, isTrue);
      expect(settings.onboardingSwipe, isTrue);
      expect(settings.onboardingNextStyle, AdNextButtonStyle.icon);
      expect(settings.onboardingShowDots, isFalse);
      expect(settings.onboardingIndicatorPosition, AdIndicatorPosition.above);
      expect(settings.onboardingNextDelay, Duration.zero);
      expect(
        settings.onboardingFullCloseButton,
        OnboardingFullCloseButtonStyle.x,
      );

      expect(settings.onboardingPage(1), same(settings.onboardingCommon));
      final page2 = settings.onboardingPage(2);
      expect(page2.nextStyle, AdNextButtonStyle.text);
      expect(page2.indicatorPosition, AdIndicatorPosition.below);
      // Trường không ghi đè lấy theo thiết lập chung.
      expect(page2.showDots, isFalse);
      expect(page2.nextDelay, Duration.zero);
    });

    test('each profile reads its own gaps', () {
      final full = AdScript.parse(v111).profileSettings;
      expect(full.interGap, const Duration(milliseconds: 20000));
      expect(full.openInterGap, const Duration(milliseconds: 7000));
      expect(full.openGap, const Duration(milliseconds: 7000));
      expect(full.interGapIgnore, {
        'ads_splash',
        'inter_language',
        'inter_after_onboarding',
      });

      final basic = AdScript.parse(
        v111,
        scenario: AdScriptScenario.basic,
      ).profileSettings;
      expect(basic.interGap, const Duration(milliseconds: 90000));
      expect(basic.openInterGap, Duration.zero);
      expect(basic.openGap, const Duration(milliseconds: 10000));
      expect(basic.interGapIgnore, isEmpty);
    });

    test('FULL placements resolve to the configured flows', () {
      final script = AdScript.parse(v111);
      final ads = coordinatorFor(script);

      final splash = ads.resolve('ads_splash');
      expect(splash.configType, AdConfigType.splash);
      expect(splash.format, AdConfigFormat.inter);
      expect(splash.steps.single.placement.key, 'ads_splash.inter');
      expect(splash.steps.single.ids, [
        'ca-app-pub-5390451356176712/2479468455',
        'ca-app-pub-5390451356176712/1984644436',
      ]);

      final language = ads.resolve('native_language').native!;
      expect(language.placement.nativeFactoryId, 'Big1');
      expect(language.placement.nativeStyle!.values, {
        NativeAdStyleKeys.ctaBackground: '#F393D7',
        NativeAdStyleKeys.ctaText: '#FFFFFF',
        NativeAdStyleKeys.ctaHeightDp: 48,
        NativeAdStyleKeys.ctaTextSp: 16,
      });
      expect(
        ads.resolve('native_custom_inapp').native!.placement.nativeFactoryId,
        'Small1',
      );
      expect(
        ads.resolve('native_check').native!.placement.nativeFactoryId,
        'Tiny1',
      );

      expect(ads.resolve('native_onboarding_1').isEnabled, isFalse);
      expect(ads.resolve('native_onboarding_2').isEnabled, isTrue);

      final fullOnboarding = ads.resolve('native_full_onboarding');
      expect(fullOnboarding.configType, AdConfigType.onboarding);
      expect(fullOnboarding.native!.placement.nativeFactoryId, 'Full1');
      expect(fullOnboarding.native!.waitTime, const Duration(seconds: 3));
      expect(script['native_full_onboarding']!.pages, {2});

      final afterOnboarding = ads.resolve('inter_after_onboarding');
      expect(afterOnboarding.steps.map((step) => step.placement.key), [
        'inter_after_onboarding.inter',
        'inter_after_onboarding.native_inter',
      ]);
      expect(afterOnboarding.native!.placement.nativeFactoryId, 'Full1');
      expect(afterOnboarding.fallback, AdFallbackMode.showAvailable);

      expect(script.resumeKey, 'on_resume');
      final resume = ads.resolve('on_resume');
      expect(resume.configType, AdConfigType.resume);
      expect(resume.format, AdConfigFormat.interThenNative);
      expect(resume.customUi, isFalse);
      expect(resume.interstitial!.ids, [
        'ca-app-pub-5390451356176712/2491482606',
      ]);
      expect(resume.native!.ids, ['ca-app-pub-5390451356176712/5058982371']);

      final bannerHome = ads.resolve('banner_home');
      expect(bannerHome.inlineMode, AdInlineMode.collapsibleNative);
      expect(bannerHome.native!.placement.nativeFactoryId, 'Collap1Expanded');
      expect(bannerHome.native!.refreshRate, isNull);
      final bannerInApp = ads.resolve('banner_inapp').native!;
      expect(bannerInApp.refreshRate, const Duration(seconds: 30));
      // File version 1: nút thu gọn mở quảng cáo theo open_ad_on_clicks.
      expect(
        bannerInApp.collapseOpenAd,
        const CollapseOpenAdPolicy(openOnClicks: {2}),
      );
      expect(ads.resolve('banner_all').inlineMode, AdInlineMode.banner);

      expect(ads.resolve('inter_main').interstitial!.stepCount, 2);
      expect(
        ads.resolve('reward_unlock').steps.single.placement.type,
        AdType.rewarded,
      );
      // 24 placement, 2 placement tắt, 2 placement có 2 bước.
      expect(ads.buildAdUnitIds().typedValues, hasLength(24));
    });

    test('BASIC placements use their own ad type and enable', () {
      final script = AdScript.parse(v111, scenario: AdScriptScenario.basic);
      final ads = coordinatorFor(script);
      final splash = ads.resolve('ads_splash');
      expect(splash.format, AdConfigFormat.aoa);
      expect(splash.appOpen!.ids, ['ca-app-pub-5390451356176712/2782117483']);
      expect(ads.resolve('inter_main').interstitial!.stepCount, 1);
      expect(ads.resolve('native_language').isEnabled, isFalse);
      expect(ads.resolve('on_resume').isEnabled, isFalse);
      expect(ads.resolve('banner_all').isEnabled, isTrue);
      expect(ads.resolve('reward_unlock').isEnabled, isTrue);
    });

    test('splash fallback uses inter IDs of a placement even when off', () {
      final basic = coordinatorFor(
        AdScript.parse(v111, scenario: AdScriptScenario.basic),
      );
      expect(basic.resolve('inter_language').isEnabled, isFalse);
      final fallback = basic.resolveSplashFallback('inter_language');
      expect(fallback.steps.single.placement.key, 'inter_language.inter');
      expect(fallback.steps.single.ids, [
        'ca-app-pub-5390451356176712/9518352545',
      ]);
      expect(
        basic.buildAdUnitIds().typedValues.keys.map((p) => p.key),
        contains('inter_language.inter'),
      );
      expect(basic.resolveSplashFallback('inter_main').isEnabled, isFalse);
    });
  });

  test('example demo config parses without any config error', () {
    for (final scenario in [AdScriptScenario.full, AdScriptScenario.basic]) {
      final errors = captureConfigErrors(() {
        final ads = coordinatorFor(
          AdScript.parse(
            demoAdConfigJson,
            scenario: scenario,
            useTestIds: true,
          ),
        );
        for (final key in ads.script.placements.keys) {
          ads.resolve(key);
        }
        expect(ads.resolve('ads_splash').isEnabled, isTrue);
        expect(ads.resolve('banner_home').isEnabled, isTrue);
        expect(ads.buildAdUnitIds().typedValues, isNotEmpty);
      });
      expect(errors, isEmpty, reason: '$scenario');
    }
  });

  group('file structure', () {
    test('rejects the old ad_settings layout and broken JSON', () {
      expect(
        () => AdScript.parse(
          '{"ad_settings":{},"ad_placements":{"full":{}},"ad_ids":{}}',
        ),
        throwsFormatException,
      );
      expect(() => AdScript.parse('{invalid'), throwsFormatException);
    });

    test('version does not block reading the file', () {
      for (final version in ['1', '2', '3']) {
        final errors = captureConfigErrors(() {
          final script = AdScript.parse(
            '{"version":$version,"profiles":{"full":{}}}',
          );
          expect(script.formatVersion, int.parse(version));
        });
        expect(errors, isEmpty, reason: 'version $version');
      }
      // File không ghi version có trước định dạng 2.
      expect(AdScript.parse('{"profiles":{"full":{}}}').formatVersion, 1);
      final errors = captureConfigErrors(() {
        expect(
          AdScript.parse(
            '{"version":"x","profiles":{"full":{}}}',
          ).formatVersion,
          1,
        );
      });
      expect(errors.single, contains('version: must be an integer'));
    });

    test('rejects a missing selected profile', () {
      expect(
        () => AdScript.parse(
          '{"version":1,"profiles":{"full":{}}}',
          scenario: AdScriptScenario.basic,
        ),
        throwsFormatException,
      );
      expect(
        AdScript.parse('{"profiles":{"full":{}}}').profile,
        AdsProfile.fullAll,
      );
    });

    test('a wrong ads_profile is logged and read as 1, like base Android', () {
      for (final value in <Object>[5, -1, 2.5, '"abc"', 'true']) {
        late AdScript script;
        final errors = captureConfigErrors(() {
          script = AdScript.parse(
            '{"version":1,"ads_profile":$value,"profiles":{"full":{}}}',
          );
        });
        expect(script.profile, AdsProfile.fullAll, reason: '$value');
        expect(errors.single, contains('ads_profile'), reason: '$value');
      }
      expect(
        AdScript.parse(
          '{"version":1,"ads_profile":"3","profiles":{"full":{}}}',
        ).profile,
        AdsProfile.fullExceptTest,
      );
    });

    test('accepts JSON wrapped in response', () {
      final script = AdScript.parse('{"response":${adConfigJson()}}');
      expect(script.configVersion, 'test');
    });

    test('a failed update keeps the last valid script', () {
      final current = AdScript.parse(adConfigJson());
      final store = AdScriptStore(current);
      expect(store.tryUpdate('{"ad_placements":{}}'), isFalse);
      expect(store.current, same(current));
      expect(store.lastError, isA<FormatException>());
      expect(store.tryUpdate(v111), isTrue);
      expect(store.current.configVersion, '111');
    });

    test('a store without config has no ads until a JSON with a scenario', () {
      final store = AdScriptStore(null);
      expect(store.current.isEmpty, isTrue);
      expect(store.current.placements, isEmpty);
      expect(store.current.scenario, AdScriptScenario.off);
      expect(store.tryUpdate(v111), isFalse);
      expect(store.current.isEmpty, isTrue);
      expect(store.tryUpdate(v111, scenario: AdScriptScenario.basic), isTrue);
      expect(store.current.scenario, AdScriptScenario.basic);
      expect(store.tryUpdate(v111), isTrue);
      expect(store.current.scenario, AdScriptScenario.basic);
    });

    test('scenario off resolves every placement as disabled quietly', () {
      late AdScenarioPlan plan;
      final errors = captureConfigErrors(() {
        final script = AdScript.parse(v111, scenario: AdScriptScenario.off);
        expect(script.placements, isEmpty);
        plan = coordinatorFor(script).resolve('ads_splash');
      });
      expect(plan.isEnabled, isFalse);
      expect(errors, isEmpty);
    });

    test('ads_profile maps to a scenario for each user group', () {
      AdScriptScenario pick(
        AdsProfile profile, {
        bool premium = false,
        bool? marketing,
        bool? testDevice,
      }) => profile.scenarioFor(
        isPremium: premium,
        isMarketingUser: marketing,
        isTestAdDevice: testDevice,
      );
      expect(pick(AdsProfile.off, marketing: true), AdScriptScenario.off);
      expect(pick(AdsProfile.fullAll), AdScriptScenario.full);
      expect(pick(AdsProfile.fullAll, premium: true), AdScriptScenario.off);
      expect(pick(AdsProfile.fullMarketing), AdScriptScenario.basic);
      expect(
        pick(AdsProfile.fullMarketing, marketing: true),
        AdScriptScenario.full,
      );
      expect(pick(AdsProfile.fullExceptTest), AdScriptScenario.full);
      expect(
        pick(AdsProfile.fullExceptTest, testDevice: false),
        AdScriptScenario.full,
      );
      expect(
        pick(AdsProfile.fullExceptTest, testDevice: true),
        AdScriptScenario.basic,
      );
      expect(
        pick(AdsProfile.fullMarketing, marketing: false),
        AdScriptScenario.basic,
      );
    });
  });

  group('placements', () {
    test('each type allows only the documented ad types', () {
      const allowed = <AdConfigType, Set<AdConfigFormat>>{
        AdConfigType.splash: {
          AdConfigFormat.aoa,
          AdConfigFormat.inter,
          AdConfigFormat.nativeAsInter,
          AdConfigFormat.interThenNative,
        },
        AdConfigType.onboarding: {AdConfigFormat.native},
        AdConfigType.inter: {
          AdConfigFormat.inter,
          AdConfigFormat.nativeAsInter,
          AdConfigFormat.interThenNative,
        },
        AdConfigType.banner: {
          AdConfigFormat.banner,
          AdConfigFormat.bannerCollapsible,
          AdConfigFormat.nativeAsBanner,
          AdConfigFormat.nativeAsBannerCollap,
        },
        AdConfigType.resume: {
          AdConfigFormat.aoa,
          AdConfigFormat.inter,
          AdConfigFormat.nativeAsInter,
          AdConfigFormat.interThenNative,
        },
        AdConfigType.native: {AdConfigFormat.native},
        AdConfigType.reward: {AdConfigFormat.reward},
        AdConfigType.rewardInter: {AdConfigFormat.rewardInter},
      };
      for (final type in AdConfigType.values) {
        for (final format in AdConfigFormat.values) {
          expect(
            type.allows(format),
            allowed[type]!.contains(format),
            reason: '${type.key} + ${format.key}',
          );
        }
      }
    });

    test('version 2: open_ad_click_from / percent / percent_step', () {
      final source = adConfigJson(
        full: {
          'banner_home': {
            'type': 'banner',
            'ad_type': 'native_as_banner_collap',
            'open_ad_click_from': 2,
            'open_ad_percent': 50,
            'open_ad_percent_step': 5,
          },
          'banner_clamped': {
            'type': 'banner',
            'ad_type': 'native_as_banner_collap',
            'open_ad_click_from': -1,
            'open_ad_percent': 150,
            'open_ad_percent_step': -5,
          },
          'banner_old': {
            'type': 'banner',
            'ad_type': 'native_as_banner_collap',
            'open_ad_on_clicks': [2],
          },
          'banner_plain': {
            'type': 'banner',
            'ad_type': 'native_as_banner',
            'open_ad_click_from': 2,
            'open_ad_percent': 50,
          },
        },
      );
      late AdScenarioCoordinator ads;
      final errors = captureConfigErrors(() {
        ads = coordinatorFor(AdScript.parse(source));
      });

      final home = ads.resolve('banner_home').native!.collapseOpenAd;
      expect(
        home,
        const CollapseOpenAdPolicy(
          clickFrom: 2,
          percent: 50,
          percentStep: 5,
          counterKey: 'banner_home',
        ),
      );
      expect(home.isEnabled, isTrue);

      final clamped = ads.resolve('banner_clamped').native!.collapseOpenAd;
      expect(
        [clamped.clickFrom, clamped.percent, clamped.percentStep],
        [0, 100, 0],
      );
      expect(clamped.isEnabled, isFalse);

      expect(
        ads.resolve('banner_old').native!.collapseOpenAd.isEnabled,
        isFalse,
      );
      expect(
        ads.resolve('banner_plain').native!.collapseOpenAd,
        CollapseOpenAdPolicy.off,
      );
      expect(
        errors.where((error) => error.contains('open_ad_on_clicks')),
        hasLength(1),
      );
    });

    test('version 1: open_ad_on_clicks, version 2 keys ignored', () {
      final source = adConfigJson(
        version: 1,
        full: {
          'banner_home': {
            'type': 'banner',
            'ad_type': 'native_as_banner_collap',
            'open_ad_on_clicks': [2, 4],
          },
          'banner_new_keys': {
            'type': 'banner',
            'ad_type': 'native_as_banner_collap',
            'open_ad_click_from': 2,
            'open_ad_percent': 50,
          },
        },
      );
      late AdScenarioCoordinator ads;
      final errors = captureConfigErrors(() {
        ads = coordinatorFor(AdScript.parse(source));
      });

      final home = ads.resolve('banner_home').native!.collapseOpenAd;
      expect(home, const CollapseOpenAdPolicy(openOnClicks: {2, 4}));
      expect(home.usesClickList, isTrue);
      expect(
        ads.resolve('banner_new_keys').native!.collapseOpenAd,
        CollapseOpenAdPolicy.off,
      );
      expect(errors, hasLength(2));
      expect(errors, everyElement(contains('needs version 2')));
    });

    test('a broken placement is disabled without affecting the others', () {
      final source = adConfigJson(
        full: {
          'bad_type': {'type': 'popup', 'ad_type': 'inter'},
          'bad_combo': {'type': 'native', 'ad_type': 'inter'},
          'no_enable': {'type': 'inter', 'ad_type': 'inter', 'enable': 'yes'},
          'no_ids': {
            'type': 'inter',
            'ad_type': 'inter',
            'ad_ids': {'inter': <String>[]},
          },
          'not_object': {},
          'good': {'type': 'reward_inter', 'ad_type': 'reward_inter'},
        },
      );
      late AdScenarioCoordinator ads;
      final errors = captureConfigErrors(() {
        ads = coordinatorFor(AdScript.parse(source));
      });
      expect(errors, hasLength(5));
      for (final key in [
        'bad_type',
        'bad_combo',
        'no_enable',
        'no_ids',
        'not_object',
      ]) {
        expect(ads.resolve(key).isEnabled, isFalse, reason: key);
      }
      expect(
        ads.resolve('good').steps.single.placement.type,
        AdType.rewardedInterstitial,
      );
    });

    test('test-ID mode resolves units by placement name', () {
      final source = adConfigJson(
        full: {
          'inter_home': {
            'type': 'inter',
            'ad_type': 'inter_then_native',
            'ad_ids': <String, Object?>{},
          },
        },
      );
      final plan = coordinatorFor(
        AdScript.parse(source, useTestIds: true),
      ).resolve('inter_home');
      expect(plan.interstitial!.ids, ['test-inter_home']);
      expect(plan.native!.ids, ['test-inter_home']);
    });

    test('ad_ids keeps at most 3 IDs in priority order', () {
      final source = adConfigJson(
        full: {
          'inter_home': {
            'type': 'inter',
            'ad_type': 'inter',
            'ad_ids': {
              'inter': ['a', ' b ', '', 'c', 'd'],
            },
          },
        },
      );
      expect(
        coordinatorFor(
          AdScript.parse(source),
        ).resolve('inter_home').interstitial!.ids,
        ['a', 'b', 'c'],
      );
    });

    test('a template outside the ad type group falls back to its default', () {
      Map<String, Object?> native(String type, String adType, String t) => {
        'type': type,
        'ad_type': adType,
        'template': t,
      };
      final source = adConfigJson(
        full: {
          'inter_big': native('inter', 'native_as_inter', 'Big1'),
          'ob_big': native('onboarding', 'native', 'Big1'),
          'native_collap': native('native', 'native', 'Collap1'),
          'banner_big': native('banner', 'native_as_banner', 'Big1'),
          'banner_full': native('banner', 'native_as_banner_collap', 'Full1'),
          'native_full': native('native', 'native', 'Full2'),
          'banner_tiny': native('banner', 'native_as_banner', 'Tiny2'),
          // v111: web đổi banner_home sang native_as_banner, còn giữ template
          // Collap của ad type cũ.
          'banner_home': native('banner', 'native_as_banner', 'collap1_custom'),
          // Tên lạ (gõ sai, hoặc template web mới mà bản app này chưa có)
          // cũng về mặc định như base Android, không tắt placement.
          'banner_typo': native('banner', 'native_as_banner', 'Smal1'),
        },
        templates: {
          'collap1_custom': {'base': 'Collap1', 'cta_bg': '#F393D7'},
        },
      );
      late AdScenarioCoordinator ads;
      final errors = captureConfigErrors(() {
        ads = coordinatorFor(AdScript.parse(source));
      });
      expect(errors, hasLength(7));
      String factory(String key) =>
          ads.resolve(key).native!.placement.nativeFactoryId!;
      expect(factory('inter_big'), 'Full1');
      expect(factory('ob_big'), 'Full1');
      expect(factory('native_collap'), 'Big1');
      expect(factory('banner_big'), 'Small1');
      expect(factory('banner_full'), 'Collap1Expanded');
      expect(factory('banner_home'), 'Small1');
      expect(ads.resolve('banner_home').isEnabled, isTrue);
      expect(ads.resolve('banner_typo').isEnabled, isTrue);
      expect(factory('banner_typo'), 'Small1');
      expect(
        ads.resolve('native_full').native!.placement.nativeFactoryId,
        'Full2',
      );
      expect(
        ads.resolve('banner_tiny').native!.placement.nativeFactoryId,
        'Tiny2',
      );
    });

    test('missing template uses the default of the ad type', () {
      final source = adConfigJson(
        full: {
          'native_home': {'type': 'native', 'ad_type': 'native'},
          'inter_home': {'type': 'inter', 'ad_type': 'native_as_inter'},
          'banner_a': {'type': 'banner', 'ad_type': 'native_as_banner'},
          'banner_b': {'type': 'banner', 'ad_type': 'native_as_banner_collap'},
          'ob_full': {
            'type': 'onboarding',
            'ad_type': 'native',
            'pages': [1],
          },
        },
      );
      final ads = coordinatorFor(AdScript.parse(source));
      String factory(String key) =>
          ads.resolve(key).native!.placement.nativeFactoryId!;
      expect(factory('native_home'), 'Big1');
      expect(factory('inter_home'), 'Full1');
      expect(factory('banner_a'), 'Small1');
      expect(factory('banner_b'), 'Collap1Expanded');
      expect(factory('ob_full'), 'Full1');
    });

    test('custom templates use a built-in base with valid styles', () {
      final source = adConfigJson(
        full: {
          'native_a': {
            'type': 'native',
            'ad_type': 'native',
            'template': 'brand',
          },
          'native_b': {
            'type': 'native',
            'ad_type': 'native',
            'template': 'broken',
          },
          'native_c': {
            'type': 'native',
            'ad_type': 'native',
            'template': 'missing',
          },
        },
        templates: {
          'brand': {
            'base': 'Big5',
            'cta_bg': '#80112233',
            'cta_text': 'red',
            'cta_corner_dp': 500,
            'card_stroke_dp': 20,
            'unknown_key': 1,
          },
          'broken': {'base': 'brand'},
        },
      );
      final ads = coordinatorFor(AdScript.parse(source));
      final brand = ads.resolve('native_a').native!.placement;
      expect(brand.nativeFactoryId, 'Big5');
      expect(brand.nativeStyle!.values, {
        NativeAdStyleKeys.ctaBackground: '#80112233',
        NativeAdStyleKeys.ctaCornerDp: 100,
        NativeAdStyleKeys.cardStrokeDp: 10,
      });
      // base phải là template gốc; base lạ hay tên lạ đều về mặc định.
      for (final key in ['native_b', 'native_c']) {
        final placement = ads.resolve(key).native!.placement;
        expect(placement.nativeFactoryId, 'Big1', reason: key);
        expect(placement.nativeStyle, isNull, reason: key);
      }
    });

    test('built-in rows in templates only override the style, also as '
        'the default, and names ignore case', () {
      final source = adConfigJson(
        full: {
          'native_default': {'type': 'native', 'ad_type': 'native'},
          'native_big2': {
            'type': 'native',
            'ad_type': 'native',
            'template': ' big2 ',
          },
          'native_brand': {
            'type': 'native',
            'ad_type': 'native',
            'template': 'Brand',
          },
          'native_unknown': {
            'type': 'native',
            'ad_type': 'native',
            'template': 'Big99',
          },
          'banner_small5': {
            'type': 'banner',
            'ad_type': 'native_as_banner',
            'template': 'SMALL5',
          },
        },
        templates: {
          'Big1': {'cta_bg': '#FF0000'},
          // Dòng trùng template gốc: base bị bỏ qua.
          'BIG2': {'base': 'Small1', 'cta_bg': '#00FF00'},
          // Template riêng không thừa hưởng style đè của base.
          'brand': {'base': 'big2', 'cta_text': '#FFFFFF'},
        },
      );
      late AdScenarioCoordinator ads;
      final errors = captureConfigErrors(() {
        ads = coordinatorFor(AdScript.parse(source));
      });
      expect(errors, hasLength(1));
      expect(errors.single, contains('Big99'));
      AdPlacement native(String key) => ads.resolve(key).native!.placement;
      expect(native('native_default').nativeFactoryId, 'Big1');
      expect(native('native_default').nativeStyle!.values, {
        NativeAdStyleKeys.ctaBackground: '#FF0000',
      });
      expect(native('native_big2').nativeFactoryId, 'Big2');
      expect(native('native_big2').nativeStyle!.values, {
        NativeAdStyleKeys.ctaBackground: '#00FF00',
      });
      expect(native('native_brand').nativeFactoryId, 'Big2');
      expect(native('native_brand').nativeStyle!.values, {
        NativeAdStyleKeys.ctaText: '#FFFFFF',
      });
      expect(native('native_unknown').nativeFactoryId, 'Big1');
      expect(
        native(
          'native_unknown',
        ).nativeStyle!.color(NativeAdStyleKeys.ctaBackground),
        const Color(0xFFFF0000),
      );
      expect(native('banner_small5').nativeFactoryId, 'Small5');
      expect(native('banner_small5').nativeStyle, isNull);
    });

    test('cta_bg accepts a gradient like the Android base', () {
      final style = NativeAdStyle.fromJson({
        NativeAdStyleKeys.ctaBackground: {
          'angle': -90,
          'stops': [
            {'color': '#FF0000', 'pos': 100},
            {'color': 'red', 'pos': 0},
            {'color': '#800000FF', 'pos': -20},
            {'color': '#00FF00'},
            'bad',
          ],
        },
      })!;
      expect(style.color(NativeAdStyleKeys.ctaBackground), isNull);
      final gradient = style.ctaGradient!;
      expect(gradient.angle, 270);
      expect(gradient.colors, const [Color(0x800000FF), Color(0xFFFF0000)]);
      expect(gradient.positions, [0.0, 1.0]);
      expect(style.values[NativeAdStyleKeys.ctaBackground], {
        'angle': 270,
        'stops': [
          {'color': '#800000FF', 'pos': 0.0},
          {'color': '#FF0000', 'pos': 1.0},
        ],
      });

      final many = NativeAdStyle.fromJson({
        NativeAdStyleKeys.ctaBackground: {
          'stops': [
            for (var i = 9; i >= 0; i--) {'color': '#000000', 'pos': i * 10},
          ],
        },
      })!;
      expect(many.ctaGradient!.angle, 0);
      expect(many.ctaGradient!.positions, [0, .1, .2, .3, .4, .5, .6, .7]);

      // Ít hơn 2 điểm hợp lệ: bỏ cta_bg, CTA giữ nền của template.
      expect(
        NativeAdStyle.fromJson({
          NativeAdStyleKeys.ctaBackground: {
            'stops': [
              {'color': '#000000', 'pos': 0},
            ],
          },
        }),
        isNull,
      );
    });

    test('templates list keeps each screen option in order', () {
      final source = adConfigJson(
        full: {
          'native_inapp': {
            'type': 'native',
            'ad_type': 'native',
            'template': 'Big1',
            'templates': [
              {'template': 'Big1', 'desc': 'Màn Preview'},
              {'template': 'brand_small', 'desc': 'Màn Setting'},
              {'template': 'Full1'},
              {'template': 'Collap1'},
            ],
          },
        },
        templates: {
          'brand_small': {'base': 'Small2', 'cta_bg': '#000000'},
        },
      );
      final options = AdScript.parse(source)['native_inapp']!.templates;
      expect(options.map((option) => option.name), [
        'Big1',
        'brand_small',
        'Full1',
        'Collap1',
      ]);
      // Collap1 sai nhóm với ad_type native: về template mặc định (null).
      expect(options.map((option) => option.factoryId), [
        'Big1',
        'Small2',
        'Full1',
        null,
      ]);
      expect(options[1].description, 'Màn Setting');
      expect(
        options[1].style!.values[NativeAdStyleKeys.ctaBackground],
        '#000000',
      );
    });

    test('optional keys use defaults, clamp ranges and apply by type', () {
      final source = adConfigJson(
        full: {
          'inter_home': {
            'type': 'inter',
            'ad_type': 'native_as_inter',
            'wait_ms': 40000,
            'step': 0,
          },
          'ads_splash': {'type': 'splash', 'ad_type': 'inter', 'step': 3},
          'banner_home': {
            'type': 'banner',
            'ad_type': 'native_as_banner_collap',
            'refresh_ms': 1000,
            'collapsible_position': 'top',
          },
          'banner_bad': {
            'type': 'banner',
            'ad_type': 'native_as_banner_collap',
            'collapsible_position': 'left',
          },
          // banner_collapsible: collapsible banner của AdMob.
          'banner_collap': {
            'type': 'banner',
            'ad_type': 'banner_collapsible',
            'collapsible_position': 'top',
          },
          // ad_ids.native bị bỏ qua: banner_collapsible chỉ dùng banner.
          'banner_collap_native': {
            'type': 'banner',
            'ad_type': 'banner_collapsible',
            'ad_ids': {
              'native': ['banner_collap_native.native'],
              'banner': ['banner_collap_native.banner'],
            },
          },
          'ob_full': {
            'type': 'onboarding',
            'ad_type': 'native',
            'pages': [2, 'x'],
          },
          'inter_flow': {
            'type': 'inter',
            'ad_type': 'inter_then_native',
            'fallback': 'skip',
          },
          'on_resume': {'type': 'resume', 'ad_type': 'aoa', 'custom_ui': true},
        },
      );
      final script = AdScript.parse(source);
      expect(script['inter_home']!.waitTime, const Duration(seconds: 30));
      expect(script['inter_home']!.stepCount, 1);
      // `step` chỉ áp cho placement type inter.
      expect(script['ads_splash']!.stepCount, 1);
      expect(script['banner_home']!.refreshRate, const Duration(seconds: 30));
      expect(
        script['banner_home']!.collapsiblePosition,
        AdCollapsiblePosition.top,
      );
      expect(
        script['banner_bad']!.collapsiblePosition,
        AdCollapsiblePosition.bottom,
      );
      expect(
        script['banner_collap']!.collapsiblePosition,
        AdCollapsiblePosition.top,
      );
      expect(script['banner_collap']!.selectedBranches, ['banner']);
      expect(script['banner_collap_native']!.selectedBranches, ['banner']);
      expect(
        script['banner_collap_native']!.collapsiblePosition,
        AdCollapsiblePosition.bottom,
      );
      expect(script['ob_full']!.pages, isEmpty);
      expect(script['inter_flow']!.fallback, AdFallbackMode.skip);
      expect(script['on_resume']!.customUi, isTrue);
      expect(script.resumeKey, 'on_resume');
    });
  });

  group('settings', () {
    test('missing keys use documented defaults', () {
      final script = AdScript.parse('{"version":1,"profiles":{"full":{}}}');
      final settings = script.settings;
      expect(settings.splashTimeout, const Duration(seconds: 10));
      expect(settings.splashFallback, isEmpty);
      expect(settings.languageNextStyle, AdNextButtonStyle.text);
      expect(settings.languageNextDelay, Duration.zero);
      expect(settings.languageShowLoading, isFalse);
      expect(settings.onboardingSwipe, isTrue);
      expect(settings.onboardingNextStyle, AdNextButtonStyle.icon);
      expect(settings.onboardingShowDots, isTrue);
      expect(settings.onboardingIndicatorPosition, AdIndicatorPosition.above);
      expect(settings.onboardingNextDelay, Duration.zero);
      expect(
        settings.onboardingFullCloseButton,
        OnboardingFullCloseButtonStyle.next,
      );
      expect(settings.onboardingPages, isEmpty);

      final gaps = script.profileSettings;
      expect(gaps.interGap, const Duration(milliseconds: 10000));
      expect(gaps.openInterGap, Duration.zero);
      expect(gaps.openGap, const Duration(milliseconds: 10000));
      expect(gaps.interGapIgnore, isEmpty);
    });

    test('invalid values fall back or clamp per key', () {
      final settings = AdScript.parse(
        adConfigJson(
          settings: {
            'splash_timeout_ms': 500,
            'splash_fallback': 'inter_language',
            'language_next_style': 'big',
            'language_next_delay_ms': 20000,
            'onboarding_show_dots': 'no',
            'onboarding_pages': {
              '0': {'next_style': 'text'},
              '3': {'next_delay_ms': 2000, 'show_dots': false},
            },
          },
        ),
      ).settings;
      expect(settings.splashTimeout, const Duration(seconds: 1));
      expect(settings.splashFallback, isEmpty);
      expect(settings.languageNextStyle, AdNextButtonStyle.text);
      expect(settings.languageNextDelay, const Duration(seconds: 10));
      expect(settings.onboardingShowDots, isTrue);
      expect(settings.onboardingPages.keys, [3]);
      expect(settings.onboardingPage(3).nextDelay, const Duration(seconds: 2));
      expect(settings.onboardingPage(3).showDots, isFalse);
      expect(settings.onboardingPage(3).nextStyle, AdNextButtonStyle.icon);
    });

    test('indicator position reads left and right', () {
      final settings = AdScript.parse(
        adConfigJson(
          settings: {
            'onboarding_indicator_position': 'left',
            'onboarding_pages': {
              '2': {'indicator_position': 'right'},
            },
          },
        ),
      ).settings;
      expect(settings.onboardingIndicatorPosition, AdIndicatorPosition.left);
      expect(
        settings.onboardingPage(1).indicatorPosition,
        AdIndicatorPosition.left,
      );
      expect(
        settings.onboardingPage(2).indicatorPosition,
        AdIndicatorPosition.right,
      );
    });
  });
}

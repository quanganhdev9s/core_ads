# core_ads

A reusable Flutter ads package that keeps app code independent from ad network
SDKs.

Apps import only:

```dart
import 'package:core_ads/core_ads.dart';
```

Detailed lifecycle notes:

- [Ads Load And Cache](ADS_LOAD_AND_CACHE.md)
- [Ads Show](ADS_SHOW.md)

## Quick Start

1. Define placements in the host app:

```dart
class AppAdPlacements {
  static const homeBanner = AdPlacement(
    key: 'home_banner',
    type: AdType.banner,
  );

  static const articleNative = AdPlacement(
    key: 'article_native',
    type: AdType.native,
    nativeFactoryId: 'Small1',
  );

  static const levelCompleteInterstitial = AdPlacement(
    key: 'level_complete_interstitial',
    type: AdType.interstitial,
    preloadAfterShow: true,
  );

  static const doubleReward = AdPlacement(
    key: 'double_reward',
    type: AdType.rewarded,
  );

  static const appOpen = AdPlacement(
    key: 'app_open',
    type: AdType.appOpen,
  );
}
```

`AdType` describes the ad format. `AdPlacement` describes where or why that ad
is used in the app.

2. Initialize ads:

```dart
CoreAds.addConsentListener((event) {
  final canRequestAds = event.canRequestAds;
  final failure = event.failure;
  // Update consent-related UI here.
});

await CoreAds.initialize(
  AdsConfig(
    environment: AdsEnvironment.production,
    adUnitIds: AdUnitIds.typed({
      AppAdPlacements.homeBanner: AdUnitId.single('ca-app-pub-xxx/banner'),
      AppAdPlacements.articleNative: AdUnitId.single('ca-app-pub-xxx/native'),
      AppAdPlacements.levelCompleteInterstitial: AdUnitId.waterfall([
        'ca-app-pub-xxx/interstitial_high',
        'ca-app-pub-xxx/interstitial_mid',
        'ca-app-pub-xxx/interstitial_backfill',
      ]),
      AppAdPlacements.doubleReward: AdUnitId.single(
        'ca-app-pub-xxx/rewarded',
      ),
      AppAdPlacements.appOpen: AdUnitId.single('ca-app-pub-xxx/app_open'),
    }),
    consent: AdsConsentConfig(
      enabled: true,
      requestTrackingAuthorizationOnIos: true,
    ),
    request: AdsRequestConfig(
      maxAdContentRating: AdsMaxAdContentRating.t,
    ),
    fullscreenCooldown: FullscreenAdCooldownConfig(),
    enableDebugLogs: false,
  ),
);
```

3. Render or show ads:

```dart
const AdsBanner(placement: AppAdPlacements.homeBanner);

const AdsNative(
  placement: AppAdPlacements.articleNative,
  height: 140,
  loading: AdsLoadingWidget(height: 140),
);

await CoreAds.load(AppAdPlacements.levelCompleteInterstitial);
if (CoreAds.canShow(AppAdPlacements.levelCompleteInterstitial)) {
  await CoreAds.showInterstitial(AppAdPlacements.levelCompleteInterstitial);
}
```

Always inspect returned results when the action controls app flow:

```dart
final result = await CoreAds.initialize(config);
if (result case AdFailed(:final failure)) {
  debugPrint('Ads init failed: ${failure.code}');
}
```

## Platform Setup

core_ads depends on `google_mobile_ads` 9.3.0: the GMA Next-Gen SDK 1.7.0 on
Android and Google Mobile Ads SDK 13.13 on iOS, UMP SDK 4.0.0 on Android and
3.1.0 on iOS. If the host app also lists `google_mobile_ads` in its own
`pubspec.yaml`, use the same version. On iOS, Swift Package Manager picks up the
new SDK on the next build; with CocoaPods, run `pod update Google-Mobile-Ads-SDK`.

### Android: Next-Gen SDK only

On Android, core_ads supports only the GMA Next-Gen SDK
(`com.google.android.libraries.ads.mobile.sdk:ads-mobile-sdk`). The older
`play-services-ads` SDK is not supported. `google_mobile_ads` picks the Next-Gen
SDK when the build gets the Dart define `USE_NEXT_GEN_SDK=true`. Without it,
the Android build stops at `:core_ads:coreAdsRequireNextGenSdk` with a message
that names the missing flag.

Turn the flag on in one of two ways:

- Pass `--dart-define=USE_NEXT_GEN_SDK=true` to every `flutter run` and
  `flutter build`, and add it to the IDE run configurations.
- Or add it once in `android/settings.gradle.kts`, before `include(":app")`, so
  every build gets it, including IDE runs without arguments (the example app
  does this):

```kotlin
gradle.beforeProject {
    val nextGen = java.util.Base64.getEncoder().encodeToString("USE_NEXT_GEN_SDK=true".toByteArray())
    val defines = findProperty("dart-defines")?.toString().orEmpty()
    if (nextGen !in defines.split(',')) {
        extensions.extraProperties["dart-defines"] = if (defines.isEmpty()) nextGen else "$defines,$nextGen"
    }
}
```

The flag changes only Android; iOS stays on Google Mobile Ads SDK 13.13.

Mediation adapters belong to the host app, not to core_ads. Use the adapter
versions that Google lists for Next-Gen SDK 1.7.0. A native ad factory the app
registers itself must implement the Next-Gen `NativeAdFactory` of
`google_mobile_ads` and use the Next-Gen classes
(`com.google.android.libraries.ads.mobile.sdk.nativead.NativeAd` and
`NativeAdView`, with `registerNativeAd(ad, mediaView)`).

The host app must configure a Google Mobile Ads app ID before initializing ads.

Android `android/app/src/main/AndroidManifest.xml`:

```xml
<application>
  <meta-data
      android:name="com.google.android.gms.ads.APPLICATION_ID"
      android:value="ca-app-pub-xxx~yyy" />
</application>
```

iOS `ios/Runner/Info.plist`:

```xml
<key>GADApplicationIdentifier</key>
<string>ca-app-pub-xxx~yyy</string>
```

Use Google's sample app IDs only in test apps. Production builds should use the
real app IDs from AdMob.

## Remote Config ad script

The host app fetches and activates Firebase Remote Config, then passes the JSON
value (for example, `ad_config`) to the package. `core_ads` does not own a
Firebase project or fetch interval. The JSON follows the ad config document
exported from the web tool (`version: 1`); `test/fixtures/ad_config_v111.json`
is a real example. What the host app must build around the package (screens,
call sites, user flags, resume) is listed in
[APP_INTEGRATION.md](APP_INTEGRATION.md).

Wait for the config before the first `applyRemoteJson`, on every launch (as the
Android base 1.0.2 does). Start `fetchAndActivate()` as the app opens without
awaiting it, then wait for that fetch to finish (success or failure) for at
most 5 seconds before the first `applyRemoteJson`; the wait is part of the
Splash minimum time. On failure or timeout use the value activated last time
(Firebase keeps it on the device). An empty string means no config yet (a
first install whose fetch failed): skip `applyRemoteJson` (an empty string is
invalid JSON), still call `initialize()`,
and Splash goes on without ads. Applying too early leaves Splash on an empty
config on a first install; applying an old value and then a new one a few
seconds later reinitializes `CoreAds` and drops loaded ads. Steps and code:
[APP_INTEGRATION.md](APP_INTEGRATION.md), section 1.

Declare the placement names (the keys of the web JSON) once in the app and pass
those constants to every call; never type a key string at the call site. A
mistyped key is treated as a missing placement and silently shows nothing.

```dart
/// Placement names from the web JSON, exactly as the web tool exports them.
abstract final class AdKeys {
  static const adsSplash = 'ads_splash';
  static const nativeLanguage = 'native_language';
  static const interMain = 'inter_main';
  static const bannerHome = 'banner_home';
}
```

```dart
// Adjust (the app's own adjust_sdk; core_ads does not depend on it). Start it
// first in main(), before any await: on a first install the attribution needs
// a round trip to the Adjust server, so starting early shortens the Splash
// wait. Keep the latest network until the ads controller exists.
String? adjustNetwork;
AdScenarioController? adsForAdjust;
void onAdjustNetwork(String? network) {
  if (network == null) return;
  adjustNetwork = network;
  adsForAdjust?.onAdjustAttribution(network);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final adjustConfig = AdjustConfig(
    adjustAppToken,
    // App config: where Adjust records data, not the attribution itself.
    kReleaseMode ? AdjustEnvironment.production : AdjustEnvironment.sandbox,
  );
  // Attribution computed by the Adjust server: first result and later changes.
  adjustConfig.attributionCallback = (a) => onAdjustNetwork(a.network);
  Adjust.initSdk(adjustConfig);
  // Later launches: the SDK already stored the attribution and the callback
  // does not fire again, so read the stored value (no await needed).
  Adjust.getAttribution().then((a) => onAdjustNetwork(a.network));
  await Firebase.initializeApp();
  // …
}
```

```dart
final ads = AdScenarioController(
  // No initialScript: the package bundles no default config, so there are
  // no ads until the first applyRemoteJson succeeds.
  resolveAdUnitIds: (name, type) => googleTestIds[type]!, // only with useTestIds
  buildAdsConfig: (ids) => AdsConfig(
    environment: AdsEnvironment.production,
    adUnitIds: ids,
  ),
  isPremium: user.isPremium,
  adjustEnabled: true, // the app forwards Adjust attribution
  nativeCheckReuseKey: AdKeys.nativeHomeFeed, // optional, see "User groups"
);
// Hand the attribution kept since main() to the controller, then later ones.
adsForAdjust = ads;
if (adjustNetwork case final network?) ads.onAdjustAttribution(network);

// Splash: on a first install wait up to 2 s for the user source.
await ads.awaitAudience(source: remoteConfigJson);
// Empty string = no config yet (see above): skip it, only initialize.
// The package picks FULL / BASIC from ads_profile and the user group.
if (remoteConfigJson.isNotEmpty) await ads.applyRemoteJson(remoteConfigJson);
await ads.initialize();

// At a screen's inline ad location:
CoreAdSlot(controller: ads, placementKey: AdKeys.bannerHome);

// Optional preload; disabled placements return an empty result map.
await ads.preloadNative(AdKeys.nativeLanguage);
await ads.preloadScenario(AdKeys.interMain);

// At the app-defined moment for a full-screen placement:
final result = await ads.showFullscreenAds(
  context,
  AdKeys.interMain,
  // Optional: the default loading screen is AdLoadingView.
  loading: const Center(child: CircularProgressIndicator()),
  preloadNextAd: true, // Default: load the following native while inter shows.
);
// Continue product navigation after the ad sequence finishes.
```

### File structure

```json
{
  "config_version": "111",
  "version": 2,
  "ads_profile": 2,
  "settings": {"splash_timeout_ms": 10000, "splash_fallback": ["inter_language"]},
  "profiles": {
    "full": {
      "settings": {"inter_gap_ms": 20000, "inter_gap_ignore": ["ads_splash"]},
      "placements": {
        "banner_home": {
          "type": "banner",
          "ad_type": "native_as_banner_collap",
          "enable": true,
          "ad_ids": {"native": ["ca-app-pub-…/1", "ca-app-pub-…/2"]},
          "template": "collap1_custom",
          "open_ad_click_from": 2,
          "open_ad_percent": 50,
          "open_ad_percent_step": 5
        }
      }
    },
    "basic": {"settings": {}, "placements": {"banner_home": {"type": "banner", "ad_type": "banner", "enable": false, "ad_ids": {"banner": ["ca-app-pub-…/3"]}}}}
  },
  "templates": {"collap1_custom": {"base": "Collap1", "cta_bg": "#F393D7"}}
}
```

- `version` is the file format. It decides which keys the collapse button of
  `native_as_banner_collap` reads: `1` = `open_ad_on_clicks` (a list of tap
  numbers), `2` = `open_ad_click_from` / `open_ad_percent` /
  `open_ad_percent_step` (a chance). A file without `version` is read as `1`;
  a newer number is read as `2`. The key set of the other format is logged and
  ignored. `version` never rejects a file.
- `ads_profile` picks who uses FULL: `0` off, `1` everyone, `2` marketing
  users only, `3` everyone except test devices. Premium users never see ads.
  A missing or invalid value (not 0–3) counts as `1` and is logged, like the
  Android base. The package detects the user group itself (see "User groups");
  the app only reports Premium and forwards Adjust attribution.
- Each profile is already merged (defaults + overrides). The parser reads only
  `profiles.<selected>`; every placement exists in both profiles and a
  placement that does not run has `enable: false`.
- A placement's `type` decides where it sits (`splash`, `onboarding`, `inter`,
  `banner`, `resume`, `native`, `reward`, `reward_inter`); `ad_type` decides
  which ads show and in which flow. Placement names are free-form: the package
  never infers behavior from a name.
- `ad_ids` holds up to 3 IDs per unit type in priority order (waterfall).
  `inter_then_native` has both `inter` and `native`.
- `templates` at the root follows the Android base:
  - a new name (for example `cta_top_purple`) is a custom template: the
    built-in `base` layout plus its own style. It does not inherit the style
    override of its `base`;
  - a built-in name (for example `"Big2": {"cta_bg": "#FF0000"}`) only
    overrides that template's style for every placement using it, including
    placements that get it as their default. Its `base` is ignored.

  Built-in templates are `Big1`…`Big9`, `Small1`…`Small5`, `Tiny1`/`Tiny2`,
  `Collap1`…`Collap3` and `Full1`…`Full5`. Other SDK factories (`Card1`,
  `LanguageStart1/2`) can still be used by widgets directly. Template names
  ignore case and surrounding spaces.
- A template never disables a placement. An unknown name (a typo, or a
  template added on the web after this app version shipped), a custom
  template whose `base` is unknown, and a template outside the `ad_type`'s
  group all use the `ad_type`'s default template. A custom template keeps
  its style in that case. Each case is logged as
  `[CORE_ADS][REMOTE_CONFIG_ERROR]`.

| `type` | Allowed `ad_type` | Keys read |
|---|---|---|
| `splash` | `aoa`, `inter`, `native_as_inter`, `inter_then_native` | `wait_ms`, `fallback` |
| `onboarding` | `native` (Full template) | `pages`, `wait_ms` |
| `inter` | `inter`, `native_as_inter`, `inter_then_native` | `step`, `wait_ms`, `fallback` |
| `banner` | `banner`, `banner_collapsible`, `native_as_banner`, `native_as_banner_collap` | `refresh_ms`, `collapsible_position`, `open_ad_on_clicks` (version 1) or `open_ad_click_from` / `open_ad_percent` / `open_ad_percent_step` (version 2) |
| `resume` | `aoa`, `inter`, `native_as_inter`, `inter_then_native` | `custom_ui`, `wait_ms`, `fallback` |
| `native` | `native` | `wait_ms` (Full template) |
| `reward` / `reward_inter` | same as type | — |

Templates must fit the ad type: `native_as_inter`, `inter_then_native` and
`onboarding` use Full; `native_as_banner` uses Small/Tiny;
`native_as_banner_collap` uses Collap; `native` uses Big/Small/Tiny/Full. A
missing template falls back to `Big1`, `Full1`, `Small1` or `Collap1`
respectively. `Collap1` resolves to factory `Collap1Expanded`, paired with
`Collap1Collapsed` for the same loaded ad.

A placement's `templates` list (one ad unit, a different layout per screen)
is selected per screen with `CoreAdSlot(template: ...)` or
`resolve(key, template: ...)`, by template name or `desc`; the app decides
which screen uses which entry. The first entry is the main template. Other
entries load under their own placement (`<key>.native@<template>`) because a
native ad's layout is fixed when it loads.

Custom template style fields override only those properties in the
Android/iOS native view; omitted or malformed fields keep the base layout's
values and numbers outside their range are clamped. `cta_bg` is a color
(`#RRGGBB` / `#AARRGGBB`) or a gradient, as on the Android base:

```json
"cta_bg": {"angle": 90, "stops": [{"color": "#7B2FA6", "pos": 0}, {"color": "#E0457B", "pos": 100}]}
```

- `angle` is in degrees: 0 runs left → right and 90 runs bottom → top.
- `pos` is 0–100.
- Invalid stops are dropped and the rest are sorted by `pos`; at most 8 are
  kept.
- With fewer than 2 valid stops, the CTA keeps the template's color. `card_stroke_dp` alone
changes an existing border; `card_stroke` adds a border with width 1 when the
base has none. A custom
`card_bg` on a Full layout also colors the Flutter background around the
native view and the system bars.

`media_height_dp` (120–400) caps the media of layouts whose media fills the
rest of the card (Big, LanguageStart, expanded Collap). It is not a fixed size:
- the media takes the space left in the card but never grows past this value;
- the cap scales with the slot width like the rest of the layout, but never
  below 120: AdMob does not serve video ads into a MediaView smaller than
  120 × 120;
- when space is short, the media shrinks first, down to 120. Only then does the
  whole layout scale down. The text and the CTA stay inside the slot;
- `CoreAdSlot`, `AdsLanguageStartNative` and the Welcome Back screen size the
  slot to the content (fixed part scaled to the slot width + the scaled cap),
  up to the template's normal height. A small cap therefore leaves no
  blank space under the CTA. An app-supplied `nativeHeight` is kept as is.

It does not apply to Full layouts or to layouts whose media sits in a
fixed-height row: Small and Card on iOS, which keep their 120 media. Android
Small and Tiny have no media.

### Validation

Only file-level problems reject an update with `FormatException`: malformed
JSON, missing `profiles` or the selected profile.
The previous script stays active. An `ads_profile` outside 0–3 is logged and
read as `1`.

Anything else is logged as `[CORE_ADS][REMOTE_CONFIG_ERROR]` and handled
locally: a placement with an unknown `type`/`ad_type`, a disallowed pair, a
non-boolean `enable`, an unknown or misfitting template, or an empty required
`ad_ids` list is disabled on its own. An optional key of the wrong type uses
its documented default; a number out of range is clamped (`refresh_ms`
between 1 and 29999 becomes 30000).

### Settings

`AdScriptSettings` exposes the shared `settings` with documented defaults:
`splashTimeout`, `splashFallback`, `languageNextStyle`, `languageNextDelay`,
`languageShowLoading`, `onboardingSwipe`, `onboardingFullCloseButton`, and
`onboardingPage(page)` which merges `onboarding_pages` overrides over the common
onboarding settings. The package only parses these values; the app renders the
Splash, Language and Onboarding screens. The example's Onboarding
(`example/lib/pages/scripted/intro_screen.dart`) shows the Next rule built on
`CoreAdSlot.onStatusChanged`.

`AdProfileSettings` (`script.profileSettings`) holds the selected profile's
gaps, applied to `CoreAds` on initialize/update: `inter_gap_ms` (default
10000), `open_gap_ms` (default 10000), `open_inter_gap_ms` (default 0, both
directions) and `inter_gap_ignore`. All times are in milliseconds.

### Splash

Call `showSplashAds(context, AdKeys.adsSplash, loading: ..., readyTimeout: ...)`
from the Splash screen, only after waiting for the config and applying it
(see Remote Config ad script). Called earlier, the script is still empty: the
call returns without an ad, `splashTimeout` is only the default, nothing is
marked for `splash_fallback`, and preloads load nothing. It runs the flow like
`showFullscreenAds`.
`splash_timeout_ms` belongs to the app's Splash screen, so the package does not
apply it: the app reads `script.settings.splashTimeout` and passes it (or the
time left on Splash) as `readyTimeout`; past it the call returns without an
ad. When the placement is enabled but no ad was shown it calls
`markSplashAdMissed()`. The first time the app then calls `showFullscreenAds`
with a placement listed in `settings.splash_fallback`, the package shows one
make-up flow there instead of the normal one, like the Android base:

- an enabled placement runs its own `ad_type` (inter, inter then native, or
  full-screen native) with its `fallback` and `template`;
- a disabled placement (or one whose `ad_type` has neither an interstitial nor
  a native) shows one plain interstitial from its `ad_ids.inter`; without
  those IDs the make-up is dropped with a `[CORE_ADS][REMOTE_CONFIG_ERROR]`
  log and the placement runs its normal flow;
- `step` and every fullscreen gap are skipped for this show (it still starts
  a new gap); it happens at most once per `markSplashAdMissed`.

Pass `preloadSplashFallback: !setupCompleted` to `showSplashAds` (or
`markSplashAdMissed(preload: true)`) when the user goes on to the first-run
Language / Onboarding flow: the make-up ads of the first listed placement
start loading right away. Returning users go straight to Home, where it is
unclear which placement comes first, so nothing is preloaded for them.

A Splash interstitial that arrives after Splash stopped waiting is not wasted:
like the Android base, a repeating `type: inter` placement (not one listed in
`splash_fallback`) takes that ad before its own right before showing (its own
ad, if any, moves to Splash for a later placement) and loads nothing while it
is there. Gaps, `step`, `onBeforeInterstitialShow` and the SDK events (shown,
impression, paid) count for the placement being shown; AdMob still credits the
revenue to the Splash ad unit (`adUnitId` in the event).

Loaded ads are shared between placements of the **same ad type** with the
**same ad unit ID chain** (identical `ad_ids`, same order), like the ID pool
of the Android base: a placement with no ad takes an unused one from such a
placement instead of sending a request, oldest first. Interstitial, App Open,
rewarded and rewarded interstitial ads are taken when the placement loads and
when it is about to show; the giving placement loads or takes again when it
needs an ad. A native ad is taken only after it was returned without an
impression (its screen closed), never while preloaded for a screen about to
open, and is redrawn with the receiving placement's template (package
templates only). From then on `onLoaded`, impression, click and `onPaid` carry
the receiving placement. `CoreAds.takeLoadedAd(placement)` does this on demand,
for example before the app opens its own loading screen.

### Showing ads

`showFullscreenAds(context, key)` runs the placement's whole flow. The app
chooses when to call it and where to navigate after it returns. The loading
screen and the native full screen open on the root navigator, so they also
cover a shell around nested navigators (tab bar, a banner in a `ShellRoute`),
like an Android Activity. Widgets the app places outside the root navigator
(for example a banner in `MaterialApp.builder`) stay visible next to them. Each check
below skips **the whole flow** (no interstitial and no native), and
`result.fullscreenResult` carries the reason:

1. `step` (placement `type: inter`): with `step: 2`, calls 1 and 3 return
   `step_count_skipped`; calls 2 and 4 continue. A call that reaches its turn
   but shows no ad (blocked by a gap, not loaded) is not counted, so the next
   call tries again. Counts live in memory per placement (an app restart
   starts from 0), survive script updates and audience switches; `preload`
   does not count.
2. Gaps → `fullscreen_gap_active`. An inter-like flow (`inter`,
   `native_as_inter`, `inter_then_native`), including one of the `type:
   resume` placement, counts as an interstitial: it checks `inter_gap_ms` and
   `open_inter_gap_ms`. An `aoa` flow (Splash or resume) checks `open_gap_ms`
   and `open_inter_gap_ms`; the App Open of the `type: splash` placement is
   never blocked. A reward that showed also counts as an interstitial (see
   Rewarded ads). Like the Android base, `inter_gap_ignore` only lifts
   `inter_gap_ms` for the inter-like flow of the listed placement (the resume
   placement included): it still waits `open_inter_gap_ms`, `aoa` flows get
   no exemption, and every ad that shows starts the gaps, listed or not.
3. `inter_then_native` with `fallback: skip` loads both ads first and skips the
   flow when either is missing → `fallback_skipped`. With `show_available`
   (default) it shows whichever loaded.

All gaps run from the moment the ad is closed. The full-screen native lives on
its own backdrop route, like the Android base's `NativeBreakActivity`. The
backdrop opens with no transition as soon as the interstitial or App Open ad
reports being shown, so it lies under the ad in the native's background
colour: when the ad closes the user sees that background, not the previous
screen, and the native is attached right away. The native is not rendered
under the ad (a covered ad must not count an impression). If the native is
still loading (after the ad, or for a native without interstitial such as
Onboarding), the flow waits on the backdrop with the app's `loading` widget,
and the native then replaces the loading on that same route: the previous
screen never shows in between, whatever `onAdReady` does. With
`loading: null` it waits on the previous screen (removing a backdrop already
open), as the wait may have no limit. A native that never loads leaves no empty page: the
backdrop is removed (`result.nativeLoadFailure`). Closing the native removes
the backdrop with no transition (the default Welcome Back is removed in the
same frame). The flow returns one frame later, once the native widget is gone
and has cleared the placement's cache, so a `preloadScenario` or
`preloadNative` called right after the call returns loads a fresh ad for the
next time (`showOnboardingAds` does this itself for the next page, see below). When it closes
it is recorded like an interstitial (`CoreAds.markFullscreenShown`). Gaps also survive
`CoreAds.initialize` being called again in the same session (new remote
config, audience switch). `result.adShown` tells whether the user saw any ad. Only one flow
runs at a time (`fullscreen_flow_active`).

The `loading` widget fills a temporary route while the
interstitial or App Open ad of the flow is loading. `AdLoadingView` is the
package's own: a spinner with "Loading ad" below it, on the theme background.
It is the default of `showFullscreenAds`, `showOnboardingAds` and
`startResumeAds`; `showSplashAds` has no loading screen by default (the Splash
screen stays on screen while waiting). For an Onboarding native it fills the
native's backdrop, and the native replaces it on that route. The user
cannot close it: it has no close button or Try again and blocks Back; it
closes when the ad covers the app, the load fails or `readyTimeout` passes.
Its text, like the package's "Welcome Back", "Continue" and "Next", follows the
app's language (`MaterialApp.locale` /
`supportedLocales`, not the device). The package reads it at build time; the
app passes nothing. An app that declares no `supportedLocales` is English-only
to Flutter, so the texts stay English. 67 languages are built in, covering the
usual Android `values-*` folders: af, am, ar, az, be, bn, ca, ceb, cs, da, de,
el, en (default), es, et, fa, fi, fil / tl, fr, ga, gl, gu, ha, hi, hr, hu,
id / in, ig, it, ja, jv, kk, km, kn, ko, ml, mr, ms, my, ne, nl, no, pa, pl, ps,
pt, ro, ru, sd, si, sk, sl, sr (Cyrillic), su, sv, ta, te, tg, th, tr, uk, ur,
uz, vi, yo, Simplified zh and Traditional zh (`zh-Hant`, `zh-TW`, `zh-HK`). A
regional locale (`es-US`, `fr-CA`, `pt-BR`, `bn-BD`, `zh-CN`) uses its
language's text; any other language gets English. The texts live in
`lib/src/core/l10n/ad_strings.dart`.

For the app to open in the device's language (see the example's
`example/lib/app/example_locales.dart`):
- list it in `supportedLocales`, with `en` first (a language outside the list
  falls back to English). Flutter 3.47 has no Material / Cupertino texts for
  ceb, ha, ig, jv, sd, su, tg and yo (Cupertino also lacks ps): add English
  fallback delegates, or the app fails with `No MaterialLocalizations found`
  on such a device;
- Android: the APK needs a `values-xx` resource for it (such as `app_name`).
  Without one Android moves English to the front of the locale list it gives
  Flutter, and the app shows English. AndroidX covers most languages; of the
  list above it lacks ceb, ga, ha, ig, jv, ps, sd, su, tg and yo;
- iOS: list it in `CFBundleLocalizations` in `Info.plist`, so it shows in the
  app's own language setting in iOS Settings. An app with its own localization passes its text through `message`,
which runs at build time, so the text follows a language change, even for the
`loading` given once to `startResumeAds`:

```dart
// A top-level or static function keeps the widget const.
String loadingAdText(BuildContext context) => S.of(context).loadingAd;

loading: const AdLoadingView(message: loadingAdText),
```

Any other widget works too. With `loading: null` (or the Splash default) the
flow waits on the current screen: the user can still tap it and
the ad pops up once loaded within `readyTimeout`. The loading screen closes when the SDK
reports the ad is shown, or when loading fails. While a full-screen native is
loading the widget fills the native's backdrop instead (see above). An already
ready ad shows without it. When an ad is not
ready the flow loads it and waits at most `readyTimeout` (default 5 seconds,
`AdScenarioController.defaultFullscreenReadyTimeout`, for `showFullscreenAds`
and `showOnboardingAds`; `Duration.zero` = until the load ends). Past it the
call returns, skipping that ad, while the ad keeps loading for the next call. It caps the total time the user looks at the
loading screen before an ad shows: when the interstitial is missing, waiting
for the native shares the same limit; the native after a shown interstitial
gets a new one. `preloadNextAd` (default true) loads the following native
while the interstitial or App Open ad is showing; `skipInterstitial` drops only
the interstitial step.

With debug logs on (`enableDebugLogs`), every wait of these flows and of
`showRewardAds` logs one line when it ends, like the Splash / Onboarding timing
logs of the Android base: the placement, how long it waited, the limit, the
outcome and whether the network reaches the internet, for example
`ads_splash.inter: waited 2609 ms (limit 8000 ms) → ready · online=true`. The
outcome is `ready`, `timeout` (`readyTimeout` passed), `offline`, the load's
failure code (`no_fill`, `backing_off`, ...) or `stopped` (the flow ended while
waiting, for example the user closed the reward loading screen). An ad that was
already loaded logs nothing: there was no wait. `CoreAds.isOnline` gives the
app the same network state for its own logs; the example logs how long Splash
took to move on and when each Onboarding page showed Next.
Call `preloadScenario(key)` to load every enabled step of a placement, or
`preloadNative(key)` to load only its enabled native steps.
`coordinator.showInterstitial(key)` is a lower-level call that only applies
`step` and shows the interstitial step; `CoreAds.showInterstitial` uses none of
the script rules.

An `onboarding` placement uses `showOnboardingAds(context, key, page: page)`
instead (`showFullscreenAds` throws for it): call it after leaving each
Onboarding page except the last, with the page just finished (from 1). The
package does not count pages itself: the native page appears whenever `page` is
listed in `pages`, including when the user swipes back and passes that page
again. Preloading: the app calls `preloadNative(key)` once when Onboarding
opens, for the first page in `pages`. After that the package takes over: once a
call for a page in `pages` returns (the native shown and gone, or not shown),
it preloads the native for the next page in `pages`, if there is one and the
placement is on. An extra `preloadScenario` / `preloadNative` from the app
right after the call joins that same load. If ads are not usable yet when
the call starts (the package is initializing, or retrying a failed
initialization), the native page waits up to 3 seconds for them, inside
`readyTimeout` and on the app's `loading` widget, like `SDK_WAIT_MS` in the
Android base; still not usable, the page is skipped. Offline, it does not wait.
Its close button follows
`settings.onboarding_full_close_button`. The text button reads "Next" in the
app's language (see `AdLoadingView` below); an
app with its own localization passes `nextLabel: (context) =>
S.of(context).next`. A long word shrinks to fit the button.

### Resume

```dart
// Only once the first-run flow (Language / Onboarding) is done.
if (setupCompleted) {
  ads.startResumeAds(
    navigatorKey: appNavigatorKey, // the MaterialApp's navigatorKey
    // `loading` defaults to AdLoadingView; pass one only for another widget.
    readyTimeout: const Duration(seconds: 5), // the default
    // Texts, images and text styles of the default Welcome Back screen;
    // without texts it uses the package's own, in the app's language.
    welcomeBackStyle: AdWelcomeBackStyle(
      title: (context) => S.of(context).welcomeBack,
      continueLabel: (context) => S.of(context).continueLabel,
    ),
    // Used only when on_resume has custom_ui: true and ad_type is not aoa.
    welcomeBack: (context, request) =>
        MyWelcomeBack(onContinue: request.onContinue),
  );
}
// Before opening share, an image picker, IAP or a system permission dialog:
ads.skipNextResume();
```

The package does not know the app's first-run flow, so the app calls
`startResumeAds` only after it (`setupCompleted`), like the Android base;
otherwise returning to the app in the middle of Onboarding shows a resume ad.

`startResumeAds` listens to AdMob's foreground/background events and runs the
`type: resume` placement (`script.resumeKey`) each time the app returns from
the background, including after the user left through an ad click. It does
nothing on the first app open, while a fullscreen flow or the Welcome Back
screen is open, right after `skipNextResume()`, or when the placement is off
or inside its gaps: `aoa` follows `open_gap_ms` and `open_inter_gap_ms`;
`inter`, `native_as_inter` and `inter_then_native` count as an interstitial and
follow `inter_gap_ms` and `open_inter_gap_ms`.

The Welcome Back screen depends on the config:

| `on_resume` | Before the ad |
|---|---|
| `ad_type: aoa` | nothing, the App Open ad shows directly |
| `custom_ui: true` and `welcomeBack` given | the app's screen from `welcomeBack`; `request.onContinue` shows the ad and closes it |
| `custom_ui: false` (or no `welcomeBack`) | the package's `AdWelcomeBackScreen` (below) |

Either screen opens and closes with no page transition, like the loading screen
and the native backdrop, so two screens never overlap half transparent.

`AdWelcomeBackScreen` follows the WaveZ design in light and dark
(`Theme.of(context).brightness`) and the Android base:

- a fixed 531 dp header (`AdWelcomeBackScreen.headerHeight`, from the
  412 × 531 design): a picture under the status bar with the "Welcome Back"
  title and the Continue button over its bottom, on a gradient. The
  `native_welcome_back` native sits at the bottom of the screen (none when it
  is off or fails), at most 60% of the screen height; spare room stays empty
  between the header and the native;
- when the space above the native is under 531 dp (small phone, landscape)
  the header scrolls while the native stays at the bottom. It opens scrolled
  to its end, so the title and Continue show at once and the top of the
  picture is hidden until the user drags down. Continue is 48 tall and grows
  with large text. The
  example's debug build has device_preview chips on the overview: "Welcome
  Back · sáng" / "Welcome Back · tối" (switch the simulated light / dark mode
  and open the screen at once, while the theme is still changing; they turn
  on Marketing user) and screen sizes (SE, SE landscape, 320×480, 200% text,
  real device). Like a real resume, nothing opens until the gap since the
  last ad (`*_gap_ms`) is over;
- opening it loads that native and the ads behind Continue; the button spins
  while they load (at most 3 seconds), then, when there is a native, counts
  down 3 seconds from the opening ("Continue (3)") before it can be pressed;
- Continue (or Back) shows the `on_resume` ads by `ad_type` if they are loaded,
  without waiting more or a loading screen, then closes the screen;
- the title uses Fredoka 700 and the button Nunito 700. Both fonts ship with
  the package (SIL OFL 1.1, `assets/fonts/`); the app declares nothing.
  `AdWelcomeBackStyle` changes the texts, the pictures and the text styles;
- "Welcome Back", "Continue" and "Continue (3)" come in the app's language
  (like `AdLoadingView`). An app with its own localization passes functions
  that read the text from the context: `title`, `continueLabel` and
  `continueCountdownLabel` (which also gets the seconds). They run at build
  time, so the texts follow a language change although `startResumeAds` is
  called once. The title stays on one line as designed; a long one shrinks to
  fit the width;
- the bottom native uses the `template` of `native_welcome_back` exactly as
  the JSON sets it (with its style from `templates`): the screen changes
  neither its layout nor its colours, in dark mode too, and does not reload
  the ad when the app switches light / dark while it is open. The WaveZ
  design and the Android base use `Big1` (media on top, icon, title, stars and
  body, a full-width install button below). For a native that suits a dark
  background, give `native_welcome_back` a dark custom template in
  `templates`;
- the slot height comes from the base template (`Big1`: 36% of the screen on
  Android, 42% on iOS, at most 60%). A `media_height_dp` in the style caps the
  media and can make the slot shorter (see the custom template style fields).
  A large `cta_height_dp` can still outgrow the slot and lose its bottom part.

`native_welcome_back` is only the bottom native of that screen. The native
shown after the interstitial of an `inter_then_native` `on_resume` uses
`on_resume`'s own `ad_ids.native` and `template`.

When an `aoa` ad (or the ad behind Continue on the app's own screen) is not
loaded yet, the `loading` screen (default `AdLoadingView`; the user cannot
close it) covers the app for at most `readyTimeout` (default 5 seconds). Past it the loading screen closes and the user goes on
without an ad; the load is not cancelled, so the ad waits (it never pops up on
its own) and the next return shows it right away.

Apps with their own lifecycle handling can call `showResumeAds()` instead. The
controller stops listening when disposed.

### Rewarded ads

`showRewardAds(context, key, onRewardEarned: ...)` runs a `type: reward` or
`type: reward_inter` placement when the user taps "watch an ad", like
`showReward` of the base Android app:

```dart
final result = await ads.showRewardAds(
  context,
  AdKeys.rewardUnlock,
  onRewardEarned: () => unlockLesson(),
  loading: const AdLoadingView(message: loadingAdText), // optional
);
switch (result.status) {
  case AdRewardStatus.rewarded:    // the SDK confirmed the reward
  case AdRewardStatus.skipped:     // closed the ad before the reward, or closed the loading screen
  case AdRewardStatus.unavailable: // see result.failure; Premium users land here too
}
```

- An ad already loaded shows at once.
- Otherwise the ad starts loading and `loading` (default `AdLoadingView`)
  covers the whole screen, like the interstitial flow. Back does not close it.
  Like the reward dialog of the Android base, only this loading screen gets
  extras from the package, around the app's own `loading` widget too:
  - a close button (X) at the top end, always shown: the user stops waiting
    and the call returns `skipped`;
  - a failed load (no fill, network error), the end of `readyTimeout`
    (default 15 seconds, `Duration.zero` = until the load ends), or a network
    that is lost or cannot reach the internet does not close the screen: it
    turns into "Couldn't load ad" with a **Try again** button. Without
    internet the screen opens and shows this at once. Try again loads again
    and restarts the wait; closing returns `skipped`;
  - these texts follow the app's language like `AdLoadingView` (same 67
    languages, `lib/src/core/l10n/ad_strings.dart`);
  - only a configuration error (consent denied, a test ad unit ID in
    production) closes the screen at once and returns `unavailable` with
    that `failure`.

  A load still running is not cancelled when the user closes the screen: the
  ad waits for the next tap, which shows it at once.
- The loading screen stays under the ad until the ad covers the app, so the
  previous screen does not flash before the ad.
- `unavailable` with no `failure` means the placement is off (`enable: false`,
  missing from the script, Premium or `ads_profile` off). The app decides
  whether to grant the reward anyway or ask the user to try later. A load
  that failed is not `unavailable`: the user already saw "Couldn't load ad"
  and closed it (`skipped`), so the app needs no error message of its own.
- Reward is not blocked by `step` or the fullscreen gaps (the user asked for
  it), loads only when tapped, and does not load the next ad after the show.
- A reward (or rewarded interstitial) that showed without an error, rewarded
  or skipped, counts as one interstitial for the gaps, from the moment it
  closes (like the Android base): the next inter waits `inter_gap_ms` and App
  Open waits `open_inter_gap_ms`, even when the reward placement is listed in
  `inter_gap_ignore`. A failed show records nothing.
  While another fullscreen flow runs, it returns `unavailable` with
  `fullscreen_flow_active`.

### User groups

The controller detects the user group like the Android base (`AdAudience`,
`InstallReferrerSource`, `NativeAds.preloadCheck`) and stores each result in
SharedPreferences (`core_ads.*` keys), so later launches use it at once:

- Marketing user (`ads_profile: 2`): the Play Install Referrer (Android, read
  once; `gclid`, `gbraid`, `wbraid`, `adjust_reftag` or `adjust_tracker` means a
  paid install) or the Adjust attribution the app forwards with
  `onAdjustAttribution(network)` (a network containing "organic", or "Untrusted
  Devices", is not marketing). A paid referrer always wins. Unknown → BASIC.
  Pass `adjustEnabled: true` when the app uses Adjust; otherwise attribution is
  treated as never coming and only the referrer counts.
- Test device (`ads_profile: 3`): after `initialize()` succeeds the package
  loads one native from the `native_check` placement of the JSON (`full`
  first, then `basic`), once per app launch, through the network and backoff
  gates, without retries. A headline starting with "Test Ad" (Google served a
  sample ad; on iOS also "Test mode", the iOS SDK's label) means a test device
  → BASIC; any other headline → FULL. No result
  yet → FULL. With `nativeCheckReuseKey`, the first load of that native
  placement takes the `native_check` ad instead of sending a request, and the
  native view is re-rendered with that placement's template.
- Premium: `isPremium` at construction, `setPremium(bool)` later.

`awaitAudience({source})` is for Splash: it waits for the referrer, then for
attribution only when the referrer is not paid, no attribution is known and
`ads_profile` is 2 (or unknown), at most 2 seconds; it returns the time spent so
the app can take it off the Splash minimum time. Later launches return at once.
Results are readable at `ads.audience.isMarketingUser` /
`ads.audience.isTestAdDevice` (`null` = unknown).

### Changing the user group mid-session

When a result changes (late attribution moves `ads_profile: 2` users from BASIC
to FULL, `native_check` moves test devices from FULL to BASIC, `setPremium`)
the controller re-reads the current JSON with the new scenario and applies it
in the same session: ad unit IDs, gaps and every `CoreAdSlot` switch to the new
profile; `step` counts and the time of the last fullscreen ads (gaps) are kept.
When a fullscreen flow or the Welcome Back screen is open, the switch happens
right after it closes. A switch reinitializes `CoreAds`, so loaded ads
(including the `native_check` ad) are dropped.

A full-screen native counts `wait_ms` down in the top-right corner from the
moment its first ad is rendered (2500 ms shows 3 for half a second, then 2 and
1): the number sits in the middle and a progress ring around it fills smoothly
over the whole wait. When the ring is full the close button appears in the same
spot; `wait_ms: 0` shows the button
right away, and a failed first load shows it immediately. From the moment the
backdrop opens until the native closes the screen is locked to the ad's
orientation: the orientation the
interstitial before it was loaded in (the SDK shows interstitials that way), or
the current one for a native without interstitial. On close the controller's
`appOrientations` (default `[DeviceOrientation.portraitUp]`) are restored; pass
the app's own list if it rotates, or `null` to leave orientation alone.

An interstitial or App Open ad that reports being shown but does not cover the
app within 5 seconds (a broken mediation adapter: the app stays resumed and no
impression arrives) is given up with `fullscreen_not_covered`, so the flow and
the fullscreen lock are released; the native that would follow it is
skipped and its backdrop removed.

### Inline ads

`CoreAdSlot` chooses the inline widget from `type` and `ad_type`: `banner` uses
`AdsBanner` with an anchored adaptive banner as wide as the slot (width in dp
rounded down, at least 320), as the Android base app does for every AdMob
banner; pass `bannerConfig` to use a fixed size instead. `banner_collapsible`
requests an AdMob collapsible banner of the same adaptive size (only
`ad_ids.banner`, no template); `native_as_banner` and `type: native` use
`AdsNative`; `native_as_banner_collap` uses `AdsCollapsibleNative`, which
collapses into the small layout of the same loaded native. The slot rebuilds
after a successful script update and renders nothing for a disabled placement.
Fullscreen plans belong in `showFullscreenAds`.

For `banner_collapsible` and `native_as_banner_collap`, `collapsible_position`
(default `bottom`) says which edge of the expanded frame the collapsed banner or
small native keeps: `top` or `bottom`. For `banner_collapsible` the slot sends
it to AdMob as the anchor, whatever `bannerConfig.collapsiblePosition` says; for
`native_as_banner_collap` it passes it to `AdsCollapsibleNative`. The app
anchors the slot on that edge of the screen so the ad expands toward the
middle: `ads.resolve(key).collapsiblePosition` is `top` (slot at the top of the
screen), `bottom` (slot at the bottom), or `null` when the placement does not
collapse (the screen's own layout). The `ad_type` can change remotely, so
rebuild on controller changes:

```dart
ListenableBuilder(
  listenable: ads,
  builder: (context, _) {
    final top =
        ads.resolve(AdKeys.bannerHome).collapsiblePosition ==
        AdCollapsiblePosition.top;
    final slot = CoreAdSlot(
      controller: ads,
      placementKey: AdKeys.bannerHome,
      safeAreaTop: top,
      safeAreaBottom: !top,
    );
    return Column(
      children: [if (top) slot, Expanded(child: content), if (!top) slot],
    );
  },
)
```

The expanded part of an AdMob collapsible banner is drawn outside Flutter: on
Android it is a separate window (a `PopupWindow`) above the window that draws
Flutter, on iOS a view the SDK adds to the `UIWindow`. It stays above anything
Flutter draws, and the SDK closes it only when the banner is destroyed or the
user collapses it. So `AdsBanner` destroys a collapsible banner as soon as
Flutter UI covers it, and the app needs no code:

- The banner is covered when its route stops being the top route (the app
  pushes a screen, opens a dialog, a bottom sheet or a menu route, a full-screen
  ad screen of the package opens, or the route starts to pop), or when a hit
  test of the banner strip after each frame finds other Flutter UI on top at all
  three test points (a dialog or sheet shown on the root navigator over a nested
  navigator, an `OverlayEntry`). The hit test must give the same answer for two
  frames in a row.
- When covered, the slot drops its `AdWidget`, keeps an empty box of the same
  size and destroys the ad. When uncovered, it loads a new banner, which
  expands again.
- A banner that finishes loading while covered, or while the app is in the
  background, is attached only after the slot is seen uncovered, so no request
  is wasted on it.
- When another `AdsBanner` with the same placement is mounted and not covered
  (a pushed screen that uses the same placement), the ad moves there instead.
- Leaving the slot's screen (Back) destroys the banner too.
- AdMob interstitial, App Open and rewarded ads open their own Activity or view
  controller and cover the expanded part already.

Limits:

- On Android the expanded part stays for a moment after the covering UI
  opens: the slot needs a frame (two readings for the hit test) to see it is
  covered, then the Next-Gen SDK removes the popup window right after the
  banner is destroyed. Measured on Android 17 and Android 9 emulators: about
  0.1–0.5 s after a dialog, sheet or screen starts opening. On a busy Android
  9 emulator the window stayed up to about 2 s: its visible part was gone
  earlier, but the empty window still took touches until it was removed. On
  iOS the SDK removes the expanded part at once.
- UI that takes no touches (an `IgnorePointer` toast) or covers only part of
  the strip does not count. A banner outside the navigator that opens the route
  (in a `ShellRoute` frame while a sheet opens on the nested navigator) is not
  covered by it: open such routes on the root navigator.
- Each cover costs a new banner request. A `SnackBar` over the strip, a page
  wrapped in `IgnorePointer`, or the package loading screen shown before an
  interstitial also count as covering.

`CoreAdSlot` wraps an enabled inline ad in `SafeArea` with `top: false` and
`bottom: true` by default. Set `safeAreaTop` or `safeAreaBottom` on the slot to
override either inset.

`onStatusChanged` reports the slot's `AdSlotStatus` whenever it changes,
starting with the first one, so a screen can wait for its ad (for example an
Onboarding Next button that waits for the page's native):

- `pending`: ads are not usable yet (the package is initializing, or its
  initialization failed and is waiting to retry), or the slot is waiting for
  its screen to show. This is not "no ad": the slot loads by itself once it
  can.
- `loading`: a load started (first load, retry after a failure, refresh).
- `loaded`: the ad loaded and is being drawn, but may not be on screen yet.
  To wait until a native is on screen, wait for `shown` or `unavailable`.
- `shown`: the native is on screen: it entered the visible area and its
  platform view drew it (Android and iOS report the first draw of the package's
  native layouts; the slot waits at most 2 seconds for it). Banners and
  collapsible natives stop at `loaded`.
- `unavailable`: no ad for now (placement off or missing, Premium, a plan that
  cannot render inline, a failed load, no network, no-fill backoff). A later
  retry reports `loading` again.

The callback runs outside build (after the frame when the change happens
during build), so it may call `setState`. The status already reflects the
network: with no network at all the package sends no request and the slot
reports `unavailable` at once; on Wi-Fi without internet the request still goes
out and the slot stays `loading`, so a screen waiting on it keeps waiting.

The slot takes its default native height from the selected factory. Pass
`nativeHeight` or `collapsedNativeHeight` only when the screen needs an
override.

Native layouts scale with their slot, like `TemplateScale` in the Android base.
Every size in a layout (padding, text, icon, CTA, media, and style values such
as `cta_height_dp`) is the size in a 360-wide slot:

- A wider or narrower slot scales the whole layout by `slotWidth / 360`,
  between 0.7 and 1.5. The ratio never goes beyond the screen's short side, so
  a phone in landscape keeps its portrait size and a tablet gets bigger.
  Fixed-height layouts (Tiny, Small, Card, the collapsed strip) get a slot
  height scaled by the same ratio. Text never goes below 9.
- Full layouts also scale by the screen height (640 is the reference), so the
  CTA stays inside the ad in landscape.
- Layouts with flexible media (`Big*`, `LanguageStart*`, expanded `Collap*`)
  fit the free space, like `AdFitFrame` in the Android base. When the slot has
  a bounded height, for example a native at the bottom of a screen with buttons
  above it
  (`Column(children: [content, buttons, Flexible(child: CoreAdSlot(...))])`):
  1. the media shrinks down to 120, the AdMob minimum
     (`NativeAdTemplate.minHeight`);
  2. then the whole layout shrinks down to 70%;
  3. then the media shrinks again, down to 40.

  Only when the free space is smaller than that
  (`NativeAdTemplate.fitMinHeight`) does the slot keep that height and clip the
  bottom of the ad.
- An expanded collapsible native is never taller than 75% of the screen
  (`AdsCollapsibleNative.maxScreenShare`), and a language/start native never
  taller than 40% (`AdsLanguageStartNative.maxScreenShare`). The layout shrinks
  to fit.
- In a plain `Column` or a scroll view the slot is not bounded and keeps the
  template height.
- The media keeps its aspect ratio inside its box and is never taller than the
  box.
- The loading shimmer scales by the same ratio, so the shimmer and the ad line
  up.

Outside `CoreAdSlot`, pass the slot width to
`NativeAdTemplate.heightForScreen(..., slotWidth: width)` or use
`NativeAdTemplate.slotHeight(screen: ..., slotWidth: ...)`, so a fixed-height
layout gets the scaled height.

The slot uses a `LayoutBuilder`, so do not place it inside `IntrinsicHeight`.

Native loading uses a template-shaped shimmer: compact icon and CTA
for Tiny, icon and text for Small, media and CTA for Big, a full-height media
area for Full, and separate expanded/compact shapes for Collap. A media layout
given a short slot (a Big native in landscape) drops the media instead of
overflowing: below 160 it uses the Small shape, below 120 the Tiny one.

`refresh_ms` (banner placements) reloads the ad that many milliseconds after
it loads (`banner`, `banner_collapsible`) or after the native shows
(`native_as_banner`, `native_as_banner_collap`). It only reloads while the
slot's screen shows: the app is resumed, its route is on top and it is not in a
hidden tab. A banner or a collapsed native that comes due while its screen is
hidden (another screen, a dialog or a full-screen ad on top, the app in the
background) reloads as soon as the screen shows again, so no request goes out
for an ad nobody sees; a native slot that was hidden counts its interval again
from when it shows. A refreshed
collapsible ad starts expanded again, even if the user collapsed the previous
one: `banner_collapsible` requests a new AdMob collapsible banner, and
`native_as_banner_collap` (cycle counted from when the expanded native shows)
loads a new native and expands. Google
[recommends ads persist for at least 60 seconds](https://support.google.com/admob/answer/2936217?hl=en)
and AdMob requires at least 30 seconds.

### Updating the script

The package bundles no default config. Without `initialScript` the controller
starts with `AdScript.empty()`: no placements, so no ads, until the app
applies a JSON. `initialize()` still sets up consent and the SDK.
`applyRemoteJson` picks the scenario from the JSON's `ads_profile` and the
current user group; before the first config, user group results are only
stored. Pass `initialScript` only
for a config the app keeps itself, for example the last Remote Config value it
saved.

`applyRemoteJson` parses a new script and, after initialization, reinitializes
`CoreAds` with its new ID map before notifying slots. Reinitializing keeps the
loaded ads (and loads in flight) of placements whose ad unit IDs (and native
template / style) did not change; ads of placements that were turned off or
changed IDs are dropped. Call it at a safe point when no ad is on screen. The app should dispose the controller and `CoreAds` at
its chosen lifetime boundary. `AdScriptStore` is available for manual
integration.

With `useTestIds: true` the parser ignores `ad_ids` and asks
`resolveAdUnitIds(placementName, adType)` for every unit, which is how the
example uses Google test IDs.

## Public API

```dart
CoreAds.initialize(config);
CoreAds.addConsentListener((event) {});
CoreAds.removeConsentListener(listener);
CoreAds.load(placement);
CoreAds.loadBackoffRemaining(placement); // wait left after a no fill
CoreAds.canShow(placement);
CoreAds.updateFullscreenCooldown(cooldown);
CoreAds.banner(placement);
CoreAds.nativeAd(placement);
CoreAds.showInterstitial(placement);
CoreAds.showInterstitial(placement, ignoreCooldown: true);
CoreAds.interstitialLoadedInLandscape(placement);
CoreAds.showRewarded(placement: placement, onRewardEarned: () {});
CoreAds.showRewardedInterstitial(placement: placement, onRewardEarned: () {});
CoreAds.showAppOpen(placement);
CoreAds.handleAppResume(placement);
CoreAds.clear(placement);
CoreAds.clearType(type);
CoreAds.dispose();
CoreAds.debugNetworkSimulation = AdsNetworkSimulation.offline; // debug only
```

## Banner

Use `AdsBanner` for widget-rendered banner ads:

```dart
const AdsBanner(
  placement: AppAdPlacements.homeBanner,
  config: BannerAdConfig.banner(),
);
```

Supported sizes:

- `BannerAdConfig.banner()`
- `BannerAdConfig.largeBanner()`
- `BannerAdConfig.mediumRectangle()`
- `BannerAdConfig.fullBanner()`
- `BannerAdConfig.leaderboard()`
- `BannerAdConfig.anchoredAdaptive()`

Adaptive banner width is resolved from the widget layout. The height is the
standard anchored adaptive size (`AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize`,
the size the Android base app uses, about 50 to 90 dp on phones). As in the base
app, the width in dp is rounded down and never goes below 320, and the slot
reserves 60 dp (the base shimmer height) while the ad loads. core_ads does not
use the large anchored size: since `google_mobile_ads` 9.2.0 it makes the banner
about twice as tall.

```dart
const AdsBanner(
  placement: AppAdPlacements.homeBanner,
  config: BannerAdConfig.anchoredAdaptive(),
);
```

Retry and local callbacks:

```dart
AdsBanner(
  placement: AppAdPlacements.homeBanner,
  showRetryButton: true,
  onLoaded: () {},
  onFailed: (failure) {},
  // AdMob console auto refresh of the banner on screen (iOS only, see below).
  onRefreshed: () {},
  onRefreshFailed: (failure) {},
  errorBuilder: (context, retry) {
    return TextButton(
      onPressed: retry,
      child: const Text('Retry ad'),
    );
  },
);
```

`AdUnitIds({...})` still accepts the simple `Map<AdPlacement, String>` form.
Use `AdUnitIds.typed({...})` when a placement needs `AdUnitId.waterfall([...])`.
Waterfall IDs are loaded in order. The package tries the next ID only when the
previous ID fails to load, and reports load failure only after every ID fails.

By default, `AdsBanner` keeps its ad cached after the widget is disposed. Set
`clearOnDispose: true` to clear it; with a placement used by several mounted
widgets, the ad is cleared only when the last of them is disposed. A collapsible
banner (`banner_collapsible`, or a `config` with `collapsible`) is always
cleared that way, and also when Flutter UI covers it (see above): on Android
the SDK closes the expanded part only when the banner is destroyed, so a cached
one would stay on top of the previous screen after Back.

A placement has one cached ad, and the Google Mobile Ads SDK can attach an ad
to only one `AdWidget`. When two mounted widgets use the same placement
(screens stacked in the navigator, tabs, a dialog), the one on the current
route that is not hidden (by `TickerMode`, an `IndexedStack` tab that is not
selected, `Visibility`, or a kept-alive `PageView`/`TabBarView` page scrolled
off screen) shows the ad and the other keeps an empty box of
the same size; popping back returns the ad without a new request. A route
being popped gives the ad back as soon as its pop animation starts. The old
`AdWidget` must leave the tree before the new one mounts, so during a
transition the ad box is briefly empty before the ad shows on the incoming
screen: about 50 ms on an iOS simulator, about 120-160 ms on an Android emulator
(release build, host GPU), where ~110 ms is Android attaching the ad's platform
view, which also happens when a screen shows a cached ad without any sharing.

If several banners must show ads at the same time (for example a list), use
multiple placements. Those placements can share the same ad unit ID:

```dart
AdUnitIds({
  AppAdPlacements.homeBanner: 'ca-app-pub-xxx/banner',
  AppAdPlacements.detailBanner: 'ca-app-pub-xxx/banner',
});
```

This avoids reusing one `BannerAd` object in multiple `AdWidget`s.

## Native

Native ads require a platform factory. The `nativeFactoryId` in `AdPlacement`
must match the factory registered on Android and iOS.
The package supplies the Tiny, Small, Big, Full, and Collap factory families,
plus `Card1`, on Android and iOS. Apps may still register their own factory IDs
(on Android with the Next-Gen classes, see
[Android: Next-Gen SDK only](#android-next-gen-sdk-only)).
`AdsNative` and `AdsCollapsibleNative` show the matching `NativeAdShimmer` while
loading unless the app supplies a custom loading widget. After the ad loads, the
loading widget stays over it until the platform view has drawn the native (at
most 2 seconds), so the slot never shows an empty box between the two.

The package templates put the AdChoices icon at the top left, as the Android
base does, because the top-right corner belongs to the close / Next / collapse
buttons that the Flutter widgets draw over the ad. Neither side flips in RTL
languages. The one exception is the expanded Collap1 on iOS: its close button is
at the top left, so the icon is at the top right. On rounded cards the icon sits
past the rounded corner, on the straight part of the top edge, in line with the
card content.

Each template places its own `AdChoicesView` (the Next-Gen path of
`google_mobile_ads` ignores `NativeAdOptions.adChoicesPlacement`), but the SDK
draws into it only when the ad allows it, and most real ads do not. For those the
SDK draws the icon itself in the top-right corner, and the package moves it onto
the template's cell. This depends on the SDK's view structure (Android Next-Gen
1.7.0, iOS 13.13.0): after every SDK upgrade, check the icon again with a real
ad. If the structure changes, the icon goes back to the top-right corner.

Templates whose first element is not media get at least 16 dp of top padding;
fixed-height templates (such as Small) take it from the bottom padding so the
slot height does not change. Tiny1 and the collapsed strips with a text button
keep the icon in its own cell next to the button. Test ads do not draw the icon,
so it only shows with real ads. App-registered factories should place their
`AdChoicesView` the same way; the package does not move the SDK's own icon in
them.

1. Configure native in Dart:

```dart
class AppAdPlacements {
  static const articleNative = AdPlacement(
    key: 'article_native',
    type: AdType.native,
    nativeFactoryId: 'Small1',
  );
}

AdsConfig(
  adUnitIds: AdUnitIds({
    AppAdPlacements.articleNative: 'ca-app-pub-xxx/native',
  }),
);
```

2. Register the factory on Android:

```kotlin
CoreAdsNativeFactories.register(flutterEngine, this)
```

Android factory IDs follow the [WaveZ native ad design](https://www.figma.com/design/bMsTcAN9Uk50hlbcdW3LIA/Untitled?node-id=183-78):

| Layout | Factory IDs | Flutter default height |
| --- | --- | --- |
| Tiny | `Tiny1`, `Tiny2` | 80dp, 74dp |
| Small | `Small1`–`Small5` | 136dp, 138dp, 136dp, 130dp, 130dp |
| Big | `Big1`–`Big6`; `Big7`–`Big8`; `Big9` | 36%; 33%; 30% of screen height |
| Full | `Full1`–`Full5` | Fill the host height |
| Collapsible | `Collap1Expanded`/`Collapsed`; `Collap2Expanded`/`Collapsed`; `Collap3Expanded`/`Collapsed` | 36%/Tiny1; 40%/Tiny2; 33%/Tiny1 |
| Card | `Card1` | 240dp |

The public `NativeAdType` enum keeps each factory ID and its Flutter height
rule in one place. For example, `NativeAdType.big4.factoryId` is `Big4`, and
`NativeAdType.big4.resolveHeight(screenHeight)` returns 36% on Android and
39% on iOS. `CoreAdSlot` and `NativeAdTemplate.heightForScreen` select the
current platform automatically.
`CoreAdSlot` uses `MediaQuery.sizeOf(context).height` for this calculation.
Full-screen types return `null`; their host provides the available height.

`Small5` ([Figma](https://www.figma.com/design/bMsTcAN9Uk50hlbcdW3LIA/Untitled?node-id=285-1347)) uses the same elements as `Small3` with the 96dp icon on the right: title and two body lines, then the CTA 8dp below them. The CTA is 40dp high, keeps the Small3 text style and hugs its label with 16dp side padding. The Flutter slot is 130dp, the same as `Small4`; the content is 128dp and the extra space stays at the bottom. iOS has no Small5 design yet and temporarily uses the Android layout (130pt). For collapsible and full-screen layouts, the Flutter widget owns the close or next navigation action. The Android factory renders the ad content; apps should supply an appropriately sized host for each layout.

3. Register the factory on iOS:

```swift
extension CoreAdsNativeFactory: FLTNativeAdFactory {}
for id in CoreAdsNativeFactories.ids {
  FLTGoogleMobileAdsPlugin.registerNativeAdFactory(
    registry,
    factoryId: id,
    nativeAdFactory: CoreAdsNativeFactory(template: id)
  )
}
```

iOS provides the same factory IDs, including `Card1`. At the Figma reference
widths, the iPhone/iPad heights are:

| Layout | Flutter height on iOS | Figma iPhone reference (390pt wide) | Figma iPad reference (834pt wide) |
| --- | --- | --- | --- |
| Small1–5 | Fixed height from the factory metadata | 138, 146, 146, 130, 130pt | 138, 166, 166, 130, 130pt |
| Big1–2, Collap1Expanded | 42% of screen height | 356pt | 356pt |
| Big3–4 | 39% of screen height | 328pt | 328pt |
| Big5 | 36% of screen height | 300pt | 300pt |
| Collap2Expanded | 40% of screen height | — | — |
| Full1–3 | Host height | 844pt | 1194pt |
| Card1 | 27% of screen height | 230pt at 280pt width | 230pt at 360pt width |

`Card2` also has the 27% iOS height rule in Flutter metadata. Its native
factory is not registered yet.
On iOS, the legacy `Big6`–`Big9` and `Collap3Expanded` IDs inherit the height
of the layouts they map to (`Big2`–`Big5` and `Collap2Expanded`).
Outside `CoreAdSlot`, pass `slotWidth` to `heightForScreen` (the slot supplies
it automatically): an iPad slot then scales the layout by its width instead of
using the iPad heights above. Without `slotWidth`, `screenWidth` still selects
the iPad heights.
In a slot narrower than 360pt, the square image of `Small2`, `Small3` and
`Card1` stays 120 × 120pt (the AdMob minimum for video media) while the rest of
the layout scales down, so these slots are taller than the plain ratio: the
part that does not shrink is `NativeAdType.iosUnscaledHeight` (Small2 136 with
the AdChoices top inset, Small3 and Card1 120). A 346pt slot is 146, 145 and
236pt high.

The iOS registry also accepts the Android-only IDs so a shared placement can
resolve on both platforms. `Big6`–`Big9` map to
`Big2`–`Big5`; `Full4`/`Full5` map to `Full2`/`Full3`; and the third collapsible
pair maps to the second iOS collapsible style. Flutter owns the close, collapse,
and next navigation controls.

4. Render native ad:

```dart
const AdsNative(
  placement: AppAdPlacements.articleNative,
  height: 140,
  loading: AdsLoadingWidget(height: 140),
);
```

Retry and local callbacks:

```dart
AdsNative(
  placement: AppAdPlacements.articleNative,
  showRetryButton: true,
  onLoaded: () {},
  onFailed: (failure) {},
);
```

By default `AdsNative` follows impressions, like `NativeAds.release` of the
Android base: when the screen holding it closes, an ad that already got an
impression is cleared (the next visit loads a new one), and an ad that never
got one (the user left before it showed) stays cached for next time, its
expiry still counted from when it loaded. A widget removed while its screen
stays open (scrolled out of a list, a tab switch) keeps the ad until that
screen closes. A returned ad can also be taken by another native placement
with the same ad unit ID chain. `AdsFullScreenNative` and the default Welcome
Back screen follow the same rule. Set `clearOnDispose: true` when the widget should always clear
its cached ad when it is disposed.

Native widgets follow the same rule as banners: stacked screens and tabs
share a placement's ad automatically, while natives that must show ads at the
same time need separate placements (they can share one native ad unit ID).

### Collapsible Native

For a `native_as_banner_collap` placement without `template`, `CoreAdSlot`
uses `Collap1Expanded` and changes to its paired `Collap1Collapsed` layout on
collapse. An explicit `template` overrides the expanded factory. The app can
control re-expansion:

When using `AdsCollapsibleNative` directly, omit both `bannerPlacement` and
`collapsedNativePlacement` to keep the same loaded native ad. The widget changes
its native layout to the matching `Collap*Collapsed` factory (or `Small1`) in
place, without another ad request. Passing a separate collapsed placement loads
that placement's ad instead.

```dart
CoreAdSlot(
  controller: ads,
  placementKey: AdKeys.bannerHome,
  expanded: isNativeExpanded,
  onCollapsed: () {
    setState(() {
      isNativeExpanded = false;
    });
  },
);
```

The collapse button can pass a tap through to the native ad instead of
collapsing it. The file `version` picks how:

- Version 1, `open_ad_on_clicks`: a list of positive, one-based tap numbers.
  For example, `[2, 4]` lets the second and fourth collapse-button taps pass
  through. Other taps collapse it. The counter lives for the widget state's
  lifetime and resets when the widget is disposed or the native placement
  changes.
- Version 2, like the Android base: before tap `open_ad_click_from` the button
  only collapses. From that tap on, each tap opens the ad with a chance of
  `open_ad_percent` %, and every miss adds `open_ad_percent_step` points (up to
  100). Opening the ad in any way (the button, the card, the CTA) starts the
  count over. The counter is per placement key and lasts for the app session,
  so every screen showing `banner_home` shares it. Missing
  `open_ad_click_from` or `open_ad_percent` turns it off.

Widgets used directly take the same rule as
`AdsCollapsibleNative(openAd: CollapseOpenAdPolicy(...))`. A tap reaching the
ad can create
[accidental-click risk](https://support.google.com/admob/answer/3342054?hl=en);
review the UI and account policy before release.

A normal native placement such as `native_result` with `template: "Small1"`
does not acquire a collapse button merely because an `open_ad_*` key is set.

If the app wants to expand the native ad again after navigation, listen for the
route pop in the parent widget and set `isNativeExpanded = true`.

## Fullscreen Ads

Preload before showing:

```dart
await CoreAds.load(AppAdPlacements.levelCompleteInterstitial);
await CoreAds.load(AppAdPlacements.doubleReward);
```

Show fullscreen ads:

```dart
await CoreAds.showInterstitial(
  AppAdPlacements.levelCompleteInterstitial,
);

await CoreAds.showRewarded(
  placement: AppAdPlacements.doubleReward,
  onRewardEarned: () {
    // Grant reward here.
  },
);

await CoreAds.showRewardedInterstitial(
  placement: AppAdPlacements.levelBonusRewardedInterstitial,
  onRewardEarned: () {
    // Grant bonus reward here.
  },
);
```

With the Remote Config ad script, prefer `showRewardAds` (see Rewarded ads):
it loads on tap and shows a loading screen. The calls above show only an ad
that is already loaded.

Fullscreen ads share a global lock, so interstitial, rewarded, rewarded
interstitial, and app open ads cannot show on top of each other.

A loaded ad that is not used in time expires: 1 hour for native,
interstitial, rewarded and rewarded interstitial ads, 60 minutes for app open
ads. An expired ad reads as `idle` / not showable and the next `load` releases
it and requests a fresh one. A native ad stops expiring once a widget renders
it, so an ad on screen is never dropped. See
[Ads Load And Cache](ADS_LOAD_AND_CACHE.md).

By default, each fullscreen placement preloads again in the background after a
successful show. The show future returns the show result and does not wait for
that next preload. Disable this on the placement when the app wants to decide
the next preload moment manually:

```dart
static const levelCompleteInterstitial = AdPlacement(
  key: 'level_complete_interstitial',
  type: AdType.interstitial,
  preloadAfterShow: false,
);
```

Default fullscreen cooldowns are 7 seconds:

- interstitial to interstitial
- app open to app open
- interstitial to app open

Override when initializing:

```dart
FullscreenAdCooldownConfig(
  interstitialInterval: Duration(seconds: 7),
  appOpenInterval: Duration(seconds: 7),
  interstitialAppOpenInterval: Duration(seconds: 7),
);
```

Update after initialization when the app needs to change the fullscreen gap at
runtime:

```dart
CoreAds.updateFullscreenCooldown(
  const FullscreenAdCooldownConfig(
    interstitialInterval: Duration(seconds: 3),
    appOpenInterval: Duration(seconds: 10),
    interstitialAppOpenInterval: Duration(seconds: 10),
  ),
);
```

## App Open

Manual flow:

```dart
await CoreAds.load(AppAdPlacements.appOpen);
await CoreAds.showAppOpen(AppAdPlacements.appOpen);
```

Lifecycle helper:

```dart
final adsLifecycleObserver = AdsAppLifecycleObserver(
  appOpenPlacement: AppAdPlacements.appOpen,
);

adsLifecycleObserver.attach();
adsLifecycleObserver.detach();
```

Manual resume handling:

```dart
await CoreAds.handleAppResume(AppAdPlacements.appOpen);
```

## Offline

The package reads the network state at two levels, like the base Android app.
Android reports both levels itself. iOS does not tell apps whether a network
actually reaches the internet, so on iOS the package checks it with one small
request (see below):

| Level | Android | iOS | False when | Used for |
|---|---|---|---|---|
| has internet | default network has `NET_CAPABILITY_INTERNET` | `NWPath` satisfied (`connectivity_plus`) | airplane mode, Wi-Fi and data off | sending an ad request |
| online | that network is `NET_CAPABILITY_VALIDATED` | `http://captive.apple.com/hotspot-detect.html` answers "Success" within 1 second | also Wi-Fi with no internet, captive portal | waiting for an ad, refreshing a slot |

A state that cannot be read (missing permission, odd device) counts as online.
The package declares `ACCESS_NETWORK_STATE` on Android.

The iOS check (`AdsIosNetworkSource`) is a GET to Apple's captive check
address, the one iOS itself uses, with a 1 second limit covering DNS, connect
and the answer. A failed connection, a redirect or any other page (a Wi-Fi
login page) means not online at once. A timeout while online is checked once
more right away and only two timeouts in a row mean not online: the first check
at app start can pass 1 second while the app is busy and DNS is cold, and must
not cost Splash its ad. An error that is not a network error counts as online.
It runs:

- when the app starts listening and whenever the network path changes (Wi-Fi
  or cellular on / off, another Wi-Fi);
- after a failed check, again after 2, 4, 8, 16 and 30 seconds, then every 30
  seconds, until one passes or the path changes (logging in to a Wi-Fi does not
  change the path). Retries stop while the app is in the background;
- when the app returns to the foreground if the last check failed or the last
  passing check is older than 30 seconds.

While a check runs the previous value stays: online when the app starts (so
Splash does not drop its ad before the first answer), not online right after
the network comes back. With debug logs on, each result is logged as
`network check: ...`, and every change of the network state (both platforms)
as `network: AdsNetworkStatus(...)`.

- **No request without a network:** every load (banner, native, interstitial,
  rewarded, rewarded interstitial, app open, preload after show) fails at once
  with `offline` and the SDK is not called. A device whose internet works but
  is not validated by the OS still loads ads. An ad already loaded still shows.
- **No waiting without internet:** `showFullscreenAds`, `showSplashAds`,
  `showOnboardingAds` and the resume flow do not open the `loading` screen
  while the network is not online, and stop waiting as soon as it goes
  offline; the result is `offline`. `showRewardAds` is the exception: the
  user asked for the ad, so its loading screen opens anyway and shows
  "Couldn't load ad" with Try again (see Rewarded ads). The load itself goes
  on when the device has a network, so a late ad is kept for the next call.
- **Resume:** returning to the app with no ad already loaded opens neither the
  App Open loading screen nor Welcome Back while the network is not online. If
  the device still has a network, the resume ads load in the background for
  the next return. The default Welcome Back does not wait 3 seconds for its
  ads while not online.
- **Banner and native slots:** when `refresh_ms` comes due while not online,
  the slot keeps the ad it shows and tries again after `refresh_ms` (this also
  applies to a collapsed native and a full-screen native). A slot left empty by
  a failed load reloads as soon as the network is online again, without
  waiting for `refresh_ms`. `CoreAds.clear` called by the app still clears.

Debug builds can simulate the network without touching the device, like
`ad_sim` of the base Android app:

```dart
CoreAds.debugNetworkSimulation = AdsNetworkSimulation.offline;    // airplane mode
CoreAds.debugNetworkSimulation = AdsNetworkSimulation.noInternet; // Wi-Fi, no internet: loads hang 20 s, then fail
CoreAds.debugNetworkSimulation = AdsNetworkSimulation.off;        // real network
```

Release builds ignore it. The example app has these switches on its overview
screen.

## Backoff After No Fill

Like `LoadBackoff` of the base Android app, a placement whose whole ID chain
returned no ad waits before it requests again, so reopening a screen, a
preload or a slot reload does not send the whole chain again at once. Each
retry is a few more unmatched requests and drags the match rate down when fill
is low.

- **Waits:** 30, 60, 120, then 300 seconds for each failure in a row (the last
  one repeats); a loaded ad resets it. Counted on a monotonic clock, so
  changing the device time has no effect.
- **What counts:** a waterfall that ends with `no_fill`, `invalid_request` or
  `internal_error`. `offline`, `network_error`, time-outs and cancelled loads
  do not count, so a slot still reloads as soon as the network is back. A
  wrong ad unit ID is not backed off either: on Android the Next-Gen SDK
  reports it as `network_error` (the server answers HTTP 400 / 403) within a
  second. Catch it in QA: with debug logs on, `code=network_error` right after
  `START LOAD` while the network is fine.
- **While waiting:** every load of that chain fails at once with
  `backing_off` and the SDK is not called. Flows that wait for that ad
  (`showFullscreenAds`, `showOnboardingAds`, `showSplashAds`, resume) do not
  open the `loading` screen or the native backdrop for it; an interstitial
  that is ready still shows and the native after it is skipped. Resume opens
  nothing when every resume ad is waiting and none is loaded.
- **Shared:** placements with the same ad type and the same IDs share one
  wait. The waits survive `CoreAds.initialize` with a new script; chains that
  are no longer configured are dropped. `CoreAds.dispose` drops them all.
- **Rewarded and rewarded interstitial never wait:** the user asked for them.
- **Banner and native slots:** after a failed load a slot with `refresh_ms`
  retries after `refresh_ms` or the wait left, whichever is longer. When
  `refresh_ms` comes due while the chain is waiting, the slot keeps the ad it
  shows and tries again when the wait ends.
- `CoreAds.loadBackoffRemaining(placement)` returns the wait left
  (`Duration.zero` means it can load now).

SDK error codes differ by platform (no fill is 3 on Android and 1 on iOS); the
package maps both to the same `AdFailure.code`. Before 1.0.1 an iOS no fill was
reported as `invalid_request`.

## Request Configuration

`AdsConfig.request` is applied with `MobileAds.updateRequestConfiguration`
before any ad is requested:

```dart
AdsRequestConfig(
  testDeviceIds: ['TEST_DEVICE_ID'],
  maxAdContentRating: AdsMaxAdContentRating.t,
  ageRestrictedTreatment: AdsAgeRestrictedTreatment.child,
);
```

`ageRestrictedTreatment` (`unspecified`, `teen`, `child`) replaces
`tagForChildDirectedTreatment` and `tagForUnderAgeOfConsent`, which
`google_mobile_ads` deprecated in 9.1.0. core_ads sends only
`ageRestrictedTreatment` to the SDK. Code that still sets the old flags keeps
working, mapped as in Google's migration table: `true` becomes `child`, `false`
becomes `unspecified`. When several are set, the strictest wins (`child`, then
`teen`, then `unspecified`), as Google does when both settings reach the SDK.
Leave all of them unset to send nothing. Consult legal counsel to pick the
treatment. `AdsConsentConfig.tagForUnderAgeOfConsent` is a separate UMP setting
for the consent form and is unchanged.

## Consent And ATT

Google UMP runs during initialization when consent is enabled. Ads are requested
only when UMP reports that ads can be requested.

When the consent update fails and no earlier consent is stored (typically a
fresh install with a flaky network), or the SDK fails to initialize,
`AdScenarioController.initialize()` returns the failure so Splash can go on
without ads, then retries on its own: after 2, 4 and 8 seconds, then each time
the device gets a new network connection (via `connectivity_plus`). A retry
that comes due while the app is in the background waits for the app to come
back. Once a retry succeeds, `isInitialized` turns true and each `CoreAdSlot`
that was built before that loads its ad as soon as its screen is showing:
right away on the current screen, and on return for a route lower in the
stack or a hidden `IndexedStack` tab. The consent form still shows when UMP
requires it; a user who answered the form (including a refusal) is not asked
again. Turn this off with `AdsConfig(retryInitOnNetworkRestore: false)`. Apps
that call `CoreAds.initialize` directly handle retries themselves.

For consent testing:

```dart
AdsConsentConfig(
  debugGeography: AdsConsentDebugGeography.eea,
  testDeviceIds: ['TEST_DEVICE_ID'],
  resetOnInitialize: true,
);
```

`resetOnInitialize` should only be used while testing consent flows. It resets
consent on every initialization, including the re-initialization that a user
group switch and `applyRemoteJson` run mid-session, so
the form shows again each time. Without it, those re-initializations ask UMP
again but show the form only when UMP requires it.

To reopen the form later (AdMob requires an entry point when the GDPR message
applies), check `CoreAds.isPrivacyOptionsRequired()` and call
`CoreAds.showPrivacyOptionsForm()`, for example from a "Privacy options" item in
Settings.

On iOS, ATT is requested after UMP consent allows ads. The host app must add
`NSUserTrackingUsageDescription` to `ios/Runner/Info.plist`:

```xml
<key>NSUserTrackingUsageDescription</key>
<string>This identifier will be used to deliver personalized ads to you.</string>
```

If another native permission dialog appears during first launch, adjust:

```dart
AdsConsentConfig(
  trackingAuthorizationDelay: Duration(milliseconds: 500),
);
```

## Callbacks

```dart
AdsConfig(
  environment: AdsEnvironment.production,
  adUnitIds: AdUnitIds({}),
  callbacks: AdsCallbacks(
    onLoaded: (event) {},
    onFailed: (event) {},
    onShown: (event) {},
    onDismissed: (event) {},
    onClicked: (event) {},
    onImpression: (event) {},
    onPaid: (event) {},
    onRewardEarned: (event) {},
  ),
);
```

When a banner ad unit has auto refresh turned on in the AdMob console, the SDK
reloads the banner on screen by itself. `onLoaded` / `onFailed` then fire with
`event.isRefresh == true`. A failed refresh keeps the current banner on screen
(it is not disposed) and the SDK retries on the next cycle; the placement stays
`ready`, and `CoreAds.bannerRefreshFailure(placement)` holds the failure until
the next successful refresh. Only iOS reports refreshes: the Next-Gen Android
build of `google_mobile_ads` 9.3.0 does not forward them to Dart. Prefer turning
auto refresh off and using `AdsBanner.refreshRate`, like the Android base.

Use `onPaid` for ad revenue analytics such as Adjust. `AdsPaidEvent` includes
`revenue` (converted from micros), `valueMicros`, `currencyCode`, `precision`,
`adUnitId`, `placement`, `type`, `network`, and available mediation metadata:
`responseId`, `mediationAdapterClassName`, `adSourceName`, `adSourceId`,
`adSourceInstanceName`, `adSourceInstanceId`. Grant rewards inside the
`showRewarded` or `showRewardedInterstitial` `onRewardEarned` callback.

Banner ads can refresh automatically by the SDK, so banner `onLoaded` can be
called again even when the app does not call `load` again.

## Failure Codes

Every operation returns `AdResult<void>`. Important failure codes:

- `not_ready`: no ad is ready to show, or ads were not initialized yet.
- `missing_ad_unit_id`: no ad unit ID is configured for the placement.
- `invalid_banner_size`: adaptive banner size could not be resolved.
- `missing_native_factory_id`: native placement has no `nativeFactoryId`.
- `missing_native_ad_factory`: platform native factory was not registered.
- `test_ad_unit_in_production`: production config contains Google sample ad
  unit IDs.
- `invalid_request`: the Google SDK rejected the ad request.
- `network_error`: network failed while loading/showing an ad.
- `offline`: the device has no network, so no request was sent; or a wait
  stopped because the network cannot reach the internet (see Offline). Not a
  no fill: the next load after the network is back goes out at once.
- `no_fill`: the ad network returned no fill.
- `backing_off`: the placement's ID chain returned no ad a moment ago and is
  waiting (see Backoff After No Fill); no request was sent.
- `load_cancelled`: the load stopped counting because the placement was
  cleared, disposed, turned off by a new config or loaded again; an ad that
  arrives afterwards is destroyed. It is reported through `onFailed` like
  other load failures, so skip it when counting load errors.
- `expired`: the loaded ad was kept past its expiry (app open 60 minutes;
  interstitial, rewarded and rewarded interstitial 1 hour) and was released.
- `fullscreen_not_covered`: an interstitial or App Open ad was shown but did
  not cover the app within 5 seconds (broken adapter); the ad was released.
- `unknown`: an unexpected SDK or platform error occurred.

## Clear And Dispose

Clear one placement:

```dart
await CoreAds.clear(AppAdPlacements.levelCompleteInterstitial);
```

Clear all cached ads for a type:

```dart
await CoreAds.clearType(AdType.interstitial);
```

Dispose all resources:

```dart
await CoreAds.dispose();
```

When `CoreAds.clear(placement)` or `CoreAds.clearType(type)` is called, visible
`AdsBanner` and `AdsNative` widgets for the cleared placement/type reload
automatically.

## Design Notes

- Public app code should not import Google Mobile Ads directly.
- The package uses `AdPlacement` instead of raw strings for app-defined slots.
- Managers own ad lifecycle per placement.
- Widget-rendered ads (`banner`, `native`) should not share one placement when
  multiple widgets can exist at the same time.
- Fullscreen ads (`interstitial`, `rewarded`, `rewardedInterstitial`,
  `appOpen`) are cached by placement.
- Reward callbacks are only emitted from SDK reward callbacks.

## Production Checklist

Before releasing:

- Use `AdsEnvironment.production`.
- Replace all Google sample ad unit IDs. `ca-app-pub-3940256099942544/...`
  fails initialization in production mode.
- Disable `resetOnInitialize` for consent.
- Add `NSUserTrackingUsageDescription` on iOS when ATT is enabled.
- Register every native ad factory used by `AdPlacement.nativeFactoryId` on both
  Android and iOS.
- Build Android with `USE_NEXT_GEN_SDK=true` (see
  [Android: Next-Gen SDK only](#android-next-gen-sdk-only)); the release build
  must use the Next-Gen SDK and Next-Gen mediation adapters.
- Keep `enableDebugLogs` off unless you intentionally want package logs.

# core_ads example

The example follows an app-style flow:

1. `lib/pages/scripted_ads_flow_page.dart` creates and disposes one
   `DemoAdsController` for the app session.
2. `lib/ads/scripted_demo_ads.dart` loads config v2 and maps symbolic
   names to test ad unit IDs. Replace this loader and mapping for production.
   `lib/ads/demo_ad_keys.dart` declares the logical placement keys used by
   the screens.
3. `lib/ads/demo_ads_controller.dart` initializes `CoreAds`, applies updated
   JSON, runs fullscreen and reward scenarios, and records ad events.
4. Each screen in `lib/pages/scripted/` is an independent Navigator route.
   Its file declares the placements rendered on that screen and decides when
   to call `ads.showFullscreenAds` or navigate. `demo_screen_widgets.dart` contains
   only reusable page chrome, inline ad, and action widgets.

After initialization, app code can call
`controller.ads.preloadNative(DemoAdKeys.nativeLanguage)` for native only or
`controller.ads.preloadScenario(DemoAdKeys.interHome)` for every enabled step.
Both skip disabled placements. Use `showFullscreenAds` for the fullscreen flow.

The example launches with `demoAdConfigJson` in
`lib/ads/demo_ad_config.dart` (config v2). Edit that string and hot restart
the app to test a new config. The Overview screen shows `ads_profile`, the
scenario the package picked and what it detected (`unknown` / `true` /
`false`). **Marketing user** simulates an Adjust attribution and **Test ad
device** a `native_check` headline; **Premium** disables every placement. The
**Luồng nhận diện user** card lists, in ms from app start, each step of the
user-group detection: what the app calls (`[app]`) and what the package reads
or decides (`[pkg]`, copied from its debug log). Run
with `--dart-define=DEMO_ADS_PROFILE=3` to let `native_check` run for real (an
emulator gets Google's sample ads, so it becomes a test device and switches to
`basic`). Run with `--dart-define=DEMO_CUSTOM_UI=true` to set `custom_ui: true`
on `on_resume`: returning to the app in `full` then opens the app's own Welcome
Back screen (`DemoWelcomeBackScreen`, Continue shows the ads) instead of the
package's default one.
The example always resolves ad unit names to Google's test IDs, even when the
export contains production-style IDs.

Settings shows `native_setting` with the `setting_card_amber` custom template in both FULL
and BASIC. Its `base: Big2` uses the existing Big2 layout and
`cta_bg: #FFC107` changes the native CTA background on both platforms. Other
template fields remain at their Big2 values. The `Big5` entry in `ad_templates`
also overrides the built-in Big5 CTA color wherever a placement selects Big5.

Open **Config v2 cases** from Overview and turn on **Marketing user** to test
the additional FULL placements. The fullscreen actions cover splash AOA,
splash interstitial, and interstitial as fullscreen native. The inline picker
covers banner, collapsible banner, native banner, native collapse, and a
disabled placement. The Reward section tests `reward_*` and
`reward_inter_*` keys with Google's test ad units. Existing Splash, Language,
Intro, Home, and Settings routes
cover the remaining formats and page-based native placements. Only
`ads_splash`, `inter_language`, and `inter_onboarding` bypass the FULL
interstitial gap.

The package detects the user group itself (Install Referrer, Adjust
attribution, `native_check`); the app only reports Premium and forwards Adjust
attribution. `lib/ads/demo_adjust.dart` shows the Adjust part: run with
`--dart-define=ADJUST_APP_TOKEN=<token>` and `main()` starts Adjust first
(sandbox in debug), keeps the latest attribution `network` and hands it to
`ads.onAdjustAttribution` once the controller exists. Without a
token Adjust is not started and only the Install Referrer counts. The
controller waits for the user source (`awaitAudience`, at most 2 s on a first
install) before its first initialization, like a Splash screen would.

`pagesJson` is a separate Remote Config value. For example:
`{"native_language":2,"native_get_start":1,"native_onboarding":[2,4],"native_full_onboarding":[2]}`.
If omitted, the sample JSON's top-level `pages` object is used. In v2,
`enable` in Remote Config is a boolean. The key prefix determines the ad group,
`format` selects the display mode, and `pages` selects native pages independently.
The parser derives `AdConfigType` internally; JSON does not contain `type`.
A placement present in either the exported `full` or `basic` object is enabled
when its `enable` field is omitted. A missing placement remains absent.

The refresh button reloads the inline config and resets local test counters.
Overview also has **Apply config v2 live**, which calls `applyRemoteJson`
without resetting interstitial call counts. This exercises the update flow
using the current string value. No Firebase project is required.

Choose a route from Overview. It lists the active placement plans and opens the
matching test route when tapped. Splash, Language, Intro, Home, and Get Start
form a navigation flow. Theme, Icon, Collection, Result,
Wallpaper, Settings, and Back expose the remaining placements. Native catalog
loads one selected native step at a time and can show Full templates in a
full-screen route. Tap the event footer for load, show, and reward results.
In this test flow, each native ad shows its concrete placement key and native
layout name over the ad. Before an interstitial show attempt, a short toast
shows the interstitial placement key.

**Native UI gallery** lists every registered native layout, regardless of
which placements are enabled by the selected JSON. Tap a layout to inspect it
on a separate screen with a Google test native ad. Full1–Full5 open through
`AdsFullScreenNative`; the other layouts keep their designed heights inside a
full-screen preview route. The chips at the top pick the slot width (full,
320, 280, 240) to check how a layout scales with its slot. Card2 is omitted
because its native factory is not registered yet.

**Native fit** puts a Big1 native under two buttons in a `Flexible` slot. The
chips at the top pick the free space (360 down to 120) to check how the layout
shrinks: media first, then the whole layout, and the bottom is clipped only
below the fit floor shown on screen.

The screen flow covers `CoreAdSlot`, `showFullscreenAds`, native page selection,
collapse, `step`, native refresh, full-screen native wait time, app open,
interstitial, and rewarded ads. The package does not choose product navigation
or automatically run an ad on app resume; Home shows the resolved resume mode
and provides a manual test button. The example applies the language and
onboarding UI settings and uses `splash_fallback` when Splash showed no ad.
Splash preloads its fullscreen ad, stays visible for at least `splash_min_ms`,
and stops waiting at `splash_max_ms`. If the ad is still loading at that point,
it goes to Language and marks the ad for fallback. An ad already showing is
allowed to finish before navigation.

All `*_ms` values are milliseconds. The demo file is `version: 2`: native
collapse clicks use `open_ad_click_from: 2`, `open_ad_percent: 50`,
`open_ad_percent_step: 5`. From the second collapse tap, each tap passes
through to the ad with a 50% chance, plus 5 points after every miss; opening
the ad starts the count over.

Run on Android or iOS from this directory with `flutter run`.
In debug mode, open the Device Preview tab in Flutter DevTools to simulate
different devices and screen settings.
The package registers its native factories through the example's
`MainActivity` and `AppDelegate`.

# Việc tầng app phải làm khi tích hợp core_ads

Tài liệu cho dev app dùng package `core_ads` với file cấu hình quảng cáo xuất từ
web (cấu trúc `version: 1`, ví dụ thật:
[test/fixtures/ad_config_v111.json](test/fixtures/ad_config_v111.json)).

Nguyên tắc: **base quyết định quảng cáo nào hiện và hiện thế nào; app quyết
định ở đâu và lúc nào.** App không tự đọc `enable`, `ad_type`, `step`, khoảng
cách… mà luôn gọi base. Placement tắt thì base tự không hiện gì.

## 0. Phân chia nhanh

| Việc | Base (`core_ads`) | App |
|---|---|---|
| Lấy JSON | Parse, kiểm lỗi, mặc định, giữ bản cũ khi JSON hỏng; không đóng gói cấu hình mặc định | Fetch / activate Firebase Remote Config, đưa JSON vào base |
| Chọn bộ FULL / BASIC | Luật `ads_profile`; tự nhận diện user từ quảng cáo (Install Referrer, attribution Adjust) và máy test (`native_check`), lưu kết quả, tự đổi bộ giữa phiên | Chuyển attribution Adjust (`onAdjustAttribution`), báo Premium (`isPremium`, `setPremium`), chờ `awaitAudience` ở Splash |
| Ad unit ID, waterfall, preload, cache | Có | Chỉ gọi preload đúng lúc |
| `step`, `inter_gap_ms`, `open_gap_ms`, `open_inter_gap_ms`, `inter_gap_ignore`, `fallback`, `wait_ms` | Có | Không |
| Luồng toàn màn hình theo `ad_type` | `showFullscreenAds`, `showSplashAds` | Gọi ở đâu / khi nào, điều hướng sau khi xong |
| Ad trong màn hình | `CoreAdSlot` tự chọn banner / native / collapsible, ẩn khi tắt | Đặt slot ở đâu, kích thước, chọn template theo màn |
| Template + style | Native factory Android / iOS | Không |
| Resume | Bắt quay lại app, bỏ lần mở đầu, màn Welcome Back mặc định, chạy quảng cáo | Chỉ bật sau `setupCompleted`; màn Welcome Back riêng nếu `custom_ui: true`; báo các lần rời app có chủ đích |
| UI Splash / Language / Onboarding | Chỉ parse setting | Dựng UI theo setting |
| `collapsible_position` | Gửi hướng neo cho AdMob (`banner_collapsible`); căn native thu gọn về mép trên / dưới (`native_as_banner_collap`) | Kiểm config để đặt slot ở đầu / chân màn hình |

## 1. Khởi tạo

Trước hết, Android: core_ads chỉ chạy với GMA Next-Gen SDK 1.7.0, không hỗ trợ
SDK cũ `play-services-ads`. `google_mobile_ads` 9.3.0 chọn Next-Gen khi build có
cờ `USE_NEXT_GEN_SDK=true`; thiếu cờ thì build Android dừng ở task
`:core_ads:coreAdsRequireNextGenSdk` kèm thông báo tên cờ. Bật cờ một trong hai
cách:

- Thêm `--dart-define=USE_NEXT_GEN_SDK=true` vào mọi lệnh `flutter run` /
  `flutter build` và cấu hình chạy của IDE.
- Hoặc khai một lần trong `android/settings.gradle.kts`, trước
  `include(":app")`, để mọi lần build đều có cờ, kể cả bấm chạy trong IDE không
  kèm tham số. Đoạn code ở mục "Android: Next-Gen SDK only" của
  [README.md](README.md#android-next-gen-sdk-only); app example làm cách này.

Cờ chỉ đổi Android; iOS vẫn dùng SDK Google Mobile Ads 13.13. Mediation là
việc của app: khai adapter đúng bản Google ghép cho Next-Gen 1.7.0. App tự đăng
ký native factory riêng trên Android thì dùng lớp Next-Gen
(`com.google.android.libraries.ads.mobile.sdk.nativead.NativeAd`,
`NativeAdView`, gắn ad bằng `registerNativeAd(ad, mediaView)`). Factory riêng
(Android và iOS) tự đặt `AdChoicesView` ở góc trên trái như mẫu của package
(mục 7): nhánh Next-Gen của plugin bỏ qua `adChoicesPlacement`, để mặc định thì
biểu tượng nằm góc trên phải, dưới nút X của widget Flutter. SDK chỉ vẽ vào ô
này khi ad cho phép; ad khác vẫn ở góc trên phải vì package chỉ dời biểu tượng
trong mẫu của package.

1. Fetch + activate Remote Config, lấy chuỗi JSON quảng cáo. Base không đóng
   gói cấu hình mặc định nào: chưa có JSON thì không có quảng cáo (cũng là
   cách base Android làm).

   **Mọi lần mở app, chờ cấu hình trước lần `applyRemoteJson` đầu tiên**
   (như base Android 1.0.2):

   - Bắt đầu fetch ngay khi app mở (đầu `main()`, sau
     `Firebase.initializeApp`), không chờ ở đó: fetch chạy song song với khởi
     tạo Adjust, UI Splash.
   - Trước `applyRemoteJson` lần đầu: chờ fetch của lần mở này xong (thành hay
     lỗi đều được), tối đa 5 giây. Thời gian chờ nằm trong thời gian tối thiểu
     của màn Splash, không cộng thêm. Fetch thường xong trong lúc Splash đang
     hiện, nên ít khi phải chờ thêm.
   - Fetch xong: dùng bản mới. Lỗi hoặc quá 5 giây: dùng bản đã activate lần
     trước (Firebase giữ trên máy, `getString` đọc được sau
     `ensureInitialized()`); bản mới về sau thì áp ở bước 5.
   - Chưa có bản nào (lần cài đầu mà fetch lỗi / quá giờ, chuỗi rỗng): bỏ qua
     `applyRemoteJson` (chuỗi rỗng là JSON hỏng), vẫn gọi `initialize()` để
     xin đồng ý và khởi tạo SDK. Lần mở này Splash không có quảng cáo.

   Vì sao phải chờ:

   - Lần cài đầu chưa có bản lưu: áp trước khi fetch xong thì cấu hình trống,
     Splash không có quảng cáo, không ghi bù `splash_fallback`, không tải sẵn
     native Language / Onboarding, đúng lúc user mới (thường từ chiến dịch) vào
     app.
   - Các lần sau: áp bản cũ rồi vài giây sau áp bản mới thì `applyRemoteJson`
     khởi tạo lại CoreAds; ad của placement đổi ID (hoặc tắt) bị bỏ, phải tải
     lại.

   ```dart
   // Đầu main(), sau Firebase.initializeApp: bắt đầu fetch, không chờ.
   final remoteConfig = FirebaseRemoteConfig.instance;
   await remoteConfig.ensureInitialized(); // nạp bản đã activate lần trước
   final configFetch = remoteConfig.fetchAndActivate().then<void>(
     (_) {},
     onError: (Object _) {}, // mất mạng: dùng bản lần trước
   );

   // Trước applyRemoteJson lần đầu: chờ tối đa 5 giây.
   await configFetch.timeout(const Duration(seconds: 5), onTimeout: () {});
   final json = remoteConfig.getString('ad_config'); // tên key của app
   ```

   App tự lưu cấu hình theo cách riêng (không dùng bản Firebase giữ) thì
   truyền bản đó qua `initialScript`.
2. Nhóm user: package tự xác định như base Android, app không tự tính.
   - Premium: app truyền `isPremium` khi tạo controller, đổi thì
     `ads.setPremium(...)` (mục 9). Premium → không quảng cáo.
   - User từ quảng cáo (`ads_profile: 2`): package đọc Play Install Referrer
     (Android, một lần; có `gclid` / `gbraid` / `wbraid` / `adjust_reftag` /
     `adjust_tracker` là user quảng cáo) và attribution Adjust do app chuyển
     vào `ads.onAdjustAttribution(network)`: network chứa "organic" hoặc là
     "Untrusted Devices" thì không phải. Referrer có quảng cáo thì luôn là user
     quảng cáo. App có Adjust thì truyền `adjustEnabled: true` để Splash lần
     cài đầu chờ attribution; không truyền thì package coi như không có Adjust,
     chỉ dùng referrer. Chưa biết nguồn → BASIC. Cách lấy attribution: mục
     "Adjust" ngay dưới ví dụ code của bước 3.
   - Máy test (`ads_profile: 3`): sau khi khởi tạo xong, package tải 1 native
     của placement `native_check` trong JSON (lấy ở bộ `full`, không có thì
     `basic`), mỗi lần mở app 1 lần, không thử lại. Headline bắt đầu bằng
     "Test Ad" (Google trả quảng cáo mẫu; iOS ghi "Test mode", package nhận cả
     hai trên iOS) → máy test → BASIC; headline khác → FULL. Chưa kiểm tra được (mất mạng, tải lỗi) thì giữ kết quả lần trước,
     chưa có thì FULL. Muốn ad đó không phí, truyền `nativeCheckReuseKey`: lần
     tải đầu của placement native đó (vd `AdKeys.nativeHomeFeed`, như base
     Android) lấy ad của `native_check` thay vì gửi request mới, vẽ theo
     template của placement đó.
   - Kết quả lưu trong SharedPreferences (key `core_ads.*`): lần mở sau dùng
     ngay, không chờ. Xem kết quả: `ads.audience.isMarketingUser`,
     `ads.audience.isTestAdDevice` (`null` là chưa biết).
   - `ads_profile` thiếu hoặc sai (khác 0–3) thì coi là `1` và log
     `[CORE_ADS][REMOTE_CONFIG_ERROR]`, như base Android.
3. Tạo controller và khởi tạo:

```dart
final appNavigatorKey = GlobalKey<NavigatorState>(); // gắn vào MaterialApp

final ads = AdScenarioController(
  // Bỏ trống initialScript = chưa có cấu hình, không quảng cáo.
  resolveAdUnitIds: (name, type) => googleTestIds[type]!, // chỉ dùng khi useTestIds
  useTestIds: kDebugMode && useGoogleTestIds,
  buildAdsConfig: (ids) => AdsConfig(
    environment: AdsEnvironment.production,
    adUnitIds: ids,
    consent: const AdsConsentConfig(/* UMP / ATT của app */),
    // App cho trẻ em / thiếu niên: chọn mức tuổi theo tư vấn pháp lý.
    // Không truyền thì không gửi gì xuống SDK.
    // request: const AdsRequestConfig(
    //   ageRestrictedTreatment: AdsAgeRestrictedTreatment.child,
    // ),
    callbacks: AdsCallbacks(onPaid: logAdRevenue), // analytics của app
  ),
  isPremium: user.isPremium,
  adjustEnabled: adjustAppToken.isNotEmpty, // app có Adjust
  // Tuỳ chọn: native chân màn Home dùng lại ad của native_check.
  nativeCheckReuseKey: AdKeys.nativeHomeFeed,
);

// Adjust đã khởi tạo đầu tiên trong main() (mục "Adjust" bên dưới): chuyển
// attribution đã giữ cho controller và các lần sau.
AppAdjust.attach(ads);

// Splash, sau khi chờ cấu hình (bước 1): lần cài đầu chờ nguồn user tối đa
// 2 giây (Install Referrer, rồi attribution nếu ads_profile 2), trừ vào thời
// gian tối thiểu của Splash. Lần mở sau đã có kết quả lưu nên không chờ.
final waited = await ads.awaitAudience(source: json);
// Chuỗi rỗng (chưa có cấu hình nào, xem bước 1) thì bỏ qua, chỉ khởi tạo.
// Package chọn bộ FULL / BASIC theo ads_profile và nhóm user.
if (json.isNotEmpty) await ads.applyRemoteJson(json);
await ads.initialize(); // ads_profile 3: chạy native_check sau bước này
```

**Adjust** (app có Adjust; package không phụ thuộc SDK Adjust): app thêm
`adjust_sdk`, khởi tạo **đầu tiên** trong `main()` và chuyển `network` của
attribution cho package.

```dart
import 'package:adjust_sdk/adjust.dart';
import 'package:adjust_sdk/adjust_config.dart';

/// Adjust của app: khởi tạo đầu tiên trong main(), giữ network mới nhất cho
/// tới khi có controller quảng cáo.
abstract final class AppAdjust {
  static String? _network;
  static AdScenarioController? _ads;

  static void start() {
    if (adjustAppToken.isEmpty) return;
    final config = AdjustConfig(
      adjustAppToken, // token của app trên dashboard Adjust
      // Cấu hình của app: debug ghi dữ liệu vào sandbox, release vào production.
      kReleaseMode ? AdjustEnvironment.production : AdjustEnvironment.sandbox,
    );
    // Server Adjust trả attribution lần đầu hoặc khi đổi.
    config.attributionCallback = (a) => _deliver(a.network);
    Adjust.initSdk(config);
    // Lần mở sau SDK đã lưu attribution nên callback không gọi lại: đọc bản
    // đã lưu. Không await, package tự chờ ở Splash.
    Adjust.getAttribution().then((a) => _deliver(a.network));
  }

  /// Gọi ngay sau khi tạo controller: nhận bản đã giữ và các lần sau.
  static void attach(AdScenarioController ads) {
    _ads = ads;
    if (_network case final network?) ads.onAdjustAttribution(network);
  }

  static void _deliver(String? network) {
    if (network == null) return;
    _network = network;
    _ads?.onAdjustAttribution(network);
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppAdjust.start(); // trước mọi await (Firebase, Remote Config…)
  await Firebase.initializeApp();
  // …
}
```

- Attribution do server Adjust tính (ghép lượt cài với link tracker / chiến
  dịch user đã bấm), SDK lưu trên máy; app không tự đặt. `AdjustEnvironment`
  chỉ chọn nơi ghi dữ liệu, không quyết định organic hay quảng cáo. Cài thẳng
  không qua link tracker thì attribution là "Organic".
- Khởi tạo Adjust đầu tiên trong `main()`, trước mọi `await` (như base Android
  khởi tạo trong `Application.onCreate`): lần cài đầu attribution cần 1 vòng
  gửi–nhận với server Adjust (thường 1 đến vài giây), bắt đầu sớm thì Splash
  ít phải chờ. Attribution về trước khi có controller thì `AppAdjust` giữ lại,
  `attach` chuyển ngay; không giữ thì lần đó bị mất.
- Chỉ truyền `adjustEnabled: true` khi app thật sự khởi tạo Adjust; bật mà
  không chuyển attribution thì Splash lần cài đầu chờ đủ 2 giây vô ích.
- Truyền nguyên `network`, app không tự phân loại: package tự phân loại và
  lưu (`null` / rỗng thì bỏ qua).
- Android: `adjust_sdk` cần Install Referrer (có sẵn trong core_ads) và
  `play-services-ads-identifier` (có sẵn qua SDK AdMob), không phải khai báo
  thêm. iOS: Swift Package Manager hoặc CocoaPods đều được.
- Example: `example/lib/ads/demo_adjust.dart`, chạy với
  `--dart-define=ADJUST_APP_TOKEN=<token>`.

Chưa có JSON thì chưa có `ads_profile`: kết quả nhận diện vẫn được lưu, bộ
quảng cáo được chọn khi `applyRemoteJson` lần đầu.

Cờ tuổi: dùng `AdsRequestConfig.ageRestrictedTreatment`
(`unspecified` / `teen` / `child`). Hai cờ cũ `tagForChildDirectedTreatment`,
`tagForUnderAgeOfConsent` đã deprecated: vẫn chạy (`true` thành `child`,
`false` thành `unspecified`), base chỉ gửi `ageRestrictedTreatment` xuống SDK;
đặt nhiều cờ thì lấy mức chặt nhất. `AdsConsentConfig.tagForUnderAgeOfConsent`
là cờ riêng của form UMP, không đổi.

4. Khai báo tên placement (key trong JSON của web) thành hằng số ở **một chỗ**
   trong app, đúng tên web xuất. Mọi lời gọi base (`CoreAdSlot`,
   `showFullscreenAds`, `showOnboardingAds`, `preloadNative`, `resolve`…)
   dùng hằng số này, không gõ chuỗi tại chỗ gọi: gõ sai tên thì base coi như
   placement không có và không hiện gì, rất khó thấy.

```dart
/// Tên placement trong JSON quảng cáo của web; giữ đúng tên web xuất.
abstract final class AdKeys {
  static const nativeSplash = 'native_splash';
  static const adsSplash = 'ads_splash';
  static const nativeLanguage = 'native_language';
  static const nativeLanguage2 = 'native_language_2';
  static const nativeLanguageSmall = 'native_language_small';
  static const interLanguage = 'inter_language';

  /// Native cuối trang Onboarding [page] (đếm từ 1), mỗi trang 1 placement.
  static String nativeOnboarding(int page) => 'native_onboarding_$page';
  static const nativeFullOnboarding = 'native_full_onboarding';
  static const interAfterOnboarding = 'inter_after_onboarding';

  static const interMain = 'inter_main';
  static const bannerHome = 'banner_home';
  static const nativeInapp = 'native_inapp';
  static const rewardUnlock = 'reward_unlock';
  static const nativeWelcomeBack = 'native_welcome_back';
}
```

   Các mục dưới dùng `AdKeys` này.

   `initialize()` lỗi (thường gặp: lần cài mới mà mạng chập chờn nên xin đồng ý
   UMP không xong) thì Splash cứ đi tiếp, không có quảng cáo. Base tự thử lại
   sau 2, 4 rồi 8 giây, sau đó mỗi khi máy có mạng mới (tắt / bật mạng, đổi
   Wi-Fi / 4G); tới lượt mà app ở nền thì thử khi app quay lại. Thử lại được
   thì slot của màn đang hiện tải quảng cáo luôn, slot ở màn khác (màn nằm dưới
   trong stack, tab đang ẩn) tải khi màn đó hiện lại; không cần khởi động lại
   app. Form đồng ý vẫn hiện nếu UMP yêu cầu (user EU). User đã trả lời form,
   kể cả từ chối, thì không thử lại. Muốn tắt: `AdsConfig(...,
   retryInitOnNetworkRestore: false)`.

   Màn Settings cần mục "Privacy options" (AdMob bắt buộc khi có thông báo
   GDPR): hiện mục khi `await CoreAds.isPrivacyOptionsRequired()` là `true`,
   bấm thì `CoreAds.showPrivacyOptionsForm()`. Thử form: build debug với
   `--dart-define=ADS_CONSENT_DEBUG_GEOGRAPHY=eea` (thêm
   `ADS_CONSENT_RESET=true` để form hiện lại mỗi lần khởi tạo, kể cả lần khởi
   tạo lại khi đổi nhóm user hay nhận JSON mới); emulator / simulator luôn là
   máy test của UMP, máy thật thì thêm `ADS_CONSENT_TEST_DEVICE_IDS`.

5. Khi Remote Config có bản mới sau lần áp đầu (fetch về sau 5 giây ở bước 1,
   hoặc bản cập nhật giữa phiên): gọi `ads.applyRemoteJson(json)` ở **thời
   điểm an toàn** (không có quảng cáo đang hiện, vd khi về màn Home). Package
   chọn lại bộ theo `ads_profile` mới. JSON hỏng thì base giữ bản cũ.
6. Đọc log `[CORE_ADS][REMOTE_CONFIG_ERROR]` trong debug console khi test
   cấu hình: placement sai bị tắt riêng, setting sai về mặc định.
7. Thời gian chờ ad (như log `AdsSplash` / `AdsOnboarding` của base Android):
   bật `enableDebugLogs` (nên chỉ ở bản debug) thì mỗi lần luồng toàn màn hoặc
   reward chờ tải ad xong, package ghi một dòng, vd `[App Ads]
   ads_splash.inter: waited 2609 ms (limit 8000 ms) → ready · online=true`.
   Kết quả: `ready`, `timeout` (hết `readyTimeout`), `offline`, mã lỗi tải
   (`no_fill`, `backing_off`…) hoặc `stopped` (luồng kết thúc khi còn chờ, vd
   user đóng màn chờ reward). Ad đã tải sẵn thì không chờ nên không ghi. Thời
   gian Splash chuyển màn và lúc Next của Onboarding hiện là của màn app: app
   tự ghi nếu cần, đọc mạng bằng `CoreAds.isOnline` (example:
   `splash: moved on after …`, `intro N: Next after …`).

## 2. Đổi nhóm user giữa phiên

Package tự đổi bộ quảng cáo ngay trong phiên khi kết quả đổi (đang hiện quảng
cáo toàn màn hình hoặc màn Welcome Back thì đổi ngay sau khi tắt):

- Attribution Adjust về muộn, sau Splash (`ads_profile: 2`): BASIC → FULL.
- `native_check` thấy quảng cáo mẫu (`ads_profile: 3`): FULL → BASIC.
- App gọi `ads.setPremium(true / false)`: tắt / bật quảng cáo.

App chỉ cần chuyển attribution (mục 1) và báo Premium. Đổi bộ (hoặc nhận JSON
mới) giữa phiên giữ nguyên bộ đếm `step` và mốc thời gian của các ad toàn màn
hình trước đó, nên khoảng cách vẫn tính tiếp. Đổi bộ khởi tạo lại CoreAds: ad
đã tải (kể cả lượt tải đang chạy) của placement còn cùng ID được giữ, ad của
placement đã tắt hoặc đổi ID bị bỏ (`ADS_LOAD_AND_CACHE.md`, mục "Khởi Tạo Lại
Giữ Ad Đã Tải").

## 3. Màn Splash

- Các bước dưới chạy **sau** khi đã chờ cấu hình và gọi `applyRemoteJson` (mục
  1, bước 1). Gọi sớm thì script còn trống: `showSplashAds` trả về ngay, không
  hiện gì; `splashTimeout` chỉ là giá trị mặc định; không ghi bù
  `splash_fallback`; tải sẵn native không tải gì.
- Đặt `CoreAdSlot(controller: ads, placementKey: AdKeys.nativeSplash)` ở chân
  màn.
- Tải sẵn native cho màn sau (spec: native onboarding "tải sẵn từ Splash hoặc
  Language"): `ads.preloadNative(AdKeys.nativeLanguage)`,
  `ads.preloadNative(AdKeys.nativeOnboarding(2))`…
- Hiện quảng cáo Splash rồi mới điều hướng:

```dart
await ads.showSplashAds(
  context,
  AdKeys.adsSplash,
  loading: const AdLoadingView(),
  readyTimeout: ads.script.settings.splashTimeout, // splash_timeout_ms
  // User sắp đi Language / Onboarding lần đầu: tải sẵn quảng cáo bù.
  preloadSplashFallback: !setupCompleted,
);
if (context.mounted) goToLanguage();
```

`splash_timeout_ms` do **app xử lý**: base không tự áp. App đọc
`ads.script.settings.splashTimeout` rồi truyền vào `readyTimeout` (hoặc phần
thời gian còn lại của màn Splash). Hết giờ thì hàm trả về, không hiện quảng cáo
Splash, app vào màn tiếp theo; ad vẫn tải tiếp ở nền. Không truyền thì hàm chờ
tới khi tải xong hoặc lỗi. Không hiện được quảng cáo thì base tự ghi
nhớ để **hiện bù 1 lượt** ở placement đầu tiên trong `splash_fallback` mà user
đi qua (như base Android):

- placement đang bật: theo `ad_type` của nó (inter / inter rồi native / native
  toàn màn); đang tắt: 1 Interstitial thường bằng `ad_ids.inter` của nó;
- bỏ qua `step` và khoảng cách giữa các quảng cáo toàn màn (lần bù vẫn làm
  mốc cho lần sau); bù tối đa 1 lần.

App chỉ cần các placement đó vẫn được gọi bằng `showFullscreenAds` như bình
thường, và truyền `preloadSplashFallback: !setupCompleted`: user mới (đi
Language / Onboarding) thì base tải sẵn quảng cáo bù của placement đầu danh
sách; user cũ vào thẳng Home thì không tải (không chắc họ đi qua placement
nào).

## 4. Màn Language

UI theo `ads.script.settings`:

| Setting | App làm |
|---|---|
| `languageNextStyle` | `text`: nút chữ ở dưới; `icon`: dấu ✓ trên thanh tiêu đề |
| `languageNextDelay` | Ẩn nút xác nhận trong khoảng này sau khi mở màn |
| `languageShowLoading` | Trong lúc chờ, hiện vòng loading ở chỗ nút |

Quảng cáo:

- Lần đầu cài app: `AdsLanguageStartNative(placementKey: AdKeys.nativeLanguage,
  selectedPlacementKey: AdKeys.nativeLanguage2, hasSelectedLanguage: ...)`. Chưa
  chọn thì hiện `native_language`, chọn 1 ngôn ngữ bất kỳ thì đổi sang
  `native_language_2`.
- Mở từ Cài đặt: `CoreAdSlot(AdKeys.nativeLanguage2)`, chọn lại ngôn ngữ không đổi
  quảng cáo; thêm `CoreAdSlot(AdKeys.nativeLanguageSmall)` ngay dưới topbar.
  Slot tự ẩn khi tắt / Premium / không tải được, danh sách ngôn ngữ đẩy lên.
- Bấm xác nhận: `await ads.showFullscreenAds(context, AdKeys.interLanguage)` rồi
  sang Onboarding.

## 5. Onboarding

UI mỗi trang theo `ads.script.settings.onboardingPage(trang)` (đếm từ 1, đã
gộp ghi đè `onboarding_pages`):

| Trường | App làm |
|---|---|
| `nextStyle` | `icon`: nút dài ở cuối trang (design "Button dài"); `text`: chữ "Next" một hàng ngay trên native, sát phải, chấm bên trái (design "Button text"), không theo `indicatorPosition` |
| `nextDelay` | Thời gian tối thiểu trước khi hiện nút Next mỗi lần vào trang lần đầu (xem quy tắc Next bên dưới) |
| `showDots` | Có hiện dãy chấm chỉ trang không |
| `indicatorPosition` | Chỉ cho nút dài: `above`: chấm trên nút; `below`: chấm dưới nút; `left`: cùng hàng, chấm bên trái nút; `right`: cùng hàng, chấm bên phải nút |

Chấm và nút Next nằm trong từng trang (trượt cùng trang), mỗi trang xếp theo
thiết lập của chính nó. Nút Next chưa hiện thì vẫn giữ chỗ (như `INVISIBLE`
bên Android), để lúc hiện không đẩy minh hoạ, tiêu đề, chấm.

`settings.onboardingSwipe`: cho vuốt ngang chuyển trang hay chỉ bằng nút. Vuốt
chỉ được khi nút Next của trang đang xem đã hiện.

**Quy tắc hiện nút Next** (app tự làm, theo `awaitReveal` của base Android,
khác ở phần mạng bên dưới; code mẫu ở
`example/lib/pages/scripted/intro_screen.dart`). Next của trang N hiện khi
xong cả hai:

- hết `nextDelay`, tính từ lúc vào trang;
- native của trang có kết quả, hoặc đã 3 giây tính từ lúc vào trang (chạy song
  song với `nextDelay`).

Tức là Next hiện ở max(`nextDelay`, min(native có kết quả, 3 giây)):

- Trang chờ native khi `ads.resolve(AdKeys.nativeOnboarding(N)).isEnabled`
  (không Premium, placement bật). Không thì chỉ chờ `nextDelay`.
- Nghe native qua `CoreAdSlot(onStatusChanged: ...)` (mục 7): `shown`,
  `unavailable` là có kết quả, như `onShown` / `onUnavailable` của base
  Android. `loaded` chưa tính: ad tải xong nhưng chưa nằm trên màn, Next hiện
  lúc đó sẽ hiện trước native. `pending` (quảng cáo chưa dùng được) và
  `loading` cũng chưa. Banner và native thu gọn chỉ báo tới `loaded`, nên
  trang dùng hai loại đó thì Next chờ đủ 3 giây.
- Mạng chỉ tính qua trạng thái ô, app không tự kiểm mạng. Native đang tải
  thì Next chờ:
  - mất mạng hẳn (chế độ máy bay, tắt Wi-Fi và dữ liệu): package không gửi
    request, ô báo `unavailable` ngay, Next chỉ chờ `nextDelay`;
  - Wi-Fi không ra internet / bắt đăng nhập: request vẫn gửi, ô ở `loading`,
    Next chờ native như thường (tối đa 3 giây).

  Base Android (`awaitReveal`) không chờ native khi mạng chưa được hệ thống
  xác nhận (`VALIDATED`), dù request vẫn gửi; core_ads chờ cho khớp với lượt
  tải.
- Hết `nextDelay` mà native chưa có kết quả: hiện vòng xoay ở chỗ nút tới khi
  native có kết quả hoặc đủ 3 giây.
- Trang đã hiện Next một lần thì quay lại (vuốt lùi) hiện ngay.
- Native trang N đã hiện (`shown`) thì gọi `ads.preloadNative(nativeOnboarding(N + 1))`
  để trang sau có sẵn. Base Android tải trước cả khi trang N không có native.

Quảng cáo:

- Cuối trang N: `CoreAdSlot(AdKeys.nativeOnboarding(N))` (mỗi trang 1 placement
  riêng; tắt thì không hiện gì).
- **Sau mỗi trang trừ trang cuối** (bấm Next hoặc vuốt):
  `await ads.showOnboardingAds(context, AdKeys.nativeFullOnboarding, page: page)`
  với `page` là số trang vừa xong (đếm từ 1), rồi mới sang trang kế. Base so
  `page` với `pages` để quyết chèn native full, không tự đếm; user vuốt lùi rồi
  đi qua trang đó lần nữa thì chèn lại. Placement onboarding không gọi bằng
  `showFullscreenAds` (báo lỗi `ArgumentError`).
- Native full chưa tải xong: màn nền của native mở ngay với màn chờ
  `AdLoadingView` (mặc định), native tới thì thay màn chờ trên cùng màn. Không
  có nút đóng, Back không đóng; tải lỗi hoặc hết `readyTimeout` thì gỡ, về
  trang Onboarding. Truyền `loading:` để dùng màn riêng, `loading: null` để
  chờ ngay trên trang Onboarding.
- Tải sẵn native full: app chỉ gọi 1 lần lúc vào Onboarding,
  `ads.preloadNative(AdKeys.nativeFullOnboarding)` (cho trang đầu trong
  `pages`). Từ đó base tự lo: mỗi lần `showOnboardingAds` ở 1 trang trong
  `pages` xong (native đã hiện và gỡ hẳn, hoặc không hiện được) mà `pages` còn
  trang sau thì base tải sẵn native cho trang đó, nếu placement đang bật. App
  không cần gọi tải sẵn sau mỗi trang; lỡ gọi thì dùng chung lượt tải, không
  tải đôi.
- Quảng cáo chưa dùng được lúc gọi `showOnboardingAds` (package đang khởi tạo,
  hoặc khởi tạo lỗi và đang chờ thử lại): chưa tính là không có ad. Trang
  native chờ khởi tạo tối đa 3 giây trên màn chờ `loading` (nằm trong
  `readyTimeout`), như `SDK_WAIT_MS` của base Android; hết giờ vẫn chưa dùng
  được thì bỏ qua trang. Không có mạng thì không chờ. App không cần làm gì.
- Nút rời trang native
  (`Next` / `X`) theo `onboarding_full_close_button`. Nút chữ dùng chữ "Next"
  có sẵn của package theo ngôn ngữ app (xem `AdLoadingView` ở mục 6); app dùng
  localization riêng thì truyền `nextLabel: (context) => S.of(context).next`.
  Chữ dài tự thu nhỏ cho vừa nút.
- Kết thúc Onboarding: `await ads.showFullscreenAds(context,
  AdKeys.interAfterOnboarding)` rồi vào Home.

## 6. Quảng cáo toàn màn hình khi chuyển màn

Ở mỗi chỗ spec ghi (vd `inter_main`, `inter_inapp`, `inter_back`):

```dart
// Màn chờ mặc định là AdLoadingView; truyền `loading:` khi cần widget riêng.
await ads.showFullscreenAds(context, AdKeys.interMain);
if (context.mounted) navigateNext();
```

- **Luôn gọi**, kể cả khi nghĩ placement đang tắt: base tự bỏ qua theo
  `enable`, `step`, khoảng cách, `fallback`. Đừng tự đếm hay tự chặn.
- Màn loading và native toàn màn mở trên Navigator gốc: gọi từ màn nằm trong
  Navigator lồng (tab, `ShellRoute`) thì vẫn phủ cả thanh tab / banner của
  khung ngoài. **Đừng đặt banner ngoài Navigator gốc** (vd trong
  `MaterialApp.builder`): ô đó luôn hiện cạnh màn ad toàn màn và Welcome Back.
- `AdLoadingView` là màn chờ có sẵn của package: vòng xoay và chữ "Loading
  ad" ở giữa, nền theo theme. Chữ có sẵn của package ("Loading ad", và
  "Welcome Back", "Continue", "Next" ở mục 5, 8) đổi theo ngôn ngữ của app
  (`MaterialApp.locale` / `supportedLocales`, không theo máy). Package tự đọc
  ngôn ngữ đó lúc vẽ, app không cần truyền gì; app chưa khai báo
  `supportedLocales` thì Flutter coi app chỉ có tiếng Anh nên chữ luôn là
  tiếng Anh. Có sẵn 67 ngôn ngữ, đủ các thư mục `values-*` thường dùng ở app
  Android: af, am, ar, az, be, bn, ca, ceb, cs, da, de, el, en (mặc định), es,
  et, fa, fi, fil / tl, fr, ga, gl, gu, ha, hi, hr, hu, id / in, ig, it, ja,
  jv, kk, km, kn, ko, ml, mr, ms, my, ne, nl, no, pa, pl, ps, pt, ro, ru, sd,
  si, sk, sl, sr (chữ Kirin), su, sv, ta, te, tg, th, tr, uk, ur, uz, vi, yo,
  zh (giản thể), zh phồn thể (`zh-Hant`, `zh-TW`, `zh-HK`). Ngôn ngữ có vùng
  (`es-US`, `fr-CA`, `pt-BR`, `bn-BD`, `zh-CN`) dùng bản chung của ngôn ngữ
  đó; ngôn ngữ khác dùng tiếng Anh. Bản dịch ở
  `lib/src/core/l10n/ad_strings.dart`.

  Để máy đặt ngôn ngữ nào thì app vào đúng ngôn ngữ đó (app mẫu:
  `example/lib/app/example_locales.dart`):
  - `supportedLocales` có ngôn ngữ đó, `en` đứng đầu (máy đặt ngôn ngữ ngoài
    danh sách thì dùng tiếng Anh). Flutter 3.47 chưa có chữ Material /
    Cupertino cho ceb, ha, ig, jv, sd, su, tg, yo (Cupertino thiếu cả ps):
    thêm delegate dự phòng tiếng Anh, không thì app lỗi `No
    MaterialLocalizations found` khi máy đặt các ngôn ngữ này.
  - Android: APK phải có tài nguyên `values-xx` cho ngôn ngữ đó (vd
    `app_name`). Thiếu thì Android đưa tiếng Anh lên đầu danh sách ngôn ngữ
    gửi cho Flutter và app hiện tiếng Anh. AndroidX đã có sẵn phần lớn ngôn
    ngữ; trong danh sách trên còn thiếu ceb, ga, ha, ig, jv, ps, sd, su, tg,
    yo.
  - iOS: khai báo `CFBundleLocalizations` trong `Info.plist`, để ngôn ngữ đó
    hiện trong mục chọn ngôn ngữ riêng của app ở Cài đặt iOS. App dùng localization riêng thì truyền chữ của app qua
  `message`. Hàm này chạy lúc vẽ, nên app đổi ngôn ngữ thì chữ đổi theo, kể cả
  `loading` của `startResumeAds` (chỉ gọi 1 lần):

  ```dart
  // Hàm top-level / static thì widget vẫn `const` được.
  String loadingAdText(BuildContext context) => S.of(context).loadingAd;

  loading: const AdLoadingView(message: loadingAdText),
  ```

  `showFullscreenAds`, `showOnboardingAds` và `startResumeAds` không truyền
  `loading` thì dùng `AdLoadingView`; `showSplashAds` mặc định không có màn
  chờ (màn Splash của app vẫn hiện trong lúc chờ). App muốn giao
  diện khác thì truyền widget riêng vào `loading`. Truyền `loading: null` thì
  không có màn chờ: base chờ ngay trên màn hiện tại, user vẫn bấm được và ad
  bật lên khi tải xong trong hạn.
- Chỉ màn chờ của `showRewardAds` (như `showReward` của base Android) được
  package bọc thêm, kể cả widget `loading` riêng của app:
  - Nút đóng (X) ở góc trên phải, luôn hiện: user thôi chờ, `showRewardAds`
    trả `skipped`. Lượt tải vẫn chạy tiếp cho lần sau. Back vẫn không đóng.
  - Tải lỗi (no fill, lỗi mạng), hết giờ chờ hoặc mất mạng: màn không tự
    đóng mà đổi sang "Couldn't load ad" + nút **Try again** (chữ theo ngôn
    ngữ app, 67 ngôn ngữ), như dialog "Tải thất bại" + Thử lại của base. Chưa
    ra internet thì màn mở lên báo lỗi ngay. Try again tải lại và tính lại
    hạn chờ; đóng thì như trên. Chỉ lỗi cấu hình (consent, ID test ở bản
    production...) là đóng màn ngay, trả `unavailable`.
  - Màn chờ của inter, App Open, native toàn màn, Splash, Welcome Back không
    có nút nào (như base Android) và chặn Back: user không tự đóng được; tải
    lỗi hoặc hết giờ thì tự đóng và đi tiếp.
- Ad chưa tải sẵn thì base tải ngay và chờ (phủ `loading`) tối đa
  `readyTimeout`: mặc định 5 giây cho `showFullscreenAds` và
  `showOnboardingAds` (`AdScenarioController.defaultFullscreenReadyTimeout`),
  truyền `Duration.zero` để chờ tới khi tải xong hoặc lỗi. Hết giờ thì bỏ qua
  ad lần này, ad vẫn tải tiếp để dùng cho lần sau.
  `readyTimeout` là tổng thời gian user nhìn màn loading cho tới khi có ad
  hiện: inter không về rồi chờ native cũng chỉ trong hạn đó. Native sau 1
  inter đã hiện được chờ hạn mới.
- Wi-Fi không ra internet (kể cả Wi-Fi bắt đăng nhập): Android biết qua hệ
  thống; iOS không cho biết nên base tự kiểm bằng 1 request tới
  `captive.apple.com` (hạn 1 giây) lúc mở app, mỗi khi đổi mạng, và lúc quay
  lại app nếu lần kiểm trước trượt hoặc đã cũ hơn 30 giây.
  Không ra internet thì base vẫn gửi request ad nhưng không bắt user chờ.
- Mất mạng: base không gửi request, không mở màn `loading` và trả về ngay
  (`offline`); mạng mất giữa lúc chờ thì đóng `loading` ngay. App không cần tự
  kiểm mạng trước khi gọi.
- Vừa không có ad (no-fill): chuỗi ID đó nghỉ 30 → 60 → 120 → 300 giây (tải
  được thì về 0), như base Android. Trong lúc nghỉ base không gửi request,
  không mở màn `loading` cho ad đó và trả về ngay (`backing_off`); inter đã tải
  sẵn vẫn hiện, native sau nó thì bỏ. Reward không nghỉ. App không cần làm gì.
- Ad tải sẵn quá 1 giờ chưa dùng (App Open: 60 phút) thì base bỏ và tải lại,
  app không cần làm gì.
- Luôn `await` rồi mới điều hướng; kết quả `result.adShown` cho biết user có
  thấy quảng cáo không (dùng cho analytics nếu cần).
- Không gọi 2 luồng chồng nhau; base trả `fullscreen_flow_active` cho lần sau.
- Reward: gọi `showRewardAds` khi user bấm xem quảng cáo, trao thưởng trong
  `onRewardEarned`:

  ```dart
  final result = await ads.showRewardAds(
    context,
    AdKeys.rewardUnlock,
    onRewardEarned: () => unlockLesson(),
  );
  if (result.status == AdRewardStatus.unavailable) {
    // Premium, placement tắt, không tải được: app tự quyết vẫn cho thưởng
    // hay báo thử lại.
  }
  ```

  - Ad có sẵn thì hiện ngay. Chưa có thì base tải và phủ màn `loading` (mặc
    định `AdLoadingView`, truyền `loading:` để dùng màn riêng) tối đa 15 giây;
    Back không đóng; nút đóng (X) trả `skipped`. Tải lỗi thì màn chờ đổi sang
    "Couldn't load ad" + Try again (tải lại) hoặc đóng; hết giờ hoặc mất mạng
    thì cũng báo lỗi kèm Try again; `unavailable` chỉ còn cho lỗi cấu hình.
  - Kết quả: `rewarded` (đã nhận thưởng), `skipped` (đóng trước khi đủ),
    `unavailable` (không hiện được; `failure` null nghĩa là placement tắt hoặc
    user Premium).
  - Reward chỉ tải khi bấm, không cần tải sẵn khi mở màn.
  - Reward không bị `step` hay khoảng cách chặn, nhưng hiện xong không lỗi
    (nhận thưởng hay đóng sớm) thì tính như 1 lần Inter, từ lúc đóng (như base
    Android): Inter sau đó chờ `inter_gap_ms`, App Open khi quay lại app chờ
    `open_inter_gap_ms`, kể cả khi placement reward có tên trong
    `inter_gap_ignore`. App không cần làm gì.

## 7. Banner và native trong màn hình

Đặt `CoreAdSlot(controller: ads, placementKey: ...)` đúng chỗ mô tả trong tài
liệu cấu hình. Ví dụ v111:

| Placement | Vị trí (theo mô tả trên web) |
|---|---|
| `banner_home` | Chân màn Home |
| `banner_inapp` | Chân màn Sticker, chân màn Detail Wallpaper |
| `banner_all` | Dưới title màn Sound, Customize; chân Detail Wallpaper, Sticker; dưới các category màn Main |
| `native_inapp` | Màn Preview (trên nút Unlock), Setting keyboard, chân My theme, Key effect |
| `native_custom_inapp` | Màn Applied successfully, chân dialog xin quyền, Test keyboard |
| `native_dialog` | Trên dialog |
| `native_welcome_back` | Không đặt slot: base tự dùng (mục 8). Chỉ là native chân màn Welcome Back mặc định; native sau inter của `on_resume` dạng `inter_then_native` dùng `ad_ids.native` của chính `on_resume` |
| `native_check` | Không đặt slot: package tải để nhận diện máy test (mục 1, bước 2); ad được placement của `nativeCheckReuseKey` dùng lại, vẽ theo template của placement đó |

- Kích thước: slot tự lấy chiều cao theo template; chỉ truyền `nativeHeight`
  khi màn cần khác. Banner (`banner`, `banner_collapsible`) mặc định là banner
  adaptive rộng bằng ô (dp làm tròn xuống, tối thiểu 320), cao khoảng 50–90 dp
  tuỳ máy, như `BannerAds.kt` của base; khung chờ cao 60 dp như shimmer của
  base. Muốn cỡ cố định thì truyền `bannerConfig`.
- Mẫu native co giãn theo ô như `TemplateScale` của base Android: số đo của
  mẫu (lề, chữ, icon, nút CTA, media, cả `cta_height_dp` / `media_height_dp`
  của style) là cỡ ở ô rộng 360. Ô rộng / hẹp hơn thì cả mẫu to / nhỏ theo
  (0.7–1.5 lần, không quá tỉ lệ cạnh ngắn màn: máy ngang giữ cỡ máy dọc, máy
  tính bảng to hơn); Tiny / Small / Card / dải thu gọn cao theo cùng tỉ lệ. Mẫu
  Full nhỏ theo cả chiều cao màn. Khung chờ (shimmer) nhân cùng tỉ lệ.
- `media_height_dp` của style là chiều cao tối đa của media ở mẫu có media co
  giãn (Big, LanguageStart, Collap mở rộng), như base:
  - media lấy phần còn lại của thẻ nhưng không cao quá số đó;
  - số đó nhân theo tỉ lệ như cả mẫu nhưng không dưới 120: AdMob không phân
    phát ad video vào MediaView nhỏ hơn 120 × 120;
  - thiếu chỗ thì media co trước (tới 120) rồi mới thu nhỏ cả mẫu;
  - ô không truyền `nativeHeight` thì thu lại vừa phần cố định + media, nên
    không chừa khoảng trống dưới CTA.

  Không áp cho Full, Small, Card.
- Native ở chân màn, bên trên có nút (Tiếp tục, Đóng…): bọc slot trong
  `Flexible` để native Big / Collap co lại vừa chỗ trống, không đẩy nút ra
  ngoài màn. Thiếu chỗ thì media co tới 120, rồi cả mẫu thu nhỏ tới 70%, rồi
  media co tiếp tới 40. Chỉ khi chỗ trống ít hơn cả mức đó
  (`NativeAdTemplate.fitMinHeight`) thì đáy ad mới bị cắt.
- Collap mở rộng cao tối đa 75% màn, native Language / Get Start tối đa 40%
  màn: mẫu tự thu nhỏ cho vừa.
- Biểu tượng AdChoices ("i") nằm phía trên bên trái mọi mẫu native, như base
  Android, sau phần bo góc của thẻ; góc trên phải để cho nút X / Next / thu gọn
  (ngôn ngữ RTL cũng vậy). Riêng Collap1 mở rộng trên iOS có nút X ở góc trái
  nên biểu tượng ở phía phải. Mẫu có phần tử đầu thẻ
  không phải media thì lề trên tối thiểu 16 dp (mẫu cao cố định lấy bớt lề
  dưới, ô không đổi chiều cao); Tiny1 và dải thu gọn có nút chữ để biểu tượng
  trong ô riêng cạnh nút CTA. Ad test không vẽ biểu tượng này, chỉ ad thật mới
  thấy. App không cần làm gì.
- Trạng thái của ô: `CoreAdSlot(onStatusChanged: (status) { ... })` báo
  `AdSlotStatus` mỗi khi đổi, kể cả trạng thái đầu. Dùng khi màn cần chờ ad,
  vd nút Next của Onboarding (mục 5):
  - `pending`: quảng cáo chưa dùng được (đang khởi tạo / chờ thử lại khởi
    tạo), hoặc ô đang chờ màn hiện mới tải. Chưa phải "không có ad": dùng được
    thì ô tự tải.
  - `loading`: đang tải (lần đầu, thử lại sau lỗi, refresh).
  - `loaded`: tải xong, đang vẽ, chưa chắc đã nằm trên màn (shimmer vẫn phủ
    lên ad tới khi view nền tảng vẽ xong). Màn cần chờ native hiện thì chờ
    `shown` hoặc `unavailable`.
  - `shown`: native đã lên màn: vào vùng nhìn thấy và view nền tảng đã vẽ nó
    (Android, iOS báo lượt vẽ đầu của layout native của package; ô chờ tối đa
    2 giây). Banner và native thu gọn chỉ báo tới `loaded`.
  - `unavailable`: không có ad: placement tắt / thiếu, Premium, tải lỗi, mất
    mạng, đang nghỉ sau no-fill. Ô tự thử lại thì báo `loading` lần nữa.

  Callback chạy ngoài lượt build nên gọi `setState` trong đó được. Trạng thái
  đã tính mạng: mất mạng hẳn thì không gửi request, báo `unavailable` ngay;
  Wi-Fi không ra internet thì request vẫn gửi, ô ở `loading`.
- Mất mạng: tới `refresh_ms` thì ô giữ ad đang hiện; ô trống vì tải lỗi tự
  tải lại ngay khi có mạng. App không cần làm gì.
- Vừa không có ad (no-fill): ô trống thử lại sau cái dài hơn giữa
  `refresh_ms` và khoảng nghỉ còn lại (30 → 60 → 120 → 300 giây); tới
  `refresh_ms` mà chuỗi ID đang nghỉ (ô khác cùng ID vừa lỗi) thì ô giữ ad đang
  hiện, hết nghỉ mới tải lại. App không cần làm gì.
- `refresh_ms` chỉ tải lại khi màn chứa ô đang hiện: tới hạn lúc màn bị che
  (màn khác, dialog, ad toàn màn) hay app ở nền thì ô chờ, màn hiện lại mới tải.
  App không cần làm gì.
- Tự refresh của AdMob (bật cho ad unit banner trên AdMob console): nên tắt
  và dùng `refresh_ms` như base Android, để hai nền tảng chạy giống nhau. Bật cả
  hai thì banner tải lại theo cả hai. Nếu vẫn bật:
  - SDK refresh lỗi: ô giữ banner cũ (không huỷ), SDK tự thử lại ở chu kỳ sau;
    trạng thái placement vẫn `ready`, ô vẫn `loaded`.
  - App biết qua `AdsCallbacks.onFailed` / `onLoaded` với
    `event.isRefresh == true`, hoặc `AdsBanner(onRefreshFailed:, onRefreshed:)`.
    `CoreAds.bannerRefreshFailure(placement)` giữ lỗi tới lượt refresh thành
    công kế tiếp (về null).
  - Chỉ iOS báo được: plugin `google_mobile_ads` 9.3.0 bản Next-Gen trên
    Android không chuyển kết quả refresh về Dart (SDK vẫn tự refresh, lỗi thì
    vẫn giữ banner cũ, chỉ là không có callback).
- Placement có mảng `templates` (1 ad unit, mỗi màn 1 giao diện): truyền
  `template:` theo `desc` hoặc tên template, vd
  `CoreAdSlot(..., placementKey: AdKeys.nativeInapp, template: 'Màn Setting')`.
- **Thu gọn:**
  - `banner_collapsible`: collapsible banner của AdMob (chỉ `ad_ids.banner`,
    không template); base gửi `collapsible_position` cho AdMob làm hướng neo,
    không theo `bannerConfig` của app.
  - `native_as_banner_collap`: native mở rộng, thu gọn về dạng nhỏ của chính
    native đó (collapse của base).
  - Tới `refresh_ms`: ad mới hiện lại ở dạng mở rộng, kể cả khi user đã thu
    gọn (AdMob tải banner collapsible mới; native tính từ lúc native hiện).
  - `banner_collapsible`: phần bung ra nằm ngoài lớp vẽ của Flutter (Android:
    cửa sổ popup riêng; iOS: view SDK gắn vào window), nên luôn nổi trên mọi
    thứ Flutter vẽ, và SDK chỉ đóng nó khi banner bị huỷ hoặc user thu gọn.
    Package tự xử lý, app không cần viết gì:
    - bị UI Flutter khác che thì ô bỏ `AdWidget`, giữ khoảng trống đúng kích
      thước, huỷ banner; hết che thì tải banner mới (bung lại);
    - bị che là: route của ô không còn trên cùng (app mở màn khác, dialog,
      bottom sheet, menu dạng route, màn ad toàn màn của package, route đang
      pop), hoặc hit test dải banner sau mỗi frame thấy UI khác nằm trên cả 3
      điểm thử, 2 frame liên tiếp (dialog / sheet mở ở Navigator gốc khi ô nằm
      trong Navigator lồng, `OverlayEntry`);
    - banner tải xong lúc đang bị che hay app ở nền thì chờ, thấy hết che mới
      gắn ad (không tốn thêm request);
    - placement dùng chung với ô khác đang không bị che (màn mới đè lên cũng
      dùng placement này) thì ad chuyển sang ô đó, không huỷ;
    - rời màn chứa ô (Back) cũng huỷ banner;
    - inter / App Open / reward của AdMob là Activity / view controller riêng
      nên tự che được.

    Giới hạn:
    - Android: phần bung ra còn hiện một chút sau khi UI che mở: ô cần 1 frame
      (hit test: 2 lần đọc) để biết bị che, rồi SDK Next-Gen gỡ cửa sổ popup
      ngay sau khi banner bị huỷ. Đo trên emulator Android 17 và Android 9:
      khoảng 0,1–0,5 giây sau khi dialog / sheet / màn khác bắt đầu mở.
      Emulator Android 9 đang chạy chậm: cửa sổ còn tới ~2 giây, phần nhìn
      thấy mất từ trước nhưng cửa sổ trống vẫn nhận chạm tới lúc bị gỡ. iOS
      gỡ ngay.
    - UI không nhận chạm (toast `IgnorePointer`) hoặc chỉ đè một phần dải
      banner thì không tính. Ô nằm ngoài Navigator mở route (ô ở khung
      `ShellRoute` mà sheet mở trên Navigator lồng) thì không bị che: mở các
      route đó trên Navigator gốc.
    - Mỗi lần bị che tốn 1 request banner mới. `SnackBar` đè lên dải banner,
      trang bọc `IgnorePointer`, màn loading của package trước inter cũng tính
      là che.
  - `collapsible_position` (cả 2 loại) cho biết phần thu gọn nằm ở mép trên hay
    mép dưới của khung lúc mở rộng. **App phải kiểm cùng giá trị để đặt slot**
    ở đầu hay chân màn hình, để phần mở rộng bung về giữa màn và thu gọn sát
    mép màn:
  - `ads.resolve(key).collapsiblePosition == top` → slot ở đầu màn,
    `safeAreaTop: true, safeAreaBottom: false`;
  - `bottom` → slot ở chân màn;
  - `null` → placement không thu gọn, đặt theo thiết kế màn.
  - `ad_type` / vị trí có thể đổi từ web giữa phiên, nên dựng lại khi
    controller đổi (`ListenableBuilder(listenable: ads, ...)`).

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

  Màn mẫu: `example/lib/pages/scripted/anchored_banner_screen.dart`.

- **1 placement dùng ở nhiều màn:** app cứ đặt slot bình thường. Hai màn cùng
  nằm trong stack (vd My theme → Preview, cả 2 dùng `native_inapp`), các tab,
  hay dialog dùng chung placement: base tự giao ad cho chỗ ở route đang current
  (tab đang chọn), chỗ còn lại để trống đúng kích thước; quay lại thì ad trở về,
  không tải mới. Base nhận ra tab ẩn khi tab được ẩn bằng `IndexedStack`,
  `TabBarView`/`PageView` (kể cả tab keep-alive), `Offstage` + `TickerMode`
  hoặc `Visibility`. Trong lúc vuốt giữa 2 tab, ad ở lại tab cũ đến khi tab cũ
  ra hẳn khỏi màn. Nếu app tự ẩn tab theo cách khác (vd `Stack` + `Opacity`,
  dịch tab ra ngoài màn), bọc tab ẩn trong `TickerMode(enabled: false)`.
- **2 chỗ cùng hiện 1 lúc trên 1 màn** dùng chung placement (vd nhiều banner
  trong 1 danh sách): chỉ 1 chỗ có ad, chỗ kia không chiếm chỗ, debug console
  in cảnh báo `[CORE_ADS] … is shown in 2 places at once`. Muốn tất cả có ad
  thì cần placement riêng cho mỗi vị trí (hỏi team config).

## 8. Resume (quay lại app)

**Chỉ bật khi user đã xong luồng lần đầu** (Language / Onboarding, cờ
`setupCompleted` của app), như base Android: base không biết luồng đó, bật sớm
thì user xuống nền giữa Onboarding rồi quay lại cũng bị quảng cáo resume. User
mới: gọi ở lúc vào Home lần đầu; user cũ: sau khi `initialize()` xong.

```dart
if (setupCompleted) {
  ads.startResumeAds(
    navigatorKey: appNavigatorKey,
    // Màn chờ mặc định là AdLoadingView; chỉ truyền khi cần widget riêng.
    // Mặc định 5 giây; chỉ truyền khi cần khác.
    readyTimeout: AdScenarioController.defaultResumeReadyTimeout,
    // Chữ / ảnh / kiểu chữ của màn Welcome Back mặc định (tuỳ chọn). Không
    // truyền chữ thì dùng chữ có sẵn theo ngôn ngữ app.
    welcomeBackStyle: AdWelcomeBackStyle(
      title: (context) => S.of(context).welcomeBack,
      continueLabel: (context) => S.of(context).continueLabel,
    ),
    // Chỉ dùng khi on_resume có custom_ui: true và ad_type khác aoa.
    welcomeBack: (context, request) => MyWelcomeBackScreen(
      onContinue: request.onContinue, // hiện quảng cáo rồi đóng màn
    ),
  );
}
```

| `on_resume` | Base làm |
|---|---|
| `ad_type: aoa` | Hiện App Open ngay, không có màn Welcome Back |
| `custom_ui: true` + app truyền `welcomeBack` | Mở màn Welcome Back của app; nút Continue hiện quảng cáo |
| `custom_ui: false` (hoặc app không truyền `welcomeBack`) | Màn Welcome Back mặc định của base (`AdWelcomeBackScreen`, dưới) |

Màn Welcome Back mặc định (thiết kế WaveZ, sáng / tối theo
`Theme.of(context).brightness` của app):

- Phần đầu màn cao cố định 531 dp (`AdWelcomeBackScreen.headerHeight`, thiết
  kế 412 × 531): ảnh tràn lên dưới thanh trạng thái, tiêu đề "Welcome Back" và
  nút Continue đè lên đáy ảnh, trên dải chuyển màu. Chân màn là native
  `native_welcome_back` (tắt / không có ad thì không có native), cao tối đa 60%
  màn. Thừa chỗ thì để trống giữa phần đầu và native.
- Phần trên native thấp hơn 531 dp (máy nhỏ, xoay ngang): phần đầu cuộn được,
  native đứng yên ở chân màn. Mở ra ở cuối phần đầu: thấy ngay tiêu đề và nút
  Continue, phần trên ảnh bị che, kéo xuống để xem. Nút Continue cao 48,
  chữ phóng to thì nút cao theo chữ. Thử nhanh trong example: bản debug có chip
  device_preview ở trang tổng quan: "Welcome Back · sáng" / "Welcome Back ·
  tối" (đổi giao diện giả lập rồi mở ngay, lúc theme còn đang chuyển; tự bật
  Marketing user) và cỡ màn (SE, SE ngang, 320×480, chữ 200%, Máy thật). Nút
  không mở được khi chưa hết khoảng cách giữa 2 lần quảng cáo (`*_gap_ms`),
  như resume thật.
- Mở màn mới tải native chân màn và quảng cáo của Continue. Nút quay vòng
  trong lúc chờ (tối đa 3 giây); có native thì đếm ngược 3 giây (từ lúc mở
  màn, chữ "Continue (3)") mới bấm được.
- Continue (hoặc Back): hiện quảng cáo theo `ad_type` của `on_resume` nếu đã
  tải xong (không chờ thêm, không có màn loading), xong thì đóng màn.
- Tiêu đề dùng font **Fredoka** 700, nút **Nunito** 700. Hai font đi kèm
  package (SIL OFL 1.1, `assets/fonts/`), app không cần khai báo. Đổi chữ, ảnh,
  kiểu chữ qua `AdWelcomeBackStyle`.
- Chữ "Welcome Back", "Continue", "Continue (3)" có sẵn theo ngôn ngữ app (như
  `AdLoadingView`, mục 6). App dùng localization riêng thì truyền hàm lấy chữ
  theo context: `title`, `continueLabel`, `continueCountdownLabel` (nhận thêm
  số giây). Hàm chạy mỗi lần vẽ nên app đổi ngôn ngữ thì chữ đổi theo, dù
  `startResumeAds` chỉ gọi 1 lần. Tiêu đề luôn một dòng như thiết kế, chữ dài
  tự thu nhỏ cho vừa bề ngang.
- Native chân màn dùng đúng `template` (cả style trong `templates`) của
  `native_welcome_back` trong JSON: màn không đổi layout hay màu, kể cả khi
  app ở chế độ tối, và không tải lại ad khi app đổi sáng / tối lúc màn đang
  mở. Thiết kế WaveZ và base Android dùng `Big1` (media trên, icon + tiêu đề +
  sao + mô tả, nút cài đặt rộng hết ở dưới). Muốn native hợp nền tối thì khai
  template riêng có màu tối trong `templates` cho `native_welcome_back`.
- Chiều cao ô native lấy theo template gốc (`Big1`: 36% màn Android, 42% iOS,
  tối đa 60%). `media_height_dp` trong style là chiều cao tối đa của media:
  thiếu chỗ thì media co trước rồi mới thu nhỏ cả mẫu, không đẩy chữ / nút ra
  ngoài ô. Media nhỏ thì ô thu lại vừa nội dung.

Ad chưa tải sẵn lúc quay lại app với `aoa` (hoặc lúc bấm Continue ở màn của
app) thì base phủ màn `loading` và chờ tối đa `readyTimeout` (mặc định 5 giây).
Hết giờ thì đóng màn loading, user dùng app tiếp, không có quảng cáo lần này.
Lượt tải đang chạy không bị huỷ: tải xong thì ad nằm chờ (không tự bật lên) và
lần quay lại sau hiện ngay.

Quay lại app lúc mạng chưa ra internet mà chưa có ad tải sẵn thì base không mở
màn `loading` hay Welcome Back; máy còn đường mạng thì ad vẫn tải chạy nền cho
lần quay lại sau. Có ad tải sẵn thì hiện như thường.

Mọi ad của resume vừa không có ad (đang nghỉ sau no-fill) mà chưa có ad tải
sẵn thì cũng không mở gì, không gửi request; hết nghỉ thì lần quay lại sau như
thường.

App phải:

- Gọi `startResumeAds` chỉ sau `setupCompleted` (trên).
- Nếu dùng màn Welcome Back riêng (`custom_ui: true`): gắn
  `request.onContinue` vào nút Continue; muốn có native chân màn thì tự đặt
  `CoreAdSlot(AdKeys.nativeWelcomeBack)`.
- Gọi `ads.skipNextResume()` **trước** mỗi lần chủ động rời app: share, chọn
  ảnh / file, mua hàng trong app, hộp thoại xin quyền, mở Settings hệ thống,
  bật bàn phím trong Settings… để quay lại không bị quảng cáo.
- Không tự gọi App Open khi resume (base đã lo, kể cả bỏ lần mở app đầu).
  Quay lại app sau khi user bấm vào 1 quảng cáo vẫn hiện resume như thường.
- Khoảng cách: resume `aoa` theo `open_gap_ms` và `open_inter_gap_ms`;
  resume `inter`, `native_as_inter`, `inter_then_native` tính như 1 lần Inter,
  theo `inter_gap_ms` và `open_inter_gap_ms`. Như base Android,
  `inter_gap_ignore` chỉ miễn `inter_gap_ms` cho luồng kiểu Inter của chính
  placement đó (kể cả resume): vẫn chờ `open_inter_gap_ms`, không áp cho `aoa`,
  và hiện xong vẫn ghi mốc cho ad khác. App Open của Splash (`type: splash`)
  không bị khoảng cách chặn nhưng hiện xong vẫn ghi mốc.

## 9. Premium và tắt quảng cáo

- User mua Premium: `ads.setPremium(true)`; mọi slot ẩn, không còn quảng cáo
  toàn màn hình hay resume. Hết Premium: `ads.setPremium(false)`. Mở app đã là
  Premium thì truyền `isPremium: true` khi tạo controller.
- UI của app không cần kiểm Premium trước khi gọi base.

## 10. Checklist trước khi release

- [ ] Fetch Remote Config ngay khi app mở; mọi lần mở chờ fetch tối đa 5 giây
      trước `applyRemoteJson` lần đầu, quá giờ thì dùng bản lần trước, chưa có
      bản nào thì bỏ qua (vẫn `initialize()`). `applyRemoteJson` các lần sau ở
      chỗ an toàn. Không nhúng JSON mặc định vào app.
- [ ] Tên placement khai báo 1 chỗ (`AdKeys`), đúng tên web xuất; không còn
      lời gọi base nào gõ chuỗi key tại chỗ.
- [ ] Có Adjust: khởi tạo đầu tiên trong `main()` (trước mọi `await`), giữ
      attribution tới khi có controller, `adjustEnabled: true`, chuyển
      attribution vào `onAdjustAttribution` (callback và
      `Adjust.getAttribution()`); Splash
      gọi `awaitAudience` trước `applyRemoteJson` lần đầu; Premium qua
      `isPremium` / `setPremium`.
- [ ] `ads_profile: 3`: JSON có placement `native_check` (native, có
      `ad_ids.native`); muốn dùng lại ad thì truyền `nativeCheckReuseKey`.
- [ ] Splash dùng `showSplashAds` với `readyTimeout` = `splash_timeout_ms` và
      `preloadSplashFallback: !setupCompleted`; preload native cho Language /
      Onboarding.
- [ ] Language, Onboarding dựng UI theo setting; gọi đủ các placement;
      `AdKeys.nativeFullOnboarding` gọi `showOnboardingAds` với `page`; tải
      sẵn native full 1 lần lúc vào Onboarding; nút Next theo quy tắc ở mục 5
      (chờ native qua `onStatusChanged`, tối đa 3 giây; mất mạng hẳn thì ô báo
      `unavailable` ngay nên không chờ).
- [ ] Mọi chỗ chuyển màn có quảng cáo đều `await showFullscreenAds` rồi điều hướng.
- [ ] Đặt đủ slot theo bảng vị trí; không còn cảnh báo `is shown in … places at once`.
- [ ] Slot native thu gọn / collapsible banner đặt đúng đầu / chân theo
      `plan.collapsiblePosition`.
- [ ] Màn có collapsible banner: mở dialog / sheet / màn khác lúc banner đang
      bung thì banner bị huỷ, phần bung ra mất trong lúc dialog / màn đang mở;
      đóng lại thì tải banner
      mới; banner ở khung ngoài Navigator lồng thì route mở trên
      Navigator gốc.
- [ ] `startResumeAds` chỉ sau `setupCompleted`; màn Welcome Back mặc định
      (chữ đa ngôn ngữ qua `AdWelcomeBackStyle`, native chân màn `Big1`) hoặc
      màn riêng khi `custom_ui: true`; `skipNextResume` trước share / IAP / xin
      quyền.
- [ ] Bấm xem reward lúc ad chưa tải: màn chờ phủ màn rồi reward hiện; nhận
      thưởng đúng một lần.
- [ ] UMP: thử form với `ADS_CONSENT_DEBUG_GEOGRAPHY=eea` (đồng ý, từ chối,
      Manage options); Settings có mục "Privacy options" mở lại được form.
- [ ] Thử luồng khi mất mạng và khi Wi-Fi không ra internet (bản debug:
      `CoreAds.debugNetworkSimulation`): không màn chờ nào treo, ô giữ ad.
- [ ] Không còn log `REMOTE_CONFIG_ERROR` với JSON của bản phát hành.
- [ ] Bản release không bật `useTestIds`.
- [ ] core_ads dùng `google_mobile_ads` 9.3.0 (Android: GMA Next-Gen SDK
      1.7.0; iOS: SDK 13.13). App có khai `google_mobile_ads` trong
      `pubspec.yaml` của mình thì để đúng bản này. iOS dùng CocoaPods: chạy
      `pod update Google-Mobile-Ads-SDK`; dùng Swift Package Manager thì build
      lại là tự lên bản mới.
- [ ] Bản release Android build với `USE_NEXT_GEN_SDK=true` (mục 1); adapter
      mediation của app là bản dành cho Next-Gen 1.7.0.
- [ ] Android build bằng AGP 9 (R8): nếu bản release crash lúc mở app với lỗi
      `Failed to create an instance of androidx.work.impl.WorkDatabase`
      (WorkManager do Google Mobile Ads kéo vào), thêm vào `proguard-rules.pro`:
      `-keep class * extends androidx.room.RoomDatabase { <init>(); }`
      (xem [example/android/app/proguard-rules.pro](example/android/app/proguard-rules.pro)).

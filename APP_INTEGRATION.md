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
| Lấy JSON | Parse, kiểm lỗi, mặc định, giữ bản cũ khi JSON hỏng | Fetch / activate Firebase Remote Config, có JSON dự phòng đóng gói sẵn |
| Chọn bộ FULL / BASIC | Luật `ads_profile` (`AdScript.selectScenario`, `updateAudience`) | Cung cấp `isPremium`, `isMarketingUser` (Adjust), `isTestDevice` |
| Ad unit ID, waterfall, preload, cache | Có | Chỉ gọi preload đúng lúc |
| `step`, `inter_gap_ms`, `open_gap_ms`, `open_inter_gap_ms`, `inter_gap_ignore`, `fallback`, `wait_ms` | Có | Không |
| Luồng toàn màn hình theo `ad_type` | `showFullscreenAds`, `showSplashAds` | Gọi ở đâu / khi nào, điều hướng sau khi xong |
| Ad trong màn hình | `CoreAdSlot` tự chọn banner / native / collapsible, ẩn khi tắt | Đặt slot ở đâu, kích thước, chọn template theo màn |
| Template + style | Native factory Android / iOS | Không |
| Resume | Bắt quay lại app, bỏ lần mở đầu, chạy quảng cáo | Màn Welcome Back riêng (`custom_ui: true`), báo các lần rời app có chủ đích |
| UI Splash / Language / Onboarding | Chỉ parse setting | Dựng UI theo setting |
| `collapsible_position` | Gửi hướng neo cho AdMob (`banner_collapsible`); căn native thu gọn về mép trên / dưới (`native_as_banner_collap`) | Kiểm config để đặt slot ở đầu / chân màn hình |

## 1. Khởi tạo

1. Fetch + activate Remote Config, lấy chuỗi JSON quảng cáo. Luôn có 1 bản JSON
   đóng gói trong app để dùng khi chưa fetch được.
2. Xác định nhóm user:
   - `isPremium`: user Premium → không quảng cáo.
   - `isMarketingUser`: Adjust ghi nhận user từ chiến dịch. **Chưa có
     attribution thì truyền `false`** (spec: chưa rõ nguồn dùng BASIC).
   - `isTestDevice`: máy test nội bộ.
3. Tạo controller và khởi tạo:

```dart
final appNavigatorKey = GlobalKey<NavigatorState>(); // gắn vào MaterialApp

final scenario = AdScript.selectScenario(
  json,
  isPremium: user.isPremium,
  isMarketingUser: adjust.isPaidInstall,
  isTestDevice: isTestDevice,
);
final ads = AdScenarioController(
  initialScript: AdScript.parse(json, scenario: scenario),
  resolveAdUnitIds: (name, type) => googleTestIds[type]!, // chỉ dùng khi useTestIds
  useTestIds: kDebugMode && useGoogleTestIds,
  buildAdsConfig: (ids) => AdsConfig(
    environment: AdsEnvironment.production,
    adUnitIds: ids,
    consent: const AdsConsentConfig(/* UMP / ATT của app */),
    callbacks: AdsCallbacks(onPaid: logAdRevenue), // analytics của app
  ),
);
await ads.initialize();
```

   `initialize()` lỗi (thường gặp: lần cài mới mà mạng chập chờn nên xin đồng ý
   UMP không xong) thì Splash cứ đi tiếp, không có quảng cáo. Base tự thử lại
   sau 2, 4 rồi 8 giây, sau đó mỗi khi máy có mạng mới (tắt / bật mạng, đổi
   Wi-Fi / 4G); tới lượt mà app ở nền thì thử khi app quay lại. Thử lại được
   thì slot của màn đang hiện tải quảng cáo luôn, slot ở màn khác (màn nằm dưới
   trong stack, tab đang ẩn) tải khi màn đó hiện lại; không cần khởi động lại
   app. Form đồng ý vẫn hiện nếu UMP yêu cầu (user EU). User đã trả lời form,
   kể cả từ chối, thì không thử lại. Muốn tắt: `AdsConfig(...,
   retryInitOnNetworkRestore: false)`.

4. Khi Remote Config có bản mới: gọi `ads.applyRemoteJson(json, scenario: ...)`
   ở **thời điểm an toàn** (không có quảng cáo đang hiện, vd lúc mở app lần
   sau hoặc khi về màn Home). JSON hỏng thì base giữ bản cũ.
5. Đọc log `[CORE_ADS][REMOTE_CONFIG_ERROR]` trong debug console khi test
   cấu hình: placement sai bị tắt riêng, setting sai về mặc định.

## 2. Đổi nhóm user giữa phiên

Gọi lại mỗi khi 1 trong 3 thông tin đổi; base tự đổi bộ quảng cáo ngay trong
phiên (đang hiện quảng cáo toàn màn hình thì đổi ngay sau khi tắt):

```dart
await ads.updateAudience(
  isPremium: user.isPremium,
  isMarketingUser: adjust.isPaidInstall,
  isTestDevice: isTestDevice,
);
```

Các lúc cần gọi: callback attribution của Adjust về (BASIC → FULL khi
`ads_profile: 2`), user mua / hết hạn Premium, bật / tắt chế độ máy test.
Đổi bộ (hoặc nhận JSON mới) giữa phiên giữ nguyên bộ đếm `step` và mốc thời
gian của các ad toàn màn hình trước đó, nên khoảng cách vẫn tính tiếp.

## 3. Màn Splash

- Đặt `CoreAdSlot(controller: ads, placementKey: 'native_splash')` ở chân màn.
- Tải sẵn native cho màn sau (spec: native onboarding "tải sẵn từ Splash hoặc
  Language"): `ads.preloadNative('native_language')`,
  `ads.preloadNative('native_onboarding_2')`…
- Hiện quảng cáo Splash rồi mới điều hướng:

```dart
await ads.showSplashAds(
  context,
  'ads_splash',
  loading: const AdLoadingView(),
  readyTimeout: ads.script.settings.splashTimeout, // splash_timeout_ms
);
if (context.mounted) goToLanguage();
```

`splash_timeout_ms` do **app xử lý**: base không tự áp. App đọc
`ads.script.settings.splashTimeout` rồi truyền vào `readyTimeout` (hoặc phần
thời gian còn lại của màn Splash). Hết giờ thì hàm trả về, không hiện quảng cáo
Splash, app vào màn tiếp theo; ad vẫn tải tiếp ở nền. Không truyền thì hàm chờ
tới khi tải xong hoặc lỗi. Không hiện được quảng cáo thì base tự ghi
nhớ để **hiện bù 1 Interstitial** ở placement đầu tiên trong `splash_fallback`
mà user đi qua. App không cần làm gì thêm, chỉ cần các placement đó vẫn được
gọi bằng `showFullscreenAds` như bình thường.

## 4. Màn Language

UI theo `ads.script.settings`:

| Setting | App làm |
|---|---|
| `languageNextStyle` | `text`: nút chữ ở dưới; `icon`: dấu ✓ trên thanh tiêu đề |
| `languageNextDelay` | Ẩn nút xác nhận trong khoảng này sau khi mở màn |
| `languageShowLoading` | Trong lúc chờ, hiện vòng loading ở chỗ nút |

Quảng cáo:

- Lần đầu cài app: `AdsLanguageStartNative(placementKey: 'native_language',
  selectedPlacementKey: 'native_language_2', hasSelectedLanguage: ...)`. Chưa
  chọn thì hiện `native_language`, chọn 1 ngôn ngữ bất kỳ thì đổi sang
  `native_language_2`.
- Mở từ Cài đặt: `CoreAdSlot('native_language_2')`, chọn lại ngôn ngữ không đổi
  quảng cáo; thêm `CoreAdSlot('native_language_small')` ngay dưới topbar.
  Slot tự ẩn khi tắt / Premium / không tải được, danh sách ngôn ngữ đẩy lên.
- Bấm xác nhận: `await ads.showFullscreenAds(context, 'inter_language')` rồi
  sang Onboarding.

## 5. Onboarding

UI mỗi trang theo `ads.script.settings.onboardingPage(trang)` (đếm từ 1, đã
gộp ghi đè `onboarding_pages`):

| Trường | App làm |
|---|---|
| `nextStyle` | `icon`: nút icon; `text`: chữ "Next" |
| `nextDelay` | Ẩn nút Next trong khoảng này mỗi khi vào trang |
| `showDots` | Có hiện dãy chấm chỉ trang không |
| `indicatorPosition` | `above`: chấm trên nút Next; `below`: chấm dưới nút Next; `left`: cùng hàng, chấm bên trái nút Next; `right`: cùng hàng, chấm bên phải nút Next |

Và `settings.onboardingSwipe`: cho vuốt ngang chuyển trang hay chỉ bằng nút.

Quảng cáo:

- Cuối trang N: `CoreAdSlot('native_onboarding_N')` (mỗi trang 1 placement
  riêng; tắt thì không hiện gì).
- **Sau mỗi trang trừ trang cuối** (bấm Next hoặc vuốt):
  `await ads.showOnboardingAds(context, 'native_full_onboarding', page: page)`
  với `page` là số trang vừa xong (đếm từ 1), rồi mới sang trang kế. Base so
  `page` với `pages` để quyết chèn native full, không tự đếm; user vuốt lùi rồi
  đi qua trang đó lần nữa thì chèn lại. Placement onboarding không gọi bằng
  `showFullscreenAds` (báo lỗi `ArgumentError`). Nút rời trang native
  (`Next` / `X`) theo `onboarding_full_close_button`.
- Kết thúc Onboarding: `await ads.showFullscreenAds(context,
  'inter_after_onboarding')` rồi vào Home.

## 6. Quảng cáo toàn màn hình khi chuyển màn

Ở mỗi chỗ spec ghi (vd `inter_main`, `inter_inapp`, `inter_back`):

```dart
await ads.showFullscreenAds(context, 'inter_main', loading: const AdLoadingView());
if (context.mounted) navigateNext();
```

- **Luôn gọi**, kể cả khi nghĩ placement đang tắt: base tự bỏ qua theo
  `enable`, `step`, khoảng cách, `fallback`. Đừng tự đếm hay tự chặn.
- Ad chưa tải sẵn thì base tải ngay và chờ (phủ `loading`). Muốn hàm trả về
  sớm thì truyền `readyTimeout` (mặc định 0 = chờ tới khi tải xong hoặc lỗi);
  hết giờ thì bỏ qua ad lần này, ad vẫn tải tiếp để dùng cho lần sau.
  `readyTimeout` là tổng thời gian user nhìn màn loading cho tới khi có ad
  hiện: inter không về rồi chờ native cũng chỉ trong hạn đó. Native sau 1
  inter đã hiện được chờ hạn mới.
- Ad tải sẵn quá 1 giờ chưa dùng (App Open: 60 phút) thì base bỏ và tải lại,
  app không cần làm gì.
- Luôn `await` rồi mới điều hướng; kết quả `result.adShown` cho biết user có
  thấy quảng cáo không (dùng cho analytics nếu cần).
- Không gọi 2 luồng chồng nhau; base trả `fullscreen_flow_active` cho lần sau.
- Reward: tự gọi `CoreAds.showRewarded` với bước `reward` của
  `ads.resolve('reward_unlock')` khi user bấm mở khoá, trao thưởng trong
  `onRewardEarned`. Có cần xem reward để mở khoá hay không (user Premium, tắt
  quảng cáo, placement tắt, không tải được) do app quyết; base chỉ tải và hiện
  reward ad.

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
| `native_welcome_back` | Không đặt slot: đây là native hiện sau inter của luồng resume (`on_resume` dạng `inter_then_native`), base tự hiện bằng `ad_ids.native` + `template` của `on_resume` |
| `native_check` | App tự quyết vị trí (spec không mô tả) |

- Kích thước: slot tự lấy chiều cao theo template; chỉ truyền `nativeHeight`
  khi màn cần khác.
- Placement có mảng `templates` (1 ad unit, mỗi màn 1 giao diện): truyền
  `template:` theo `desc` hoặc tên template, vd
  `CoreAdSlot(..., placementKey: 'native_inapp', template: 'Màn Setting')`.
- **Thu gọn:**
  - `banner_collapsible`: collapsible banner của AdMob (chỉ `ad_ids.banner`,
    không template); base gửi `collapsible_position` cho AdMob làm hướng neo,
    không theo `bannerConfig` của app.
  - `native_as_banner_collap`: native mở rộng, thu gọn về dạng nhỏ của chính
    native đó (collapse của base).
  - Tới `refresh_ms`: ad mới hiện lại ở dạng mở rộng, kể cả khi user đã thu
    gọn (AdMob tải banner collapsible mới; native tính từ lúc native hiện).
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
        ads.resolve('banner_home').collapsiblePosition ==
        AdCollapsiblePosition.top;
    final slot = CoreAdSlot(
      controller: ads,
      placementKey: 'banner_home',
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

Bật 1 lần sau khi `initialize()` xong:

```dart
ads.startResumeAds(
  navigatorKey: appNavigatorKey,
  loading: const AdLoadingView(),
  // Mặc định 5 giây; chỉ truyền khi cần khác.
  readyTimeout: AdScenarioController.defaultResumeReadyTimeout,
  // Chỉ dùng khi on_resume có custom_ui: true và ad_type khác aoa.
  welcomeBack: (context, request) => MyWelcomeBackScreen(
    onContinue: request.onContinue, // hiện quảng cáo rồi đóng màn
  ),
);
```

| `on_resume` | Base làm |
|---|---|
| `ad_type: aoa` | Hiện App Open ngay, không có màn Welcome Back |
| `custom_ui: true` | Mở màn Welcome Back của app; nút Continue hiện quảng cáo |
| `custom_ui: false` | Màn mặc định của base (chưa có) → hiện quảng cáo ngay |

Ad chưa tải sẵn lúc quay lại app (hoặc lúc bấm Continue) thì base phủ màn
`loading` và chờ tối đa `readyTimeout` (mặc định 5 giây). Hết giờ thì đóng màn
loading, user dùng app tiếp, không có quảng cáo lần này. Lượt tải đang chạy
không bị huỷ: tải xong thì ad nằm chờ (không tự bật lên) và lần quay lại sau
hiện ngay.

App phải:

- Dựng màn Welcome Back riêng với nút Continue gắn `request.onContinue`.
  Không đặt `native_welcome_back` lên màn này: native sau inter do base hiện.
- Gọi `ads.skipNextResume()` **trước** mỗi lần chủ động rời app: share, chọn
  ảnh / file, mua hàng trong app, hộp thoại xin quyền, mở Settings hệ thống,
  bật bàn phím trong Settings… để quay lại không bị quảng cáo.
- Không tự gọi App Open khi resume (base đã lo, kể cả bỏ lần mở app đầu).
  Quay lại app sau khi user bấm vào 1 quảng cáo vẫn hiện resume như thường.
- Khoảng cách: resume `aoa` theo `open_gap_ms` và `open_inter_gap_ms`;
  resume `inter`, `native_as_inter`, `inter_then_native` tính như 1 lần Inter,
  theo `inter_gap_ms` và `open_inter_gap_ms`. Placement có tên trong
  `inter_gap_ignore` (kể cả resume, Splash `aoa`) đứng ngoài mọi khoảng cách:
  không bị chặn và không làm mốc cho ad khác.

## 9. Premium và tắt quảng cáo

- User mua Premium: `ads.updateAudience(isPremium: true, ...)`; mọi slot ẩn,
  không còn quảng cáo toàn màn hình hay resume.
- UI của app không cần kiểm Premium trước khi gọi base.

## 10. Checklist trước khi release

- [ ] Fetch Remote Config, có JSON dự phòng; `applyRemoteJson` ở chỗ an toàn.
- [ ] `isMarketingUser` lấy từ Adjust; `updateAudience` khi attribution về.
- [ ] Splash dùng `showSplashAds` với `readyTimeout` = `splash_timeout_ms`;
      preload native cho Language / Onboarding.
- [ ] Language, Onboarding dựng UI theo setting; gọi đủ các placement;
      `native_full_onboarding` gọi `showOnboardingAds` với `page`.
- [ ] Mọi chỗ chuyển màn có quảng cáo đều `await showFullscreenAds` rồi điều hướng.
- [ ] Đặt đủ slot theo bảng vị trí; không còn cảnh báo `is shown in … places at once`.
- [ ] Slot native thu gọn / collapsible banner đặt đúng đầu / chân theo
      `plan.collapsiblePosition`.
- [ ] `startResumeAds` + màn Welcome Back riêng; `skipNextResume` trước share / IAP / xin quyền.
- [ ] Không còn log `REMOTE_CONFIG_ERROR` với JSON của bản phát hành.
- [ ] Bản release không bật `useTestIds`.
- [ ] Android build bằng AGP 9 (R8): nếu bản release crash lúc mở app với lỗi
      `Failed to create an instance of androidx.work.impl.WorkDatabase`
      (WorkManager do Google Mobile Ads kéo vào), thêm vào `proguard-rules.pro`:
      `-keep class * extends androidx.room.RoomDatabase { <init>(); }`
      (xem [example/android/app/proguard-rules.pro](example/android/app/proguard-rules.pro)).

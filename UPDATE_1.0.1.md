# core_ads 1.0.1: cập nhật theo base Android 1.0.2

Kế hoạch cho bản 1.0.1 của core_ads, đối chiếu ngày 17/12/2026 với base Android
`androidbasetemplate`. Phạm vi so sánh: từ commit `fedda07` (bản 1.0.0, 09/12/2026)
tới `b3e028d`, gồm bản 1.0.2 và các commit sau đó (Next-Gen SDK 1.7.0).
core_ads hiện ở bản 1.0.0 (`pubspec.yaml`).

Mỗi mục ghi bốn phần: Android làm gì (kèm commit), core_ads hiện ra sao (kèm
file), việc cần làm, và test cần có. Làm xong mục nào thì đổi trạng thái của mục
đó và đánh dấu dòng tương ứng trong bảng tóm tắt.

Trạng thái: **chưa làm** · **đang làm** · **xong** · **chưa chốt** (cần người
dùng quyết).

## Tóm tắt

| # | Việc | Mục của bản update Android | Ưu tiên | Trạng thái |
|---|---|---|---|---|
| 1 | Xử lý offline | 3 | 1 | xong |
| 2 | Nghỉ sau no-fill | 2 | 1 | chưa làm |
| 3 | Không bỏ phí ad đã tải | 1, 2 | 2 | chưa làm |
| 4 | Màn chờ App Open dạng lớp mờ | 1 | 3 | chưa làm |
| 5 | Lên `google_mobile_ads` 9.3.0 | 6 | 3 | xong |
| 6 | Log debug thời gian chờ ad | 6 | 3 | chưa làm |
| 7 | Native co giãn theo khung | 4 | 4 | chưa làm |
| 8 | Onboarding trong example | 5 | 5 | chưa làm |
| 9 | Tài liệu: Splash chờ cấu hình | 1 | 5 | chưa làm |
| 10 | Reward tính vào khoảng nghỉ inter | (có từ trước) | - | chưa chốt |
| 11 | Màn chờ khi bấm xem reward | (có từ trước) | - | xong |
| 12 | Hạn chờ mặc định 5 giây cho luồng toàn màn | (có từ trước) | - | xong |
| 13 | iOS tự kiểm internet (Wi-Fi không ra internet) | (không có) | - | xong |
| 14 | `refresh_ms` chỉ tải lại khi màn đang hiện | (có từ trước) | - | xong |
| 17 | Android chỉ chạy Next-Gen SDK 1.7.0 | 6 | - | xong |
| 18 | Biểu tượng AdChoices ở góc trên trái (Android, iOS) | 4 | - | xong |

---

## 1. Xử lý offline

Trạng thái: **xong** (17/12/2026)

**Android** (`7fa0ef0`, `ac6ba0c`, `ce7f119`, `9f89c1c`, `3bf361a`, `4a2c0ac`):

- Hai mức kiểm mạng (`NetworkState`):
  - `hasInternet`: có mạng mặc định với `NET_CAPABILITY_INTERNET`. Dùng để quyết
    định có gửi request hay không. Chỉ chặn khi chắc chắn không có mạng (máy
    bay, tắt Wi-Fi và dữ liệu). Máy có internet mà hệ thống chưa xác nhận được
    vẫn tải bình thường.
  - `isOnline`: mạng đã được hệ thống xác nhận ra được internet
    (`NET_CAPABILITY_VALIDATED`). Dùng để thôi chờ ad: Wi-Fi không có internet
    làm SDK treo tới hết giờ chứ không báo lỗi ngay.
  - Đọc trạng thái lỗi (thiếu quyền, máy lạ) thì coi là có mạng.
- Native, inter, App Open, reward không gửi request khi mất mạng. Chỗ đang chờ
  coi như tải lỗi và đi tiếp ngay. Lần mất mạng này không tính vào khoảng nghỉ
  sau no-fill (mục 2), nên có mạng lại là tải được ngay.
- Mọi lượt chờ ad (`AdWait`: Splash, Onboarding, inter có `waitOnShow`, reward,
  màn chờ App Open) dừng khi ad đã sẵn, khi tải lỗi, khi hết giờ (đếm theo giờ
  thật) hoặc khi `isOnline` = false.
- Quay lại app lúc mất mạng mà không có ad nằm sẵn thì không mở màn chờ, cả với
  App Open lẫn Welcome Back.
- Ô banner / native thu gọn không tải lại khi mất mạng và giữ ad đang có. Timer
  hẹn lại sau `refresh_ms`, còn lệnh tải lại tay thì bị bỏ qua.

**core_ads trước khi sửa:**

- `connectivity_plus` chỉ dùng cho thử lại khởi tạo
  (`lib/src/core/init/ads_init_retry.dart`).
- Mất mạng vẫn gửi request; màn loading vẫn mở và chờ SDK báo lỗi.
- `showFullscreenAds`, `showOnboardingAds`, `showSplashAds` mặc định
  `readyTimeout = Duration.zero`, tức là chờ không giới hạn
  (`lib/src/script/ad_scenario_controller.dart`).
- Hết `refresh_ms` thì ô `clear` ad đang hiện rồi tải lại, mất mạng thì ô biến
  mất và mỗi `refresh_ms` lại gửi một request chắc chắn lỗi.

**Đã chốt với người dùng:**

- Giữ hai mức `hasInternet` / `isOnline` bên trong package; app không thấy.
- `hasInternet` trên Android lấy từ plugin của package, trên iOS từ
  `connectivity_plus` (bên Android nó trả `none` đúng khi thiếu
  `NET_CAPABILITY_INTERNET`, tức trùng `hasInternet`). Chỉ Android có code
  native mới (`isOnline` = `VALIDATED`); iOS hai mức bằng nhau (mục 13 sau đó
  thêm phần tự kiểm internet cho iOS).
- Mất mạng thì trả lỗi `offline` ngay, không chờ có mạng.
- Ô đang trống vì tải lỗi: tải ngay khi `isOnline` chuyển sang đúng, không chờ
  `refresh_ms` (Android chờ `refresh_ms`). Ô đang có ad vẫn theo `refresh_ms`.
- Ba chỗ khác Android:
  - quay lại app, có đường mạng mà chưa xác nhận, chưa có ad sẵn: không mở màn
    chờ (Android mở rồi đóng ngay), nhưng vẫn tải chạy nền cho lần sau;
  - reward: request chặn theo `hasInternet` như mọi loại ad (Android không
    gửi request khi `isOnline` sai). Lượt chờ của `showRewardAds` (mục 11)
    dừng khi `isOnline` sai, như Android;
  - banner AdMob lần tải đầu cũng bị chặn khi mất mạng (Android không chặn).

**Đã làm:**

- [x] `AdsNetwork` (`lib/src/core/network/ads_network.dart`): hai mức, báo
      listener khi đổi; chưa đọc được thì coi là có mạng. Android:
      `AdsNetworkStream.kt` (kênh `core_ads/network`, callback mạng mặc định),
      khai báo `ACCESS_NETWORK_STATE`. iOS: `connectivity_plus` (cộng phần tự
      kiểm internet ở mục 13). Chỉ theo dõi mạng thật khi `CoreAds.initialize`
      dùng SDK thật. Bật log debug thì mỗi lần trạng thái đổi log
      `network: AdsNetworkStatus(...)`.
- [x] Chặn request: `NetworkGatedAdsService` bọc service cho mọi manager, trả
      `AdFailure.offline()` (mã `offline`, mới) khi `hasInternet` sai. Áp dụng
      cả banner, tải sẵn sau khi show. Ad đã tải vẫn hiện được.
- [x] `_ReadyWait` dừng khi `isOnline` sai (kể cả khi không giới hạn thời
      gian); `_openLoadingRoute` không mở màn loading khi `isOnline` sai; chờ
      native trên màn nền cũng vậy. Kết quả `offline`; lượt tải vẫn chạy.
- [x] Resume: chưa có ad sẵn và `isOnline` sai thì không mở màn chờ / Welcome
      Back; còn `hasInternet` thì `preloadScenario` chạy nền. Welcome Back mặc
      định không chờ 3 giây khi `isOnline` sai.
- [x] Slot: `AdsNative`, `AdsBanner`, khung thu gọn của `AdsCollapsibleNative`,
      `AdsFullScreenNative` tới `refresh_ms` mà `isOnline` sai thì giữ ad, hẹn
      lại. Ô trống (`AdsNative`, `AdsBanner`) tải ngay khi có mạng lại;
      `AdsNative` ở màn bị che thì tải khi màn hiện lại. `CoreAds.clear` do app
      gọi vẫn xoá (core_ads không có lệnh tải lại tay riêng).
- [x] Giả lập debug `CoreAds.debugNetworkSimulation` (`AdsNetworkSimulation`:
      `off` / `offline` / `noInternet` treo 20 giây rồi lỗi), công tắc ở màn
      Overview của example. Test ép trạng thái bằng
      `AdsNetwork.instance.debugOverride`.
- [x] Tài liệu: `README.md` (mục Offline, mã `offline`, Public API),
      `ADS_LOAD_AND_CACHE.md` (Mất Mạng, Ô Banner / Native Khi Mất Mạng),
      `ADS_SHOW.md`, `APP_INTEGRATION.md` (mục 6, 7, 8, checklist).

**Test** (`test/ads_network_test.dart`, nhóm `offline` trong
`test/ad_widgets_test.dart`, các test mới trong
`test/ad_scenario_controller_test.dart`):

- Mất mạng: cả 6 loại ad trả `offline`, không gọi `AdsService.load`, status
  `failed`; tải sẵn sau khi show không gửi; ad tải trước vẫn hiện.
- Mạng chưa xác nhận: vẫn gửi request. Có mạng lại: tải ngay.
- Giả lập `offline` chặn request; `noInternet` treo 20 giây rồi `network_error`.
- Lượt chờ: không mở màn loading, request vẫn đi, kết quả `offline`; mạng mất
  giữa lúc chờ thì đóng loading ngay.
- Resume: mất mạng không mở gì, không gửi; mạng chưa xác nhận thì tải nền và
  lần sau hiện ngay; Welcome Back mặc định không chờ 3 giây.
- Slot: native / banner / native toàn màn / native thu gọn giữ ad khi tới
  `refresh_ms` lúc mất mạng; ô trống native / banner tải ngay khi mạng về,
  ô đã có ad thì không; native ở màn bị che tải khi màn hiện lại.

**Chạy trên máy** (example, emulator Android API 37, bản debug):

- Bật máy bay: reward và 3 ô ở Home (native thu gọn, 2 native) log
  `offline, request not sent`, không gọi SDK. Bấm thử resume: không mở màn
  nào, không gửi request.
- Tắt máy bay khi đang ở Home: cả 3 ô trống tự tải và hiện ad sau khoảng
  2 giây.
- Bật máy bay khi ô đang có ad: ô giữ ad. (Chưa chờ tới `refresh_ms` trên
  máy; phần này có test.)
- Giả lập "Wi-Fi, no internet": resume trả `nothing to show`, không mở Welcome
  Back, ad resume tải nền và treo 20 giây rồi `network_error`; luồng
  inter → native không mở màn loading, trả kết quả ngay.
- Lỗi tìm thấy khi chạy máy và đã sửa: bật/tắt máy bay vài lần thì Dart kẹt ở
  "có mạng", vì `onLost` đọc lại `activeNetwork` lúc nó còn trả mạng vừa mất.
  `AdsNetworkStream.onLost` giờ báo mất mạng luôn; chạy lại chuỗi bật/tắt thì
  đúng.

**Chạy trên máy lần 2** (17/12/2026, example bản debug):

- Android, mạng thật không được xác nhận (emulator API 37, đổi
  `captive_portal_http_url` / `https_url` / `fallback_url` /
  `other_fallback_urls` sang `127.0.0.1:9` rồi tắt / bật Wi-Fi và 4G; Wi-Fi và
  4G vẫn `INTERNET` nhưng mất `VALIDATED`, thanh trạng thái hiện Wi-Fi có
  dấu "!"):
  - app log `hasInternet: true, isOnline: false`;
  - banner Home vẫn gửi request và hiện ad (máy vẫn có internet thật);
  - INTER_HOME: không mở màn loading, luồng trả ngay; request inter vẫn đi và
    tải xong nền; bấm lần hai inter hiện ngay;
  - resume (`aoa`): không mở màn nào, App Open tải nền; bấm lần hai App Open
    hiện ngay;
  - khôi phục: xoá 4 key đã đặt (10 cài đặt mạng giống hệt lúc đầu), tắt / bật
    mạng: app log `offline` → `hasInternet: true, isOnline: false` →
    `isOnline: true`, Wi-Fi và 4G có lại `VALIDATED`.
- iOS Simulator (iPhone 17 Pro), giả lập debug:
  - `Offline`: ô banner Home không gửi request (`offline, request not sent`),
    INTER_HOME không gửi request, không mở loading, kết quả `offline`; resume
    không mở gì, không gửi request;
  - `Wi-Fi, no internet`: banner và inter vẫn gửi request (treo 20 giây rồi
    lỗi theo giả lập), INTER_HOME không chờ, kết quả `offline`.
- Chưa thử: iPhone thật mất mạng / Wi-Fi không ra internet thật (simulator
  không có chế độ máy bay và dùng mạng của máy Mac); chờ tới `refresh_ms` trên
  máy khi ô có ad (có test). Lúc thử thấy banner AdMob tự đổi mẫu dù mạng chưa
  xác nhận: đó là refresh của chính SDK AdMob (không có `START LOAD` của
  package), không phải refresh `refresh_ms` của ô.

**Hạn chế còn lại:**

- ~~iOS không phân biệt được Wi-Fi không ra internet~~: đã làm ở mục 13.
- Máy có internet mà hệ thống không bao giờ xác nhận được thì ô không refresh
  (giống Android).
- Nút Next của Onboarding không chờ native khi mất mạng: thuộc mục 8 (example).

## 2. Nghỉ sau no-fill

Trạng thái: **chưa làm**

**Android** (`9f89c1c`, `3bf361a`):

- `LoadBackoff`: khi cả chuỗi ID không ra ad, chuỗi đó nghỉ 30 → 60 → 120 → 300
  giây (mốc cuối lặp lại); tải được ad thì về 0.
- Đếm bằng đồng hồ không lùi, nên chỉnh giờ máy không ảnh hưởng.
- Khoảng nghỉ giữ theo chuỗi ID (`AdIdPool`), nên các vị trí cùng ID dùng chung
  một khoảng nghỉ. Banner AdMob giữ khoảng nghỉ theo từng ô.
- Trong lúc nghỉ: không gửi request, chỗ đang chờ coi như không có ad.
- Ô banner / native hẹn tải lại theo cái dài hơn giữa `refresh_ms` và khoảng
  nghỉ; lệnh tải lại tay bị bỏ qua khi còn nghỉ.
- Reward không nghỉ, vì người dùng tự bấm xem.

**core_ads hiện tại:** không có. Tải lỗi xong thì lần gọi sau (mở lại màn, tải
sẵn, hẹn giờ tải lại của slot) gửi lại cả chuỗi waterfall ngay
(`_loadWaterfall` trong `lib/src/services/google_ads_service.dart`).

**Cần làm:**

- [ ] Lớp `LoadBackoff` (thuần Dart, đồng hồ truyền vào được) với 30 / 60 / 120 /
      300 giây, khoá theo danh sách ID của placement.
- [ ] Chỉ tính khi waterfall ra no-fill; mất mạng (mục 1) không tính.
- [ ] Trong lúc nghỉ, load trả lỗi `AdFailure(code: 'backing_off')` ngay.
- [ ] Slot tự tải lại: hẹn theo `max(refresh_ms, thời gian còn nghỉ)`.
- [ ] Reward và rewarded interstitial không nghỉ.
- [ ] Khi đổi bộ ID (JSON mới, đổi FULL / BASIC) thì xoá khoảng nghỉ của chuỗi
      không còn dùng.

**Test:** chuỗi mốc 30 → 60 → 120 → 300 → 300; tải được thì về 0; không gửi
request trong lúc nghỉ; reward không bị chặn.

## 3. Không bỏ phí ad đã tải

Trạng thái: **chưa làm**

### 3a. Inter Splash về muộn

**Android** (`44154b7`): inter Splash về sau `splash_timeout_ms` được các vị trí
inter lặp lại (`inter_home`, `inter_inapp`) dùng trước ad của chính chúng, và lúc
đó không tải thêm. Doanh thu của lượt hiện đó tính cho ID Splash.

**core_ads hiện tại:** ad đó nằm trong cache của placement Splash tới hết hạn
(1 giờ) rồi bị bỏ.

**Cần làm:**

- [ ] Khi hiện inter ở một placement lặp lại mà inter Splash còn nằm sẵn (Splash
      đã xong), hiện ad Splash trước.
- [ ] Chốt quy tắc "placement lặp lại": Android loại các vị trí chỉ hiện một
      lần (`oneTime`: Splash, Language, sau Onboarding, resume).

### 3b. Native trong màn đã có impression bị hiện lại

**Android** (`9f89c1c`, `3bf361a`): `NativeAds.release` khi màn đóng hoặc slot
tải lại. Ad đã có impression thì huỷ. Ad chưa có impression (về lúc màn bị che
hoặc đã rời đi) thì trả về kho theo ID cho chỗ khác dùng, giữ giờ tải gốc. Trả
về kho hai lần không làm huỷ ad.

**core_ads hiện tại:**

- `CoreAdSlot` / `AdsNative` mặc định `clearOnDispose: false`
  (`lib/src/ads/native/ads_native.dart:141`).
- Ad đã gắn vào widget thì không tính hạn
  (`lib/src/ads/native/native_manager.dart:49`).
- Hệ quả: ad đã có impression nằm lại cache và được hiện lại ở lần mở màn sau,
  không có impression mới.

**Cần làm:**

- [ ] Ghi nhận impression theo placement (service đã phát `onAdImpression`).
- [ ] Widget bị huỷ: ad đã có impression thì clear để lần sau tải ad mới; chưa
      có thì giữ trong cache.

### 3c. Native toàn màn chưa có impression vẫn bị bỏ

**core_ads hiện tại:** `AdsFullScreenNative` dùng `clearOnDispose: true`
(`lib/src/ads/native/ads_full_screen_native.dart:140`), nên đóng là bỏ ad, kể cả
khi ad chưa từng hiện (user rời màn trước khi native kịp lên).

**Cần làm:**

- [ ] Chỉ clear khi đã có impression; chưa có thì giữ cho lần sau. Vẫn phải đợi
      widget huỷ hẳn rồi luồng mới trả kết quả (đã có từ bản sửa lỗi Onboarding).

### 3d. Khởi tạo lại CoreAds bỏ hết ad

**Android:** kho ad theo ID tồn tại suốt process, đổi cấu hình không xoá kho.

**core_ads hiện tại:** mỗi lần `CoreAds.initialize` (JSON mới qua
`applyRemoteJson`, `updateAudience` đổi FULL / BASIC khi attribution Adjust về
muộn) dựng repository và service mới, rồi dispose cái cũ
(`lib/src/app_ads.dart:98`). Mọi ad đã tải (inter, native, App Open tải sẵn từ
Splash) bị bỏ, kể cả khi bộ mới dùng cùng ID.

**Cần làm:**

- [ ] Giữ ad đã tải qua lần khởi tạo lại, với placement còn dùng cùng ID; chỉ bỏ
      ad của placement đã tắt hoặc đổi ID.

### 3e. Callback tải về muộn

**Android:** ad về muộn được giao qua kho; người chờ đã huỷ thì ad được trả về
kho.

**core_ads hiện tại:** chỉ native có "vé" request (`_nativeRequests`). Banner,
inter, reward, rewarded interstitial, App Open cất ad vào map khi `onAdLoaded`
mà không kiểm lượt tải còn hiệu lực
(`lib/src/services/google_ads_service.dart:383`, `553`, `602`, `700`). Hậu quả:
ad về sau `clear` / sau khởi tạo lại bị cất cho manager đã bỏ hoặc service đã
dispose (rò ad). Lần tải sau còn dispose luôn ad đó rồi gửi request mới.

**Cần làm:**

- [ ] Thêm vé request cho mọi loại ad như native.
- [ ] Ad về muộn mà placement còn dùng cùng ID thì giữ cho manager hiện tại;
      không thì dispose.

**Test cho mục 3:**

- Ad Splash về muộn được inter lặp lại hiện, không tải thêm.
- Native có impression thì lần mở màn sau tải ad mới.
- Native chưa có impression thì vẫn còn trong cache.
- `updateAudience` giữ ad cùng ID.
- Ad về sau `clear` không bị rò.

## 4. Màn chờ App Open khi quay lại app

Trạng thái: **chưa làm**

**Android** (`a439ad3`):

- Theme trong suốt: lớp đen 60% với vòng tải nhỏ ở giữa, phủ lên màn đang dùng.
  Màn bên dưới chỉ bị pause (không stop).
- Chờ tối đa 5 giây theo giờ thật; tải lỗi hết chuỗi ID thì thôi chờ.
- Ẩn lớp mờ ngay trước khi App Open hiện, để đóng ad là thấy ngay màn cũ, không
  nháy đen.

**core_ads hiện tại:** đã chờ tối đa 5 giây (`defaultResumeReadyTimeout`) và đã
dừng khi tải lỗi. Còn route chờ (`_FullscreenLoadingRoute`) thì che kín màn bằng
nền theme và widget `loading` của app.

**Cần làm:**

- [ ] Route chờ của resume `aoa` không che kín (`opaque: false`), mặc định là lớp
      đen 60% + vòng tải. App vẫn truyền `loading` riêng được.
- [ ] Gỡ lớp mờ ngay khi App Open báo đã hiện (đã có `onShown`).
- [x] Kết hợp mục 1: mất mạng mà không có ad sẵn thì không mở (đã làm ở
      mục 1).

**Test:** route không che kín; lớp mờ gỡ khi ad hiện; tải lỗi thì đóng trước 5
giây.

## 5. Lên `google_mobile_ads` 9.3.0

Trạng thái: **xong** (17/12/2026)

**Android** (`c076f6c`): Next-Gen SDK 1.6.0 → 1.7.0. Base Android dùng Next-Gen
từ bản 1.0.0.

**core_ads trước khi làm:** `google_mobile_ads: 9.0.0`, tức Android SDK 25.3.0 và
iOS SDK 13.3.

**Cần làm:**

- [x] Lên 9.3.0: Android SDK 25.5.0, iOS SDK 13.13.0, UMP Android 4.0.0 / iOS
      3.1.0. Plugin 9.3.0 có Next-Gen 1.7.0, nhưng chỉ dùng khi build với
      `--dart-define=USE_NEXT_GEN_SDK=true`. Từ mục 17 core_ads chỉ chạy
      Next-Gen trên Android, không còn SDK 25.5.0.
- [x] Đọc changelog 9.1.0 → 9.3.0 (9.1.0 đổi sang giá trị trả về null-safe), sửa
      chỗ bị ảnh hưởng.
- [x] Chạy example trên Android và iOS: banner, native, inter, App Open, reward.
      UMP chưa thử trên máy (xem dưới).

**Đã đổi:**

- `pubspec.yaml`: `google_mobile_ads: 9.3.0`.
- `ios/core_ads.podspec`: `Google-Mobile-Ads-SDK ~> 13.13`;
  `ios/core_ads/Package.swift`: `from: "13.13.0"` (cùng mức với plugin 9.3.0).
  `Package.resolved` của example tự lên GMA 13.13.0 khi build; UMP iOS vẫn
  3.1.0.
- Banner `anchoredAdaptive`: đổi `AdSize.getLargeAnchoredAdaptiveBannerAdSize`
  sang `AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize`, gom vào một
  hàm nội bộ `anchoredAdaptiveBannerAdSize`
  (`lib/src/ads/banner/anchored_adaptive_size.dart`, không export) mà cả lúc tải
  banner (`GoogleAdsService._bannerAdSize`) lẫn lúc tính chiều cao ô
  (`BannerAdConfig.googleAnchoredAdaptiveHeightForWidth`) cùng gọi. Lý do: 9.2.0 sửa
  lỗi "Large Anchored Banner Size" (PR 1495), plugin 9.0.0 lỡ tạo banner thường
  dù gọi bản large; từ 9.2.0 bản large tạo đúng banner large, cao gấp đôi. Thử
  trên emulator 1080 px: 9.0.0 cao 168 px (64 dp), 9.3.0 bản large cao 336 px
  (128 dp), đổi sang bản thường thì về lại 168 px. Base Android cũng dùng
  `getCurrentOrientationAnchoredAdaptiveBannerAdSize` (`BannerAds.kt`).
- Cờ tuổi (đã chốt 17/12/2026: đổi sang `ageRestrictedTreatment`): 9.1.0 đánh
  dấu deprecated `tagForChildDirectedTreatment` / `tagForUnderAgeOfConsent`,
  thay bằng `ageRestrictedTreatment`. `AdsRequestConfig` thêm
  `ageRestrictedTreatment` (enum `AdsAgeRestrictedTreatment`: `unspecified`,
  `teen`, `child`); 2 cờ cũ giữ lại nhưng `@Deprecated`, đổi theo bảng chuyển
  đổi của Google (`true` → `child`, `false` → `unspecified`), đặt nhiều cờ thì
  lấy mức chặt nhất (`resolvedAgeRestrictedTreatment`; Google cũng áp mức chặt
  nhất khi nhận cả hai kiểu). `GoogleAdsService.requestConfigurationFor` chỉ gửi
  `ageRestrictedTreatment` xuống SDK, không gửi 2 cờ cũ nữa. Cờ
  `tagForUnderAgeOfConsent` của UMP (`AdsConsentConfig`) là cờ riêng của form
  consent, không deprecated, giữ nguyên.
- Banner (đã chốt: giữ banner adaptive thường, không lên large, theo base
  Android). Hàm `getCurrentOrientationAnchoredAdaptiveBannerAdSize` bị plugin
  đánh dấu deprecated (khuyên dùng bản large); giữ, kèm `// ignore`. Đối chiếu
  `BannerAds.kt` của base thì sửa thêm:
  - `CoreAdSlot` mặc định `BannerAdConfig.anchoredAdaptive()` (trước là
    `BannerAdConfig.banner()`, cố định 320×50): base dùng adaptive cho mọi
    banner AdMob, cả thường lẫn collapsible. `banner_collapsible` vốn đã đổi
    sang adaptive qua `withCollapsible`. `AdsBanner` dùng trực tiếp vẫn mặc
    định 320×50.
  - Bề ngang gửi SDK làm tròn xuống và tối thiểu 320 dp như base
    (`(widthPx / density).toInt().coerceAtLeast(320)`); trước làm tròn gần
    nhất, không có mức tối thiểu.
  - Khung chờ của banner adaptive cao 60 dp như shimmer banner của base
    (`ad_banner_shimmer.xml`); trước 50.
  - Chưa làm như base (ghi lại, không đổi): base chỉ hiện banner đã tải khi
    Activity đang resumed và giữ shimmer tối thiểu một khoảng khi tải lại.
- Phần còn lại của changelog không đụng tới core_ads: null-safe ở 9.1.0 không
  gây lỗi analyze; Ad Preloading API, `isMounted` của `AdManagerBannerAd`,
  `setConsentSyncId` là API mới, core_ads chưa dùng; các sửa lỗi Next-Gen chỉ
  có tác dụng khi bật Next-Gen (từ mục 17 luôn bật).

**Test:**

- `test/banner_adaptive_size_test.dart` (5 test): cỡ adaptive gọi
  `AdSize#getAnchoredAdaptiveBannerAdSize` của plugin, không gọi bản large;
  chiều cao ô lấy từ cùng cỡ đó; bề ngang 411,9 gửi 411 (làm tròn xuống); 300
  gửi 320 (tối thiểu); ô có chiều cao cố định thì không hỏi SDK. Kiểm ngược:
  tạm đổi về bản large thì test đầu hỏng.
- `test/age_restricted_treatment_test.dart` (8 test): không đặt gì thì null;
  từng giá trị mới giữ nguyên; cờ cũ `true` → `child`, `false` →
  `unspecified`; nhiều cờ thì lấy mức chặt nhất; `requestConfigurationFor`
  chỉ gửi `ageRestrictedTreatment`, 2 trường cũ để null, `testDeviceIds` và
  `maxAdContentRating` giữ nguyên. Kiểm ngược: đảo phép so sánh mức chặt nhất
  thì 2 test hỏng.
- `test/ad_scenario_controller_test.dart`: `CoreAdSlot` của placement `banner`
  dựng `AdsBanner` với `BannerAdConfig.anchoredAdaptive()`.

**Đã kiểm:**

- `flutter analyze` package và example: sạch. `flutter test`: 321 test qua
  (sau khi đổi cờ tuổi và banner). `dart format`: không đổi gì.
- Emulator Android (SDK 25.5.0, API 37): banner collapsible (bung, thu gọn
  168 px, tải lại sau inter), Welcome Back (native chân màn, phần bung ra của
  banner bị ẩn như mục 15), inter khi quay lại app, native full screen sau inter
  (template Full1, bấm vào mở Google Play), reward (nhận thưởng 10 coins), App
  Open, Native Catalog (Big5, Tiny1). Một lần native full screen tải lỗi
  `internal_error` (SDK chỉ báo `Ad failed to load : 0`); các lần sau tải bình
  thường.
- Simulator iOS (iPhone 17 Pro, GMA 13.13.0): banner collapsible (dải thu gọn
  cao khoảng 63 pt), inter, native full screen (Full1, AdMob native ad
  validator báo không có lỗi), reward (nhận thưởng 10 coins), App Open, Native
  Catalog (Big5).
- Phần bung ra của banner collapsible với SDK mới vẫn như trước: Android nằm
  trên dialog của app, Back đóng phần bung ra; iOS nằm trên dialog của app.

- UMP (17/12/2026). Example thêm cờ `--dart-define=DEMO_CONSENT=true` (mặc
  định vẫn tắt consent) và nút "Privacy options" ở Overview
  (`CoreAds.isPrivacyOptionsRequired` / `showPrivacyOptionsForm`). Chạy với
  `ADS_CONSENT_DEBUG_GEOGRAPHY=eea`, `ADS_CONSENT_RESET=true`:
  - Android (emulator API 37, UMP 4.0.0): UMP trả `status=required`, form GDPR
    test của Google hiện lúc mở app. "Do not consent" → `obtained`,
    `canRequestAds=true`, TCF ghi `gdprApplies=1`, không có Purpose consent.
    "Consent" → `PurposeConsents=11111111111`, ad tải và hiện (Welcome Back,
    inter khi quay lại app, native sau inter). "Privacy options" mở lại form;
    "Manage options" → "Confirm choices" (tắt hết) → `PurposeConsents` toàn 0,
    native toàn màn tải mới vẫn có ad test (Google trả ad hạn chế khi còn
    legitimate interest). Form là cửa sổ trong `MainActivity`, không mở
    Activity mới, nên không bị tính là app vào nền.
  - iOS (simulator iPhone 17 Pro, UMP 3.1.0, plugin 9.3.0): form GDPR hiện đúng
    (cách hiện form mới theo `UIScene` của plugin 9.2.0 chạy được). Bấm
    "Consent" thì UMP hỏi ATT ngay sau đó (log `ATT owned by UMP:
    status=denied`), xong mới khởi tạo SDK. "Privacy options" mở lại form,
    "Do not consent" đóng form; banner `banner_home` tải được sau đó (banner
    adaptive rộng bằng ô). Luồng Welcome Back → inter → native sau inter chạy
    bình thường.
  - Ghi nhận: mỗi lần khởi tạo lại giữa phiên (`updateAudience` /
    `switchScenario`, `applyRemoteJson`) package gọi lại `requestConsent`.
    Có `ADS_CONSENT_RESET=true` thì form hiện lại mỗi lần (đã thấy khi bấm
    "Marketing user"); bản thường chỉ hỏi lại UMP, form chỉ hiện khi UMP yêu
    cầu. Hành vi có từ trước, không đổi; README và `APP_INTEGRATION.md` đã ghi.

**Chưa kiểm:**

- UMP trên máy thật (cần `ADS_CONSENT_TEST_DEVICE_IDS`), vùng
  `regulated_us_state`, form không tải được (mất mạng lúc mở app).
- Banner thường (`banner`) adaptive trên Android: mới thấy trên iOS; trên
  Android mới thấy banner collapsible (vốn đã adaptive).
- Next-Gen SDK: làm ở mục 17.
- Máy thật Android / iOS.

## 6. Log debug thời gian chờ ad

Trạng thái: **chưa làm**

**Android** (`0ee5acb`, `2c449c7`): chỉ ở bản debug, ghi:

- thời điểm Splash chuyển màn;
- lúc Onboarding hiện Next: đã chờ bao lâu, `next_delay_ms`, native xong chưa, có
  mạng không.

**core_ads hiện tại:** không có log thời gian chờ.

**Cần làm:**

- [ ] Chỉ khi `kDebugMode`: mỗi lần màn chờ đóng, ghi placement, thời gian chờ
      (ms), kết quả (hiện ad / hết giờ / tải lỗi / mất mạng / đang nghỉ) và có
      mạng không.
- [ ] Dùng chung tiền tố log `[CORE_ADS]` để lọc.

## 7. Native co giãn theo khung

Trạng thái: **chưa làm**

**Android** (`034520c`, `3d176e0`, `2eb89b3`):

- `TemplateScale` (hàm thuần): mọi số dp / sp của mẫu là cỡ ở khung rộng 360dp.
  - Tỉ lệ = min(rộng khung, cạnh ngắn màn) / 360, kẹp 0,7–1,5; chữ ≥ 9sp.
  - Mẫu Full co theo cả chiều cao (chuẩn 640dp).
  - Khung cao cố định mà còn tràn thì co thêm, mỗi lượt ít nhất 3%; chỉ to lại
    khi còn trống hơn 8%.
  - Media đã ở mức sàn 120dp thì không tính vào phần co.
  - Padding viền thẻ theo cạnh ngắn của thẻ (chuẩn 300dp), không dưới 50%.
- `TemplateScaler`: trước mỗi lần vẽ, nhân lại mọi kích thước từ giá trị gốc:
  cỡ view, margin, padding, chữ, bo góc, media, sao. Áp trước lượt đo đầu (bộ
  kiểm tra của AdMob xét lượt này). Style của config cũng được nhân.
- `AdFitFrame` thêm `fill`, `minMediaDp`, `minScale`, `ctaShare`.
- `AdMediaFrame` không cao hơn chỗ cha cấp, ảnh `FIT_CENTER`. Trước đây media 1:1
  tràn khỏi NativeAdView và AdMob báo "assets outside native ad view".
- Full1 / 3 / 4: hàng nút đè lên media.
- Collap dạng lớn cao tối đa 75% màn.
- AdChoices chừa chỗ theo từng mẫu; Tiny1 có ô AdChoices riêng.
- Native màn Language không chiếm quá 40% màn.

**core_ads hiện tại:** native chỉ co media xuống tối thiểu 120dp, thiếu chỗ thì
đáy ad bị cắt. Style có `media_height_dp` / `cta_height_dp` cố định có thể vượt
ô. Giới hạn này đang được ghi trong `README.md` và `APP_INTEGRATION.md`.

**Cần làm:**

- [ ] Chép `TemplateScale` / `TemplateScaler` sang Kotlin
      (`android/src/main/kotlin/com/quanganh/core_ads/`) và Swift
      (`ios/core_ads/Sources/core_ads/`).
- [ ] Cập nhật media, Full1/3/4, Collap 75%. Góc AdChoices và ô AdChoices của
      Tiny1 đã làm ở mục 18; khi chép `TemplateScaler` thì thêm phần hạ lề
      trên khi góc trống (`balanceChoicesTop`).
- [ ] `AdsLanguageStartNative`: native không quá 40% màn.
- [ ] Shimmer co theo cùng tỉ lệ.
- [ ] Bỏ đoạn "đáy ad bị cắt" trong tài liệu.

**Test:** test thuần cho hàm tỉ lệ (như `TemplateScaleTest` bên Android); chạy
màn xem mẫu của example ở máy dọc, máy ngang và tablet; không còn cảnh báo
"assets outside native ad view".

## 8. Onboarding trong example

Trạng thái: **chưa làm**

Package chỉ đọc setting Onboarding, giao diện là của app, nên chỉ sửa example
(`example/lib/pages/scripted/intro_screen.dart`).

**Android** (`ff16d30`, `13708bf`, `33ce4f6`, `d9a2bb1`, `14c42c5`, `4a2c0ac`):

- Chấm chỉ trang và nút Next nằm trong từng trang.
- Chữ Next nằm trên native, sát phải, đúng design "Button text".
- Next chưa hiện thì giữ chỗ (INVISIBLE thay vì GONE), để lúc hiện không làm
  minh hoạ co lại, tiêu đề và chấm nhảy lên.
- Next chỉ hiện khi xong cả hai việc:
  - `next_delay_ms`;
  - native của trang đã hiện / chắc chắn không có / hết 3 giây tính từ lúc vào
    trang. Mất mạng thì không chờ native.
- SDK chưa sẵn sàng không tính là "không có quảng cáo": chờ tối đa 3 giây.

**Cần làm:**

- [ ] Example làm theo các điểm trên; nút Next không nhảy khi native tải xong
      hoặc bị ẩn.

## 9. Tài liệu: Splash chờ cấu hình

Trạng thái: **chưa làm**

**Android** (`3a4b43c`): Splash chờ cấu hình quảng cáo (tối đa 5 giây) rồi mới đọc
`ads_splash` / `splash_timeout_ms`. Lần cài đầu chưa có bản lưu, đọc sớm thì
Splash chạy theo cấu hình trống.

**core_ads:** đây là việc của app (fetch Remote Config rồi gọi
`applyRemoteJson`).

**Cần làm:**

- [ ] `APP_INTEGRATION.md` mục Splash: lần cài đầu chờ fetch Remote Config (tối
      đa 5 giây) rồi mới gọi `showSplashAds`.

## 10. Reward tính vào khoảng nghỉ inter

Trạng thái: **chưa chốt**

Khác biệt có từ trước, không thuộc bản update này: Android ghi mốc khoảng nghỉ
inter khi reward hiện xong không lỗi (`RewardAds`), còn core_ads không ghi
(`lib/src/ads/rewarded/reward_manager.dart`). Cần chốt có làm theo Android hay
không.

## 11. Màn chờ khi bấm xem reward

Trạng thái: **xong** (17/12/2026)

Người dùng yêu cầu thêm, không thuộc bản update Android.

**Android** (`BaseActivity.showReward`, `RewardAds.kt`,
`dialog_reward_loading.xml`): reward chỉ tải khi user bấm. Chưa có ad thì mở
dialog chờ tối đa 15 giây (`REWARD_WAIT_MS`), nút Huỷ; tải lỗi hoặc mất mạng
thì dialog đổi sang "Tải thất bại" với nút Thử lại. Kết quả REWARDED / SKIPPED /
UNAVAILABLE.

**core_ads trước khi sửa:** không có luồng reward. App tự `resolve`, tự
`CoreAds.load` (không có màn chờ) rồi `CoreAds.showRewarded`.

**Đã chốt với người dùng:** màn chờ phủ toàn màn như luồng inter, không dùng
dialog, không có nút Huỷ / Thử lại. Không cần thêm chữ mới: màn chờ mặc định là
`AdLoadingView` ("Loading ad", đã dịch 67 ngôn ngữ).

**Đã làm:**

- [x] `AdScenarioController.showRewardAds(context, key, onRewardEarned:,
      loading:, readyTimeout:)` (`lib/src/script/ad_scenario_controller_reward.dart`),
      trả `AdRewardResult` (`status`: `rewarded` / `skipped` / `unavailable`,
      `failure`). Getter `AdScenarioPlan.reward`.
- [x] Ad có sẵn thì hiện ngay. Chưa có thì tải và phủ `loading` (mặc định
      `AdLoadingView`), Back không đóng; chờ tối đa 15 giây
      (`defaultRewardReadyTimeout`), dừng khi tải lỗi, hết giờ (`not_ready`)
      hoặc `isOnline` sai (`offline`). Mạng chưa ra internet thì không mở màn
      chờ. Lượt tải không bị huỷ, lần bấm sau hiện ngay.
- [x] Màn chờ nằm dưới ad tới khi ad phủ app (app rời `resumed`) hoặc lần hiện
      kết thúc. Không đổi interface `AdsService` / `AdsRepository` (đường show
      reward không có `onShown` như inter).
- [x] Giữ cờ `_flowActive`: không chạy chồng với luồng toàn màn khác
      (`fullscreen_flow_active`). Không bị `step` / khoảng nghỉ chặn, không ghi
      mốc khoảng nghỉ (mục 10 chưa chốt). Placement không phải reward thì
      `ArgumentError`.
- [x] Example: nút Show reward ở màn Config v2 cases dùng `showRewardAds`.
- [x] Tài liệu: `README.md` (mục Rewarded ads), `APP_INTEGRATION.md` (mục 6,
      checklist), `ADS_SHOW.md`, `ADS_LOAD_AND_CACHE.md`.

**Test** (`test/reward_flow_test.dart`, 11 test): ad có sẵn hiện ngay; chưa có
thì phủ màn chờ, Back không đóng, màn chờ còn tới khi ad phủ app; màn chờ đóng
khi show xong; tải lỗi; chờ tối đa 15 giây và lần bấm sau hiện ngay; mạng chưa ra
internet; mất mạng giữa lúc chờ; reward_inter; placement tắt; không chạy chồng
luồng; placement không phải reward.

**Chạy trên máy** (example, emulator Android API 37, bản debug, màn Config v2
cases): bấm Show reward khi chưa có ad thì "Loading ad" phủ màn ngay, khoảng
6 giây sau ad reward lên (màn chờ đóng lúc app chuyển `inactive`). Xem đủ, đóng
ad: về thẳng màn cũ, không thấy màn chờ nháy lại, kết quả `rewarded`, đếm thưởng
1 lần. Bật máy bay: không mở màn chờ, `unavailable (offline)`. Chưa chạy trên
iOS; chưa thử trên máy thật trường hợp hết 15 giây (có test).

## 12. Hạn chờ mặc định 5 giây cho luồng toàn màn

Trạng thái: **xong** (17/12/2026)

Người dùng yêu cầu thêm. Android chờ inter (`INTER_WAIT_MS`) và native Onboarding
(`NATIVE_WAIT_MS`) 3 giây; core_ads trước đây mặc định `Duration.zero` (chờ
không giới hạn) cho `showFullscreenAds` và `showOnboardingAds`. Người dùng chốt
5 giây.

- [x] `AdScenarioController.defaultFullscreenReadyTimeout` = 5 giây, mặc định
      `readyTimeout` của `showFullscreenAds` (inter, native_as_inter,
      inter_then_native, aoa) và `showOnboardingAds`. Truyền `Duration.zero`
      vẫn chờ không giới hạn.
- [x] Không đổi: `showSplashAds` (0, app truyền `splash_timeout_ms`), resume
      (5 giây), Welcome Back mặc định (3 giây), `showRewardAds` (15 giây).
- [x] Test (`test/ad_scenario_controller_test.dart`, nhóm `default wait of 5
      seconds`): inter và native Onboarding chưa tải thì màn loading còn ở
      4,9 giây, đóng ở 5 giây, kết quả `not_ready`, lượt tải vẫn chạy.
- [x] Tài liệu: `README.md`, `APP_INTEGRATION.md` (mục 6), `ADS_SHOW.md`.

## 13. iOS tự kiểm internet (Wi-Fi không ra internet)

Trạng thái: **xong** (17/12/2026)

Người dùng yêu cầu thêm; base Android không có (Android đọc
`NET_CAPABILITY_VALIDATED` của hệ thống). iOS không cho app biết mạng có ra
internet không (`NWPathMonitor` chỉ báo có đường mạng), nên trước đây trên iOS
`isOnline` = `hasInternet`: Wi-Fi không ra internet / bắt đăng nhập thì màn
chờ đợi tới hết `readyTimeout`, ô banner / native vẫn refresh.

- [x] `lib/src/core/network/ads_internet_check.dart`:
  - `checkInternetReachable`: GET `http://captive.apple.com/hotspot-detect.html`
    (địa chỉ iOS dùng để phát hiện Wi-Fi bắt đăng nhập), hạn **1 giây** tính cả
    DNS, kết nối, trả lời. Ra internet khi trả 200 và có chữ "Success". Lỗi
    mạng, quá hạn, chuyển hướng, trang khác là không ra; lỗi không phải lỗi
    mạng thì coi là có (không chặn quảng cáo vì không kiểm được).
  - `AdsIosNetworkSource`: `hasInternet` theo `connectivity_plus`, `isOnline`
    theo lần kiểm gần nhất.
- [x] Lúc kiểm: bắt đầu nghe; mỗi khi đường mạng đổi (bỏ qua sự kiện trùng);
      kiểm trượt thì thử lại sau 2, 4, 8, 16, 30 giây rồi mỗi 30 giây tới khi
      qua hoặc đường mạng đổi (đăng nhập Wi-Fi xong không làm đường mạng đổi),
      ngừng khi app vào nền (`hidden` / `paused`); app quay lại (`resumed`)
      mà lần trước trượt hoặc lần qua gần nhất cũ hơn 30 giây. Kết quả của lần
      kiểm cũ (trước khi đường mạng đổi) bị bỏ.
- [x] Lỗi rõ ràng (DNS, kết nối, chuyển hướng, trang khác) là không ra ngay.
      Quá hạn lúc đang có mạng thì kiểm lại ngay 1 lần; quá hạn 2 lần liên
      tiếp mới là không ra. Lý do: chạy simulator thấy lần kiểm đầu ngay sau
      khi cài app mất 1692 ms (app đang khởi động, DNS chưa có sẵn) và bị tính
      là không ra internet, 2 giây sau thử lại qua trong 152 ms; trong khoảng
      đó Splash sẽ bỏ ad. Wi-Fi treo (chỉ quá hạn) nhờ vậy phát hiện sau
      khoảng 2 giây thay vì 1 giây.
- [x] Đang kiểm thì giữ giá trị cũ: mới mở app là có mạng (Splash không bỏ ad
      vì chưa kiểm xong; Wi-Fi không ra internet thì lượt chờ dừng khi kiểm
      xong, tối đa khoảng 1 giây), vừa có mạng lại sau khi mất là chưa ra
      internet.
- [x] `AdsNetwork.start(logger:)`: iOS dùng nguồn mới; `CoreAds.initialize`
      truyền logger theo `enableDebugLogs`, mỗi lần kiểm log
      `network check: ... (x ms)`. Android không đổi.
- [x] Test: `test/ads_ios_network_test.dart` (11 test, đồng hồ giả: lúc kiểm,
      thử lại, đổi đường mạng, mất / có mạng lại, không kiểm được, quay lại
      app, vào nền, quá hạn 1 lần / 2 lần, lỗi rõ ràng) và
      `test/ads_internet_check_test.dart` (6 test, server cục bộ: trang
      Success, trang đăng nhập, chuyển hướng, không trả lời trong hạn là
      `timedOut`, cổng đóng).
- [x] Tài liệu: `README.md` (Offline), `APP_INTEGRATION.md` (mục 6),
      `ADS_LOAD_AND_CACHE.md`.

**Chạy trên máy** (example, iOS Simulator iPhone 17 Pro, bản debug): mở app
thì log `network check: internet reachable (421 ms)` rồi SDK khởi tạo bình
thường. Về màn chính 32 giây rồi mở lại: kiểm lại, 437 ms. Mở lại sau 13 giây:
không kiểm. Lần chạy sau ngay khi cài lại app: lần kiểm đầu 1692 ms, bị tính
không ra internet (đã sửa như trên). Sau khi sửa: mở lạnh 3 lần, lần kiểm đầu
467 / 513 / 438 ms, đều qua. Chưa thử Wi-Fi không ra internet thật (simulator
dùng mạng của máy Mac), chưa chạy trên iPhone thật.

**Hạn chế:**

- Mạng chậm tới mức 2 lần kiểm liền nhau đều quá 1 giây thì bị coi là không ra
  internet tới lần thử lại qua (2, 4, 8... giây sau): trong lúc đó luồng toàn
  màn không chờ ad chưa tải, ô không refresh. Request ad vẫn gửi.
- Request kiểm đi bằng `HttpClient` của Dart, không theo proxy HTTP cài trong
  iOS; mạng bắt buộc qua proxy thì kiểm trượt dù ad vẫn tải được.

## 14. `refresh_ms` chỉ tải lại khi màn đang hiện

Trạng thái: **xong** (17/12/2026)

Tìm thấy khi chạy example: `AdsBanner` hẹn `Timer(refreshRate)` từ lúc tải
xong và chỉ kiểm widget còn trên cây, nên banner ở màn bị màn khác che, hay app
đang ở nền (Android: timer của Dart vẫn chạy), vẫn gửi request. Emulator: app
vào nền 14:44:23, banner `banner_test_collapsible` (30 giây) vẫn tải lại lúc
14:44:46. Khung thu gọn của `AdsCollapsibleNative` cũng vậy (đọc code). Base
Android (`BannerSlotReloader`, dùng cho banner, `native_as_banner`, native
thu gọn) tới hạn lúc màn chưa `RESUMED` thì chờ, `onResume` thì tải ngay.

- [x] `lib/src/ads/ad_host_showing.dart`: `isAdHostShowing(context)` (app
      `resumed`, route trên cùng, ticker bật, không `Offstage`), tách từ
      `AdsNative` (hành vi `AdsNative` không đổi).
- [x] `AdsBanner`: tới hạn lúc màn không hiện thì đánh dấu, màn hiện lại (route
      lên trên cùng / ticker bật qua `didChangeDependencies`, app `resumed` qua
      `WidgetsBindingObserver`) thì tải ngay; vẫn giữ quy tắc mất mạng (giữ ad,
      hẹn lại). Ô trống có mạng lại lúc màn ẩn cũng chờ màn hiện.
- [x] `AdsCollapsibleNative` lúc thu gọn: như trên, màn hiện lại thì tải native
      mới và mở rộng.
- [x] Không đổi: `AdsNative` (đã kiểm hiển thị, ẩn rồi hiện thì đếm lại đủ
      `refreshRate`, khác base là tải ngay), `AdsFullScreenNative` (bị che
      thì hẹn lại sau `refreshRate`).
- [x] Test (`test/ad_widgets_test.dart`, nhóm `refresh chỉ khi màn đang hiện`,
      5 test): banner bị che / app ở nền, ô banner trống có mạng lại lúc bị
      che, native thu gọn bị che / app ở nền. Tạm cho `isAdHostShowing` luôn
      đúng (như code cũ) thì cả 5 test trượt.
- [x] Tài liệu: `README.md`, `ADS_LOAD_AND_CACHE.md` (mục Refresh Chỉ Khi Màn
      Đang Hiện), `APP_INTEGRATION.md`.

**Chạy trên máy** (emulator Android, example bản debug, bộ cấu hình full):
banner `banner_test_collapsible` tải 14:53:34, app vào nền 14:53:41, tới hạn
lúc 14:54:04 không tải. Mở lại 14:54:27: kịch bản `on_resume` mở Welcome Back
rồi inter rồi native toàn màn đè lên, banner vẫn chờ. Đóng native toàn màn,
màn banner hiện lại: tải ngay lúc 14:55:45. Chưa thử: iOS (app ở nền bị treo
nên timer không chạy, chỉ còn trường hợp màn bị che), native thu gọn trên máy
(có test).

Ghi nhận thêm (không sửa ở mục này):

- Mỗi lần refresh, `CoreAds.clear` báo tải lại placement nên widget gọi `load`
  2 lần; `BannerManager.load` gộp lượt trùng nên chỉ 1 request (log chỉ 1
  `START LOAD`).
- Phần bung ra của banner AdMob collapsible ở màn dưới nổi đè lên Welcome Back
  (che native và nút Continue) tới khi bấm thu gọn: sửa ở mục 15.

---

## 17. Android chỉ chạy Next-Gen SDK 1.7.0

Trạng thái: **xong** (18/12/2026)

**Android:** base Android chỉ dùng Next-Gen (12 file dùng lớp Next-Gen, không
file nào dùng SDK cũ; `play-services-ads` bị loại khỏi mọi module), lên 1.7.0
ở `c076f6c`.

**Đã chốt** (18/12/2026): core_ads chỉ hỗ trợ một kiểu là Next-Gen 1.7.0 trên
Android. Mediation là việc của tầng app, package không khai adapter nào.

**core_ads trước khi làm:** native factory Kotlin dùng lớp SDK cũ
(`com.google.android.gms.ads.nativead.NativeAd`, `NativeAdView`, `MediaView`);
plugin 9.3.0 mặc định build SDK cũ 25.5.0.

**Đã đổi:**

- Kotlin native (`CoreAdsNativeFactories.kt`, `NativeAdLayouts.kt`,
  `NativeAdStyle.kt`, `NativeCollapsibleState.kt`, `NativeAdDesign.kt`): dùng
  lớp `com.google.android.libraries.ads.mobile.sdk.nativead.*`. Chỗ khác API:
  - Next-Gen không có setter `mediaView` hay `setNativeAd`:
    `NativeAdElements.bind` gán các view asset rồi gọi
    `root.registerNativeAd(ad, mediaView)`. `root.mediaView` chỉ đọc được sau
    lệnh này, nên `NativeAdStyle` vẫn chạy sau `bind`.
  - `MediaView.imageScaleType` (property) thay `setImageScaleType`; đặt lại
    `FIT_CENTER` sau khi gắn ad vì SDK tạo ImageView lúc gắn (như base).
  - `mediaContent` luôn khác null: ad không có media nhận ra qua việc không có
    video lẫn ảnh chính, khi đó ẩn `MediaView`.
  - Native collapsible: plugin giữ đúng view factory trả về, nên vẫn dựng lại
    trong cùng `NativeAdView` rồi `registerNativeAd` lại (base thay view gốc,
    Flutter không làm được).
- `android/build.gradle`: task `coreAdsRequireNextGenSdk` chạy trước
  `preBuild`, đọc `dart-defines`; thiếu `USE_NEXT_GEN_SDK=true` thì dừng build
  với thông báo nêu tên cờ, thay vì lỗi biên dịch khó hiểu.
- `example/android/settings.gradle.kts`: `gradle.beforeProject` tự thêm cờ vào
  `dart-defines`, chạy example từ IDE không cần tham số.
- Tài liệu: `README.md` (mục "Android: Next-Gen SDK only", Production
  Checklist, factory tự đăng ký), `APP_INTEGRATION.md` (mục 1, checklist).

**Test:**

- `flutter analyze` (package, example) sạch; `dart format` không đổi file nào;
  `flutter test` 339 pass. Phần Kotlin không có unit test (như trước).
- Build:
  - có cờ: APK có `com.google.android.libraries.ads.mobile.sdk.MobileAds`,
    không có `com.google.android.gms.ads.AdView`;
  - không cờ, không có đoạn trong settings: dừng ở
    `:core_ads:coreAdsRequireNextGenSdk` với thông báo;
  - example không cờ: build được nhờ đoạn trong settings, APK vẫn là Next-Gen.
- Emulator (sdk_gphone16k arm64, Android 17), request gửi
  `afma-sdk-a-v1.7.0`, `request_agent=Flutter-GMA-9.3.0`:
  - Splash (native + inter), Welcome Back, App Open khi quay lại app,
    inter → native toàn màn, reward (nhận thưởng đúng 1 lần): hiện và có
    impression;
  - native: Native Catalog Big2, UI gallery Tiny1, Small2: đủ asset, media
    `FIT_CENTER`;
  - native collapsible: thu gọn dựng lại trong cùng `NativeAdView`, view mới
    nhận click (đã register), chỉ 1 impression;
- AdChoices: không thấy biểu tượng trên native test ad, cả với Next-Gen lẫn
  bản build SDK cũ từ HEAD (Tiny1, Big1, cùng emulator), nên không phải do đổi
  SDK. Base Android đặt `setAdChoicesPlacement(TOP_LEFT)` và có ô
  `AdChoicesView` riêng cho Tiny1; đã làm theo ở mục 18.

**Chưa kiểm:**

- iOS: không đổi, không chạy lại;
- máy thật Android; Android 7–9;
- mediation (tầng app);
- paid event với Next-Gen (test ad chưa bắn);
- AdChoices trên ad thật;
- Native UI gallery: các mẫu Full, Collap, Card, Language mới xem qua đường
  Splash / Welcome Back / native toàn màn, chưa mở từng mẫu.

---

## 18. Biểu tượng AdChoices ở góc trên trái (Android, iOS)

Trạng thái: **xong** (18/12/2026)

**Android** (`d81abe1`, `034520c`, BASE_GUIDE mục native):

- Request đặt `setAdChoicesPlacement(TOP_LEFT)`: góc trên phải để cho nút X /
  Next / thu gọn.
- `AdChoicesCorner.reserve`: dời padding của root vào lớp nội dung để biểu
  tượng nằm sát góc thẻ; padding trên tối thiểu 16dp, trừ khi phần tử đầu là
  media (biểu tượng đè lên góc media).
- Tiny1 có ô `AdChoicesView` 16dp riêng, sát mép trên, giữa cột chữ và CTA (CTA
  cách 4dp).
- Full2: nhãn "Ad" dời sang `marginStart="32dp"`.
- Base không dùng cờ `USE_NEXT_GEN_SDK`: app Kotlin khai thẳng `ads-mobile-sdk`
  và loại `play-services-ads` trong `build.gradle.kts` gốc.

**core_ads:**

- Nhánh Next-Gen của `google_mobile_ads` 9.3.0 bỏ qua
  `NativeAdOptions.adChoicesPlacement` (`FlutterAdLoader.loadNativeAd` chỉ đặt
  video options), nên mẫu tự đặt `AdChoicesView` và gán cho `NativeAdView`
  trước khi gắn ad. iOS làm giống vậy (`GADAdChoicesView`) cho hai nền tảng đi
  cùng một đường, không cần truyền tuỳ chọn từ Dart.
- `AdChoicesCorner` (Kotlin, Swift): chọn chỗ theo mẫu:
  - ô cạnh CTA: Tiny1 và dải thu gọn có nút chữ (Android: Collap1 / Collap3
    thu gọn; iOS: cả ba dải thu gọn vì đều là dải nút chữ);
  - góc thẻ, nội dung lùi: mẫu có hàng thông tin / chữ / CTA ở đầu (Small,
    Big không mở đầu bằng media, LanguageStart2, Collap3 mở rộng; iOS thêm
    Collap2 mở rộng). Mẫu cao cố định (Small; Android thêm LanguageStart) lấy
    phần lùi vào lề dưới: trên 16, dưới 10, ô Flutter không đổi chiều cao. Mẫu
    kéo đầy ô (Big, Expanded) giữ lề dưới, media co lại;
  - góc thẻ, không lùi: media ở đầu, Card1, Tiny2 (icon căn giữa nằm dưới góc),
    Full.
- Full2–4 (iOS: Full1–5 có nhãn): nhãn "Ad" cách trái 32 thay cho 12.
- iOS: thẻ bo góc vốn cắt nội dung theo góc bo và vẽ viền trên mọi view con,
  nên ô ở góc bị cắt một góc và bị đường viền chạy qua. `CoreAdsNativeAdView`
  (lớp con của `NativeAdView`, chỉ khi có ô ở góc): cắt bằng mask hình thẻ cộng
  ô AdChoices, viền vẽ ở lớp dưới cùng. Như Android: biểu tượng đè lên góc bo
  và nằm trên viền; phần ngoài thẻ vẫn bị cắt.
- Style: `card_padding_dp` áp trước, phần chừa góc áp sau nên không bị ghi đè;
  iOS bỏ qua ràng buộc của ô AdChoices khi áp `card_padding_dp`.
- Tài liệu: `README.md` (mục Native), `APP_INTEGRATION.md` (mục 1: factory
  riêng; mục 7). `ADS_SHOW.md`, `ADS_LOAD_AND_CACHE.md` không đổi (không liên
  quan luồng show / load).

**Test:**

- `flutter analyze` (package, example) sạch; `dart format` không đổi file nào;
  `flutter test` 339 pass (không đổi Dart). Kotlin / Swift không có unit test
  (như trước); build APK debug và app iOS simulator đều qua.
- Emulator Android (Next-Gen 1.7.0), đọc khung view bằng `uiautomator dump`:
  - Tiny1: ô 16dp sát mép trên dòng, cách chữ 8dp, CTA cách 4dp;
  - Small1: ô ở góc thẻ, nội dung lùi 16dp, lề dưới 10dp, thẻ vẫn 136dp;
  - Big1 (media đầu): ô ở góc, không lùi; Big3, LanguageStart2, Collap3 mở
    rộng: nội dung lùi 16dp;
  - Tiny2: ô ở góc, icon bắt đầu dưới ô; Full2: ô ở góc, nhãn "Ad" ở 32dp, nút
    X góc phải;
  - Collap1 mở rộng → thu gọn trong cùng view: chỉ còn ô cạnh CTA, không crash.
- Simulator iOS (iPhone 17 Pro, SDK 13.13), tô màu tạm ô AdChoices để thấy vị
  trí (đã gỡ): Tiny1, Small1, Full2, LanguageStart2, Collap3 mở rộng → thu gọn
  → mở rộng lại: vị trí đúng; ô ở góc đủ hình vuông, nằm trên viền; thẻ vẫn bo
  góc và có viền. AdMob native ad validator: "No implementation issues found".

**Chưa kiểm:**

- Biểu tượng thật: ad test không vẽ AdChoices trên cả Android lẫn iOS (base ghi
  như vậy), chỉ thấy với ad thật;
- máy thật, iPad, máy ngang;
- style có `card_padding_dp` / `card_corner_dp` khác mặc định;
- mẫu chưa mở riêng: Small2–5, Big2/4–9, LanguageStart1, Card1, Full1/3–5,
  Collap2 (đã kiểm theo nhóm trên một mẫu đại diện).

---

## Không cần làm trong package

- **Đã có:**
  - Hiện lỗi không ghi khoảng nghỉ (Android `44154b7`): core_ads chỉ ghi khi hiện
    thành công (`markShown` trong `interstitial_manager.dart`,
    `app_open_manager.dart`).
  - Gỡ hẹn giờ khi ad về sớm (Android `ec9c898`): `_ReadyWait` đã huỷ hẹn giờ
    trong `finally`.
- **Không áp dụng cho Flutter:**
  - Khởi tạo SDK khi Android khôi phục app sau khi process chết, bỏ qua Splash
    (Android `7bd1e00`): Flutter chạy lại từ `main()`, app đi lại luồng mở app
    như bình thường.
  - Callback của `NativeAds.request` luôn đến ở lượt sau của main thread
    (Android `1a4413a`): lỗi riêng của RecyclerView.

## Ngoài phạm vi 1.0.1

- Không còn mục nào: Next-Gen SDK trước đây ghi ở đây, nay đã làm ở mục 17.

## Trước khi phát hành 1.0.1

- [ ] `pubspec.yaml`: `version: 1.0.1`.
- [ ] `CHANGELOG.md`: thêm mục 1.0.1 (tiếng Anh, tóm tắt từ file này). Ghi rõ
      thay đổi phá vỡ: Android bắt buộc build với `USE_NEXT_GEN_SDK=true`
      (mục 17).
- [ ] Cập nhật `README.md`, `APP_INTEGRATION.md`, `ADS_LOAD_AND_CACHE.md`,
      `ADS_SHOW.md` theo các mục đã làm.
- [ ] `flutter analyze` sạch, `flutter test` pass, `dart format` không đổi file
      nào.
- [ ] Chạy example trên Android và iOS: có mạng, mất mạng, Wi-Fi không ra
      internet, máy ngang.

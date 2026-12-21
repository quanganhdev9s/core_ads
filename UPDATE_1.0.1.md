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
| 2 | Nghỉ sau no-fill | 2 | 1 | xong |
| 3 | Không bỏ phí ad đã tải | 1, 2 | 2 | chưa làm |
| 4 | Màn chờ App Open dạng lớp mờ | 1 | 3 | chưa làm |
| 5 | Lên `google_mobile_ads` 9.3.0 | 6 | 3 | xong |
| 6 | Log debug thời gian chờ ad | 6 | 3 | chưa làm |
| 7 | Native co giãn theo khung | 4 | 4 | chưa làm |
| 8 | Onboarding trong example | 5 | 5 | xong |
| 9 | Tài liệu: Splash chờ cấu hình | 1 | 5 | xong |
| 10 | Reward tính vào khoảng nghỉ inter | (có từ trước) | - | xong |
| 11 | Màn chờ khi bấm xem reward | (có từ trước) | - | xong |
| 12 | Hạn chờ mặc định 5 giây cho luồng toàn màn | (có từ trước) | - | xong |
| 13 | iOS tự kiểm internet (Wi-Fi không ra internet) | (không có) | - | xong |
| 14 | `refresh_ms` chỉ tải lại khi màn đang hiện | (có từ trước) | - | xong |
| 15 | Màn ad toàn màn nằm trên cùng (phần bung ra của banner collapsible, Navigator lồng); Back thì đóng phần bung ra | (không có) | - | xong (gộp vào mục 16) |
| 16 | Phần bung ra của banner collapsible nằm trên dialog / màn app tự mở | (không có) | - | xong (huỷ banner + hit test) |
| 17 | Android chỉ chạy Next-Gen SDK 1.7.0 | 6 | - | xong |
| 18 | Biểu tượng AdChoices ở góc trên trái (Android, iOS) | 4 | - | xong |
| 19 | Package tự nhận diện user từ quảng cáo và máy test (`native_check`) | (có từ trước) | - | xong |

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

Trạng thái: **xong** (21/12/2026; đã chạy trên emulator Android, chưa chạy
iOS). Đã chốt không tính `network_error` (xem cuối mục).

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

**core_ads trước khi sửa:** không có. Tải lỗi xong thì lần gọi sau (mở lại màn,
tải sẵn, hẹn giờ tải lại của slot) gửi lại cả chuỗi waterfall ngay
(`_loadWaterfall` trong `lib/src/services/google_ads_service.dart`).

**Khác Android:**

- Tính vào khoảng nghỉ: waterfall lỗi với `no_fill`, `invalid_request`,
  `internal_error`. Android tính mọi lượt lỗi đã gửi request; core_ads không
  tính `network_error`, hết giờ, lượt bị huỷ, để ô trống vẫn tải ngay khi có
  mạng lại (đã chốt ở mục 1).
- Banner dùng chung khoảng nghỉ theo chuỗi ID như native (Android giữ theo từng
  ô).
- `CoreAds.clear` do app gọi vẫn xoá như khi mất mạng (mục 1); core_ads không
  có lệnh tải lại tay riêng để bỏ qua.

**Lỗi tìm thấy khi làm:** `_mapAdError` đọc mã lỗi theo kiểu Android cho cả
iOS. iOS đánh số khác (`GADErrorCode`: 0 invalid request, 1 no fill, 2 network,
3 server error, 9 mediation no fill, 11 internal), nên no-fill trên iOS bị ghi
thành `invalid_request`. Đã sửa: `adLoadErrorCode`
(`lib/src/services/ad_error_codes.dart`) đổi theo nền tảng. Mã Android lấy từ
`LoadAdError.ErrorCode` của Next-Gen SDK 1.7.0 (0 internal, 1 invalid request,
2 network, 3 no fill), giữ như cũ. Đây là thay đổi app có thể thấy (mã lỗi iOS
trong `onFailed` / analytics), cần ghi vào CHANGELOG.

**Đã làm:**

- [x] `LoadBackoff` và `AdsLoadBackoff` (`lib/src/core/load/load_backoff.dart`):
      30 / 60 / 120 / 300 giây, đồng hồ `Stopwatch` (test thay bằng
      `debugNow`), khoá theo loại ad + danh sách ID.
- [x] `NetworkGatedAdsService.load`: mất mạng → `offline`; đang nghỉ →
      `AdFailure.backingOff()` (mã `backing_off`, mới), không gọi SDK; ghi kết
      quả từng lượt vào `AdsLoadBackoff`. Reward và rewarded interstitial không
      nghỉ.
- [x] `CoreAds.loadBackoffRemaining(placement)` (API mới). `CoreAds.initialize`
      bỏ khoảng nghỉ của chuỗi không còn trong cấu hình mới, giữ chuỗi còn
      dùng; `CoreAds.dispose` bỏ hết.
- [x] Slot: `AdsNative` tải lỗi thì thử lại sau `max(refresh_ms, còn nghỉ)`,
      tới hạn mà còn nghỉ thì hẹn lại. Tới `refresh_ms` mà chuỗi đang nghỉ thì
      giữ ad, hẹn lại lúc hết nghỉ: `AdsNative`, `AdsBanner`, khung thu gọn của
      `AdsCollapsibleNative`, `AdsFullScreenNative`.
- [x] Luồng (`AdScenarioController`): không mở màn `loading` cho inter / App
      Open / `fallback: skip` đang nghỉ; không mở màn nền native dưới inter và
      không chờ native trên màn nền khi native đang nghỉ hoặc đã tải lỗi (inter
      vẫn hiện, `nativeLoadFailure` = `backing_off`); resume không mở màn chờ /
      Welcome Back khi mọi ad đang nghỉ và chưa có ad sẵn. Lý do: route mở rồi
      đóng ngay vẫn bị observer của app đếm, màn nền còn khoá chiều xoay.
- [x] Sửa mã lỗi iOS (trên).
- [x] Tài liệu: `README.md` (Backoff After No Fill, `backing_off`, Public API),
      `ADS_LOAD_AND_CACHE.md` (Nghỉ Sau No-Fill, Ô Banner / Native Khi Đang
      Nghỉ Sau No-Fill), `ADS_SHOW.md`, `APP_INTEGRATION.md` (mục 6, 7, 8).

**Test** (`test/load_backoff_test.dart`, nhóm `nghỉ sau no-fill` trong
`test/ad_widgets_test.dart`):

- Mốc 30 → 60 → 120 → 300 → 300; tải được thì về 0; còn nghỉ giảm theo đồng hồ.
- Banner, inter, native, App Open: no-fill thì lượt sau trả `backing_off`,
  không gọi `AdsService.load`; hết nghỉ thì gửi lại, lỗi tiếp nghỉ 60 giây.
- Reward / rewarded interstitial không bị chặn; lỗi mạng, mất mạng, lượt bị
  huỷ, mã hết giờ không tính; `invalid_request`, `internal_error` có tính.
- Placement cùng chuỗi ID dùng chung; khác loại ad thì không.
- `loadBackoffRemaining`; khởi tạo lại giữ / bỏ đúng chuỗi; `dispose` bỏ hết.
- Mã lỗi Android / iOS.
- Luồng: inter đang nghỉ không mở route nào, không gửi request; inter rồi
  native với native đang nghỉ thì inter hiện, không mở màn nền; App Open và
  `fallback: skip` đang nghỉ không mở route; resume `aoa` / `inter` đang nghỉ
  không mở gì.
- Slot: native thử lại lúc hết nghỉ (`refresh_ms` 7 giây, nghỉ 30 giây); native,
  banner, native toàn màn, native thu gọn giữ ad khi tới hạn lúc đang nghỉ.
- Đã thử bỏ từng chỗ sửa (14 chỗ): test đều bắt được.

**Chạy trên máy** (21/12/2026, emulator Pixel 10 Pro, Android 17, Next-Gen SDK
1.7.0; example ở bộ FULL qua nút Marketing user):

- ID sai trên Android **không ra `no_fill` / `invalid_request` mà ra
  `network_error`** (mã 2). Server trả HTTP 400 với
  `ca-app-pub-3940256099942544/1111111111`, HTTP 403 với ID banner dùng cho
  native (`.../6300978111`); `invalid-ad-unit-id` cũng ra `network_error`. Theo
  luật hiện tại, core_ads không nghỉ với ID sai, còn base Android (tính mọi lượt
  lỗi đã gửi request) thì có nghỉ.
- Để chạy được luồng nghỉ, đã tạm tính cả `network_error` trong `_noAdCodes`,
  tạm đổi ID native của example sang ID sai; chạy xong đã trả lại cả hai.

Log `[App Ads]` (bỏ bớt dòng):

```
10:28:49 inter_test_native_full.native_inter: no ad (network_error), backing off 30s
10:28:54 inter_test_native_full.native_inter: no ad last time, backing off 25s more, request not sent
10:29:21 ... waterfall index=0 START LOAD ...            (hết 30 giây: gửi lại)
10:29:21 inter_test_native_full.native_inter: no ad (network_error), backing off 60s
10:29:38 inter_test_orientation.native_inter: no ad last time, backing off 44s more, request not sent
10:30:19 on_resume.native_inter: no ad last time, backing off 3s more, request not sent
10:30:19 native_welcome_back.native: no ad last time, backing off 3s more, request not sent
10:30:51 on_resume.native_inter: no ad (network_error), backing off 120s
10:31:31 native_test_collap_bottom.native_collap: no ad last time, backing off 80s more, request not sent
10:32:51 native_test_collap_bottom.native_collap: no ad (network_error), backing off 300s
```

Kết quả:

- [x] Mốc 30 → 60 → 120 → 300 giây đúng thứ tự; trong lúc nghỉ không gửi
      request (`request not sent`, không có `START LOAD`).
- [x] Mọi placement native dùng chung chuỗi ID (`native_inter` của các luồng,
      `native_welcome_back`, `native_collap`) chịu chung một khoảng nghỉ.
- [x] Inter → native (`inter_test_orientation`) khi native đang nghỉ: inter
      hiện, không có màn nền native; đóng inter thì về thẳng màn trước.
- [x] Resume `inter_then_native`: Welcome Back mở, ô native dưới màn để trống
      (`native_welcome_back` không có `refresh_ms` nên không thử lại); bấm
      Continue thì inter hiện; native sau inter tải lại vì vừa hết nghỉ, lỗi
      tiếp thì nghỉ 120 giây; đóng inter không hiện native.
- [x] Ô native thu gọn `native_test_collap_bottom` (`refresh_ms` 30 giây) vào
      màn lúc còn nghỉ 80 giây: không gửi request, thử lại đúng lúc hết nghỉ
      (10:32:51), không theo mốc 30 giây.

**Chưa thử trên máy:**

- Ô đang có ad giữ ad khi tới hạn lúc chuỗi đang nghỉ: cần chuỗi tải được rồi
  mới lỗi; example dùng chung một ID cho mọi native. Đã có test widget.
- Tải được thì về 0: đã có test.
- iOS: mã lỗi iOS mới kiểm bằng test theo bảng mã của SDK.

**Đã chốt với người dùng (21/12/2026): không tính `network_error`**, giữ như
trên. Lý do:

- Bước kiểm trước khi gửi request chỉ chặn khi `hasInternet` sai (chắc chắn
  mất mạng). `isOnline` sai (Wi-Fi không ra internet, bắt đăng nhập) vẫn gửi,
  nên `network_error` còn gồm lỗi mạng thật: Wi-Fi không ra internet, mạng rớt
  giữa lúc request đang chạy.
- Tính lỗi đó thì hỏng quyết định ở mục 1 (ô trống tải ngay khi `isOnline` về
  đúng): lượt tải lúc có mạng lại bị chặn `backing_off`; ô có `refresh_ms` chờ
  hết nghỉ, ô không có `refresh_ms` trống tới khi mở lại màn. Mạng xấu kéo dài
  đẩy khoảng nghỉ lên 300 giây cho mọi placement cùng chuỗi ID.
- Cái được chỉ rơi vào ID sai / chặn quảng cáo: lỗi về dưới 1 giây, ô vốn
  trống; request không tới AdMob thì không ảnh hưởng match rate (lý do gốc của
  khoảng nghỉ bên Android).
- ID sai bắt lúc QA qua log debug (`code=network_error` ngay sau `START LOAD`
  khi mạng bình thường); đã ghi vào `ADS_LOAD_AND_CACHE.md` và `README.md`.
- Phương án đã cân nhắc, không làm: chỉ tính `network_error` khi lúc lỗi
  `isOnline` đúng.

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

Trạng thái: **xong** (21/12/2026)

Giao diện Onboarding là của app. Logic nút Next cũng để app làm (quyết định
21/12/2026): app biết placement có bật không (`resolve(key).isEnabled`) rồi
nghe trạng thái native của ô. Package chỉ thêm những gì app không tự biết
được.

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

**Đã làm:**

- [x] Package: `CoreAdSlot(onStatusChanged:)` báo `AdSlotStatus`:
      - `pending`: chưa dùng được, như `onPending`;
      - `loading`;
      - `loaded`;
      - `shown`: native vào vùng nhìn thấy;
      - `unavailable`: tắt / thiếu / Premium / tải lỗi / mất mạng / đang nghỉ.

      Báo ngoài lượt build nên app `setState` được
      (`lib/src/widgets/core_ad_slot.dart`).
- [x] Package: `showOnboardingAds` lúc quảng cáo chưa dùng được (đang khởi tạo,
      hoặc khởi tạo lỗi và đang chờ thử lại) thì chờ khởi tạo tối đa 3 giây
      rồi mới tải, như `SDK_WAIT_MS` của `OnboardingAdFragment`:
      - lần chờ này nằm trong `readyTimeout`, trên màn `loading` của app;
      - hết giờ vẫn chưa dùng được thì bỏ qua trang;
      - mất mạng thì không chờ.

      Code ở `_loadOnceInitialized`, `ad_scenario_controller_fullscreen.dart`.
- [x] Example (`example/lib/pages/scripted/intro_screen.dart`) làm lại theo
      Android:
      - `PageView`; chấm và Next nằm trong từng trang. Kiểu `icon` là nút dài ở
        cuối trang, xếp theo `indicator_position`. Kiểu `text` là một hàng
        trên native, chấm trái, Next phải.
      - Next giữ chỗ khi chưa hiện; chờ native thì có vòng xoay ở chỗ nút.
      - Next hiện ở max(`next_delay_ms`, min(native có kết quả, 3 giây)).
        Native có kết quả là `shown` hoặc `unavailable`, như `onShown` /
        `onUnavailable` của Android; `loaded` chưa tính (ad chưa nằm trên màn).
      - Mạng chỉ tính qua trạng thái ô (quyết định 21/12/2026: native đang tải
        thì Next phải chờ). Mất mạng hẳn: không gửi request, ô báo
        `unavailable` ngay, Next chỉ chờ `next_delay_ms`. Wi-Fi không ra
        internet: request vẫn gửi, Next chờ native như thường. **Khác Android**:
        `awaitReveal` không chờ native khi mạng chưa `VALIDATED`, dù request
        vẫn gửi. Vì vậy không thêm API mạng cho app; hai mức `hasInternet` /
        `isOnline` vẫn nằm trong package (mục 1).
      - Trang đã hiện Next thì quay lại hiện ngay. Chỉ vuốt được khi Next của
        trang đang xem đã hiện. Vuốt tới cũng chèn native toàn màn như bấm
        Next.
      - Native trang N đã hiện thì tải trước native trang N + 1. Ô native giữ
        tối thiểu 120 khi trang có native.
- [x] Tài liệu: `README.md` (CoreAdSlot, `showOnboardingAds`, Settings),
      `APP_INTEGRATION.md` (mục 5: quy tắc Next; mục 7: trạng thái ô; mục 10).

**Kiểm tra:**

- `test/core_ad_slot_status_test.dart` (5 test):
  - pending → loading → loaded → shown, có `setState` trong callback;
  - tải lỗi → unavailable;
  - placement tắt → unavailable, không tải;
  - Wi-Fi không ra internet → vẫn gửi request, ở loading;
  - mất mạng hẳn → unavailable, không gửi request.
- `test/onboarding_native_flow_test.dart` (3 test):
  - khởi tạo xong trong 3 giây thì native hiện;
  - quá 3 giây thì bỏ trang, `not_ready`, không tải;
  - mất mạng thì không chờ.
- `flutter test`: 394 test qua; `flutter analyze` (package và example) sạch.
- Chạy example trên emulator `Pixel_10` (emulator-5554, Android 17):
  - trang không có native hiện Next ngay;
  - trang có native: vòng xoay ở chỗ nút, Next hiện khi native về (~1 giây),
    chấm không nhảy;
  - vuốt từ trang 2 mở native toàn màn, đóng thì vào trang 3;
  - trang 4 kiểu chữ đúng bố cục;
  - vuốt lùi hiện Next ngay;
  - giả lập Offline (bản đầu, còn dùng `isOnline`): Next hiện sau 5 ms.
- Sau khi bỏ `isOnline` (Next theo trạng thái ô), chạy lại trên emulator
  `Pixel_10_Pro` (emulator-5556, Android 17), nạp lại cấu hình trước mỗi lần để
  lượt tải là request thật:
  - mạng thường: vòng xoay, Next sau 1395 ms khi native về (`loaded`);
  - giả lập Wi-Fi không ra internet: request vẫn gửi, ô ở `loading`, Next sau
    3026 ms (hết 3 giây, native vẫn đang tải);
  - giả lập Offline: không gửi request, ô báo `unavailable`, Next sau 236 ms
    (lúc trang trượt vào, ô được dựng và lượt tải bị chặn).
- Thử `next_delay_ms` khác 0 trên emulator-5556 (đặt tạm `next_delay_ms` của
  trang 2 qua `onboarding_pages`, chụp liên tục, rồi trả config về như cũ):
  - delay 2000, mạng thường: native về trước, không có vòng xoay, Next sau 2004 ms;
  - delay 500, mạng thường: vòng xoay từ 0,5 giây, Next sau 1772 ms khi native về;
  - delay 2000, Wi-Fi không ra internet: vòng xoay từ 2 giây, Next sau 3006 ms,
    native vẫn đang tải;
  - delay 5000, Wi-Fi không ra internet: không có vòng xoay, Next sau 5046 ms.
- Còn hai điểm, chưa sửa:
  - Lệch base Android: example coi native xong ở `loaded`, Android chờ
    `onShown`. Ở lần delay 500, Next hiện lúc `loaded` (1772 ms), native được
    vẽ ở khoảng giây 2,6.
  - Khi native về, khung chờ biến mất trước khi native được vẽ, ô trống khoảng
    0,3–0,6 giây. Có lần ô đã báo `shown` mà vẫn còn trống.
- Chưa chạy trên iOS.

## 9. Tài liệu: Splash chờ cấu hình

Trạng thái: **xong** (21/12/2026)

**Android** (`3a4b43c`): **mọi lần mở app**, Splash chờ fetch Remote Config của
lần mở đó xong (thành hay lỗi), tối đa 5 giây, rồi mới đọc `ad_type` của
`ads_splash`, `splash_timeout_ms` và native chân Splash. Thời gian chờ trừ vào
thời gian tối thiểu của Splash; fetch chạy song song từ lúc app mở nên thường
không phải chờ thêm. Quá giờ thì dùng bản lưu lần trước. Lần cài đầu chưa có
bản lưu, đọc sớm thì Splash chạy theo cấu hình trống.

**core_ads:** đây là việc của app (fetch Remote Config rồi gọi
`applyRemoteJson`), package không đổi code. Nếu app gọi `showSplashAds` trước
`applyRemoteJson` thì script còn trống: hàm trả về ngay, `splashTimeout` là giá
trị mặc định, không ghi bù `splash_fallback` (chỉ ghi khi placement đang bật),
tải sẵn native không tải gì. Với core_ads, chờ ở mọi lần mở còn tránh được việc
áp bản cũ rồi vài giây sau áp bản mới: `applyRemoteJson` lúc đó khởi tạo lại
CoreAds và bỏ ad đã tải (mục 3d).

**Cần làm:**

- [x] `APP_INTEGRATION.md`:
  - mục 1 bước 1: mọi lần mở, bắt đầu fetch ngay khi app mở, chờ tối đa 5 giây
    trước `applyRemoteJson` lần đầu; lỗi / quá giờ thì dùng bản Firebase đã
    activate lần trước; kèm đoạn code mẫu;
  - chuỗi rỗng (chưa có bản nào): bỏ qua `AdScript.selectScenario` và
    `applyRemoteJson`, vẫn `initialize()`. `selectScenario('')` báo
    `FormatException`, nên đoạn code bước 3 bọc trong `if (json.isNotEmpty)`;
  - bước 5: bản về sau 5 giây áp ở chỗ an toàn; chưa áp bản nào thì vẫn phải
    truyền `scenario`;
  - mục 3 (Splash): các bước chạy sau khi đã chờ cấu hình, gọi sớm thì ra sao;
  - checklist mục 10.
- [x] `README.md` (tiếng Anh): mục "Remote Config ad script" (đoạn chờ cấu hình,
      code mẫu bọc chuỗi rỗng) và mục "Splash".

**Test:** chỉ sửa tài liệu, không đổi code package hay example.

- `flutter test test/ad_scenario_controller_test.dart`: 67 pass. File này có
  sẵn test đúng luồng tài liệu mô tả: script trống → `initialize()` thành công →
  `applyRemoteJson` thiếu `scenario` lỗi `scenario_required` → có `scenario`
  thì khởi tạo lại với ID mới.
- Đọc code: `AdScript.selectScenario('')` báo `FormatException` (`_body` trong
  `ad_script.dart`); `showSplashAds` chỉ gọi `markSplashAdMissed` khi
  `plan.isEnabled` (`ad_scenario_controller.dart`).
- Chưa chạy thử: đoạn code Firebase trong tài liệu (example không dùng
  Firebase).

## 10. Reward tính vào khoảng nghỉ inter

Trạng thái: **xong** (21/12/2026; đã chốt làm theo Android)

Khác biệt có từ trước, không thuộc bản update này: Android ghi mốc khoảng nghỉ
inter khi reward hiện xong không lỗi (`RewardAds`: `if (recordsGap(error))
AdGapGate.recordInterstitialShown()` trong `onClosed`), còn core_ads không ghi.

**Android:** reward là quảng cáo toàn màn nên tính vào khoảng cách như inter:
xem xong sang màn sau không bị inter chèn ngay. Ghi lúc đóng, kể cả user đóng
sớm không nhận thưởng; hiện lỗi thì không ghi. Mốc Interstitial cũng chặn App
Open theo `open_inter_gap_ms`. Bản thân reward không bị khoảng cách chặn.

**Đã đổi:**

- `FullscreenAdController.markShown`: `rewarded` và `rewardedInterstitial` ghi
  cùng mốc với Interstitial.
- `RewardManager.show`, `RewardedInterstitialManager.show`: hiện xong không lỗi
  (service trả kết quả lúc ad đóng) thì gọi `markShown`. Ghi ở tầng manager nên
  cả `CoreAds.showRewarded` gọi thẳng cũng tính, như `RewardAds` của Android.
- `inter_gap_ignore`: core_ads đã có quy tắc "đứng ngoài mọi khoảng cách, bất kể
  ad type, không làm mốc cho ad khác", nên áp luôn cho reward:
  `_configForScript` thêm `<key>.reward`, `<key>.reward_inter` vào
  `ignoredInterstitialPlacementKeys`. Android không xét `inter_gap_ignore` khi
  ghi mốc (kể cả với inter); thực tế danh sách này chỉ có Splash / Language /
  Onboarding nên không khác kết quả.
- Tài liệu: `README.md` (Rewarded ads, mục khoảng cách), `APP_INTEGRATION.md`
  mục 6 (Reward), `ADS_SHOW.md` (Cooldown), doc của `showRewardAds`.

**Test:**

- `test/can_show_test.dart`, 4 test mới: reward hiện xong chặn inter theo
  `inter_gap_ms` và App Open theo `open_inter_gap_ms`, reward tiếp theo vẫn hiện
  được; rewarded interstitial cũng ghi; hiện lỗi không ghi; reward nằm trong
  danh sách bỏ qua không ghi.
- `test/ad_scenario_controller_test.dart`: 3 chỗ kiểm
  `ignoredInterstitialPlacementKeys` thêm `<key>.reward`, `<key>.reward_inter`.
- Chạy trên đúng bản commit (`094ba97` cộng riêng thay đổi của mục này, xuất
  ra thư mục tạm vì cây làm việc đang có thay đổi dở của mục 19, lúc đó
  `ad_scenario_controller_test.dart` chưa biên dịch được): `flutter test` 360
  pass, `flutter analyze` sạch, `dart format` không đổi file nào.
- Chưa chạy trên máy.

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

## 15. Màn ad toàn màn nằm trên phần bung ra của banner collapsible

Trạng thái: **xong** (gộp vào mục 16, 18/12/2026)

> **Cập nhật 18/12/2026:** cách ẩn ở native mô tả bên dưới đã gỡ (lý do ở
> mục 16). Nay màn ad toàn màn của package mở lên thì route của banner bị đè,
> `AdsBanner` huỷ banner collapsible, đóng màn thì tải banner mới (mục 16).
> Phần còn lại của mục này là lịch sử.

Yêu cầu: màn ad toàn màn của package (native toàn màn, Welcome Back) phải nằm
trên cùng như inter / App Open / reward của AdMob. Tìm thấy ở mục 14: trên
Android, phần bung ra của banner AdMob collapsible là một `PopupWindow` (cửa sổ
con `APPLICATION_PANEL`) nằm trên cửa sổ của `MainActivity`; mọi route Flutter
vẽ trong cửa sổ `MainActivity` nên popup đè lên Welcome Back (che native và nút
Continue) và native toàn màn (che media, tiêu đề, phần lớn nút INSTALL). Inter /
App Open / reward là `AdActivity` riêng nên che được popup. Base Android không
bị vì Welcome Back và native toàn màn là Activity riêng (`WelcomeBackActivity`,
`NativeBreakActivity`).

Cách đã thử rồi bỏ: gỡ `AdWidget` của banner collapsible khi route của nó bị
che. Trên emulator `AdView` rời cây view nhưng popup vẫn còn: SDK không tự đóng
popup khi `AdView` rời cửa sổ.

- [x] Android `AdPopupWindows.kt`: ẩn các cửa sổ con của cửa sổ Activity chạy
      Flutter có view của SDK Google Mobile Ads (view gốc `INVISIBLE`: không vẽ,
      không nhận chạm, banner giữ trạng thái bung / thu gọn), hiện lại khi được
      gọi. Trong lúc ẩn quét lại mỗi 300 ms để ẩn cả popup bung ra sau. Không
      đụng popup của Activity khác (so token cửa sổ cha). Android 10+ dùng
      `WindowInspector`; 7–9 đọc `WindowManagerGlobal.mViews` (reflection, lỗi
      thì không ẩn gì).
- [x] `CoreAdsPlugin`: channel `core_ads/fullscreen_layer` (`hideAdPopups` /
      `showAdPopups`), `ActivityAware` để biết Activity chạy Flutter.
- [x] Dart `lib/src/ads/fullscreen_ad_layer.dart`: `FullscreenAdLayer` đếm số
      màn ad toàn màn đang mở; màn đầu tiên mở thì ẩn, màn cuối cùng đóng thì
      hiện. iOS không gọi gì. Bọc trang của `_FullscreenLoadingRoute`,
      `_NativeBreakRoute` và route Welcome Back (cả màn riêng của app qua
      `welcomeBack:`).
- [x] Test: `test/fullscreen_ad_layer_test.dart` (4 test: ẩn / hiện, mở chồng
      chỉ ẩn 1 lần, iOS không gọi, thiếu phía nền tảng không lỗi); thêm kiểm
      tra vào 3 test của `test/ad_scenario_controller_test.dart` (native toàn
      màn `native_as_inter`, Welcome Back mặc định, màn loading khi quay lại
      app). Tạm bỏ lệnh ẩn thì 5 test trượt (2 test iOS / thiếu nền tảng vẫn
      qua, đúng như mong đợi).
- [x] Back rời màn có banner collapsible đang bung: phần bung ra từng nổi
      trên màn trước (emulator, màn Collapsible cases), vì `AdsBanner` mặc định
      giữ banner trong cache khi rời màn và SDK chỉ đóng phần bung ra khi banner
      bị huỷ (refresh thì popup cũ mất, popup mới thay vào). Sửa: banner
      collapsible (`config.collapsible`) luôn xoá khỏi cache khi widget cuối
      cùng dùng placement rời đi (`ads_banner.dart`, `_clearsOnDispose`), như
      base Android huỷ `AdView` khi đóng Activity. Quay lại màn thì tải banner
      mới.
- [x] Test: `test/ad_widgets_test.dart`, nhóm `banner collapsible rời màn` (3
      test: pop thì xoá, màn dưới còn dùng placement thì chờ, banner thường
      vẫn giữ). Tạm bỏ điều kiện collapsible thì 2 test đầu trượt.
- [x] Navigator lồng (tab có Navigator riêng, `ShellRoute`): màn loading và
      native toàn màn mở bằng `Navigator.of(context)` (navigator gần nhất), nên
      gọi `showFullscreenAds` từ màn trong tab thì chỉ phủ vùng của tab, thanh
      tab và banner ở khung ngoài vẫn hiện (đọc code). Sửa: mở trên Navigator
      gốc (`rootNavigator: true`), như Activity của base luôn phủ hết. Welcome
      Back vẫn mở trên `navigatorKey` app truyền vào. Test:
      `test/ad_scenario_controller_test.dart`, nhóm `Navigator lồng nhau` (2
      test: native toàn màn, màn loading phủ thanh của khung ngoài, đóng thì
      khung và màn trong tab còn nguyên). Đổi lại navigator gần nhất thì cả 2
      trượt. Example chỉ có 1 Navigator nên trên máy không đổi gì, không chạy
      lại.
- [x] Tài liệu: `README.md` (Inline ads, cache của `AdsBanner`,
      `showFullscreenAds`), `APP_INTEGRATION.md` (Thu gọn, mục 6), `ADS_SHOW.md`
      (Man Ad Toan Man Nam Tren Cung), `ADS_LOAD_AND_CACHE.md` (Banner; sửa luôn dòng cũ ghi sai mặc
      định `clearOnDispose: true` của `AdsBanner` / `AdsNative`, code là
      `false`).

**Chạy trên máy** (emulator Android API 37, example bản debug, bộ cấu hình
full, `banner_test_collapsible` đang bung): app vào nền 25 giây rồi mở lại,
Welcome Back mở, popup ẩn (`mViewVisibility=0x4`, log `hid 1 ad popup
window(s)`). Bấm Continue (nằm trong vùng popup cũ) mở inter, không bấm nhầm
banner. Lúc inter (`AdActivity`) đè lên và lúc native toàn màn hiện, popup vẫn
ẩn. Đóng native toàn màn: popup hiện lại (banner tới hạn refresh lúc bị che nên
tải mới và bung lại, theo mục 14). Back khi banner đang bung: phần bung ra mất
cùng màn (không còn `PopupWindow`); mở lại màn thì tải banner mới, Back lần nữa
cũng mất. Chưa thử: Android 7–9 (đường reflection), popup bung ra sau khi màn
toàn màn đã mở (đường quét lại), màn loading trên máy (có test), iOS.

Ghi nhận thêm (chưa sửa):

- Màn / dialog app tự mở đè lên màn có banner collapsible đang bung: phần bung
  ra vẫn nằm trên (base Android: Activity mới và dialog che được). Đã chụp
  (17/12/2026, example có thêm 2 dòng demo "Mở dialog của app", "Mở màn khác
  của app" ở `anchored_banner_screen.dart`):
  - Android (emulator API 37): dialog bị che gần hết (cả nút Đóng, phải bấm
    ra ngoài hoặc Back để đóng); màn khác bị che nửa dưới.
  - iOS (simulator iPhone 17 Pro): dialog cũng bị che. Màn che kín thì không:
    Welcome Back (vào nền rồi mở lại) và màn khác của app đều sạch, quay lại
    màn banner thì banner đã tự thu gọn (SDK iOS thu gọn khi banner rời màn
    hình). Vì vậy `FullscreenAdLayer` không làm gì trên iOS là đủ. Native toàn
    màn và màn loading cũng là route che kín như Welcome Back, chưa chạy riêng
    trên iOS.
- Banner app đặt ngoài Navigator gốc (vd `MaterialApp.builder`) luôn hiện cạnh
  màn ad toàn màn; package không che được, tài liệu dặn app không đặt ở đó.


## 16. Phần bung ra của banner collapsible nằm trên dialog / màn app tự mở

Trạng thái: **xong** (huỷ banner + hit test, 18/12/2026; hướng 1 đã gỡ; bước
ẩn Android gỡ 18/12, khôi phục để đo lại rồi gỡ lại 21/12/2026)

> **Cập nhật 18/12/2026: bỏ hướng 1 (ẩn ở native), làm lại theo hướng huỷ
> banner + hit test.** Hướng 1 phải tự tìm view của SDK (Android: cửa sổ con
> có class `com.google.android.gms.ads…`; iOS: view `GAD…` gắn thẳng vào
> `UIWindow`). Google không công bố cấu trúc này nên có thể âm thầm mất tác
> dụng khi nâng SDK. Đã gỡ `AdPopupWindows.kt`, `AdPopupViews.swift`, channel
> `core_ads/fullscreen_layer` và `core_ads/ad_popups`, `FullscreenAdLayer`,
> `BannerPopupCover` cùng test của chúng. Bản sao code cũ: thư mục
> `native_popup_hide_backup_2026-12-18` trong thư mục ghi chú chung của các
> phiên. Các phần "hướng 1" bên dưới là lịch sử.

**Hiện tượng** (đã chụp ở mục 15): banner collapsible đang bung, app mở dialog,
bottom sheet hay màn khác đè lên thì phần bung ra vẫn nằm trên.

- Android: phần bung ra là `PopupWindow` (cửa sổ con của cửa sổ Activity). Mọi
  route Flutter vẽ trong cửa sổ Activity, nên popup luôn ở trên. Base Android
  không gặp vì dialog là cửa sổ riêng nằm trên Activity, màn mới là Activity
  mới, cả hai đều che popup.
- iOS (đã in cây view bằng lldb): SDK gắn phần bung ra (`GADUnclickableView`,
  bên trong là `GADWebAdView`) thẳng vào `UIWindow`, cạnh view chứa
  `FlutterView`. Màn che kín thì Flutter đưa banner ra khỏi màn hình và SDK tự
  thu gọn, gỡ view đó; dialog / sheet là route trong suốt nên phần bung ra vẫn
  nằm trên.
- Rủi ro: popup nằm trên dialog nhận cả chạm dành cho dialog (đã thấy nút Đóng
  bị che), dễ thành click nhầm vào quảng cáo, trái chính sách AdMob.

### Hướng đang dùng: huỷ banner + hit test (18/12/2026)

Chỉ dùng API công khai của Flutter và plugin. SDK chỉ đóng phần bung ra khi
banner bị huỷ (hoặc user thu gọn), nên bị UI Flutter che thì huỷ, hết che thì
tải banner mới.

**Đã làm:**

- `lib/src/ads/banner/banner_cover_check.dart` (mới):
  - `BannerCoverProbe`: bọc ô banner, `RenderProxyBoxWithHitTestBehavior`
    translucent. Luôn có trong kết quả hit test khi không có gì phía trên chặn,
    kể cả lúc ô chỉ là khoảng trống không nhận chạm. Trả về cho cha đúng kết
    quả của con nên chạm vẫn đi như cũ.
  - `readBannerCovered`: hit test 3 điểm (1/4, 1/2, 3/4 bề rộng, giữa chiều
    cao) bằng `WidgetsBinding.hitTestInView`. Điểm bị che khi thứ trúng trên
    cùng không thuộc banner và không phải cha của banner; bị che khi cả 3 điểm
    trong màn bị che. Trả null (chưa đọc được) khi đang vuốt back hoặc chưa
    layout; ô rỗng hay nằm hẳn ngoài màn thì không bị che.
- `AdsBanner` (chỉ khi `config.collapsible`):
  - Route bị đè (`isAdRouteCovered`) trong `didChangeDependencies`: bỏ
    `AdWidget` ngay frame đó. Sau mỗi frame kiểm lại route (bắt lúc route của
    ô bắt đầu pop) rồi hit test; hit test đổi trạng thái sau 2 lần đọc liên
    tiếp giống nhau (lần đầu khác thì `scheduleFrame` để có lần thứ 2).
  - Bị che: giữ khoảng trống đúng kích thước ad, sau frame gọi `CoreAds.clear`
    nếu đã gắn ad, trừ khi còn `AdsBanner` khác cùng placement đang không bị
    che (ad chuyển sang đó).
  - Đang bị che thì hoãn lệnh tải lại (do xoá cache báo về, refresh tới hạn,
    có mạng lại); hết che tải 1 lần. Ad tải xong lúc bị che thì hết che gắn
    luôn, không tải lại.
  - Mỗi lần tải xong chỉ gắn ad sau khi hit test xác nhận không bị che: app ở
    nền không có frame nên ad chờ tới khi app mở lại.
  - `dispose`: đã huỷ lúc bắt đầu pop mà chưa ai tải lại (`getStatus` là
    `idle`) thì không xoá lần nữa.
- `ad_host_showing.dart`: sửa chú thích `isAdRouteCovered`.
- Example (`anchored_banner_screen.dart`): thêm ô "Mở màn có banner trong
  Navigator lồng" (dialog / sheet / màn mở ở Navigator gốc), ô "Native toàn
  màn", ô "Welcome Back".
- Tài liệu: `README.md`, `APP_INTEGRATION.md` (mục `banner_collapsible`,
  checklist), `ADS_SHOW.md` (mục "Man Ad Toan Man Nam Tren Cung" viết lại, mục
  mới "Banner Collapsible Bi UI Flutter De Len"), `ADS_LOAD_AND_CACHE.md`.

**Test** (`test/ad_widgets_test.dart`, nhóm "banner collapsible bị UI khác đè
lên", 11 test; ad giả có kích thước 320×50):

- dialog cùng Navigator: bỏ `AdWidget` ngay frame mở, huỷ ad, chưa tải lại
  lúc còn che, đóng thì tải banner mới;
- dialog và bottom sheet ở Navigator gốc che banner trong Navigator lồng: hit
  test bắt được (frame đầu chưa đổi);
- banner thường: không bị huỷ;
- lớp phủ `IgnorePointer` phủ kín, nút chỉ đè 1 góc: không tính; lớp phủ nhận
  chạm phủ kín: tính;
- banner trong `Stack` trên vùng nhận chạm: vẫn gắn ad, chạm vẫn đi xuống
  dưới;
- ad tải xong lúc đang bị che: không gắn, không huỷ; hết che gắn, không tải
  lại;
- dialog ở Navigator gốc mở đúng frame ad tải xong: không gắn nên không phải
  huỷ;
- màn mới dùng chung placement: ad chuyển sang, không huỷ;
- pop màn có banner: huỷ ngay lúc bắt đầu pop;
- refresh tới hạn lúc bị che: hết che tải lại đúng 1 lần.

Test có sẵn "pop màn thì xoá banner…" đỏ khi chưa có bước "không xoá lần nữa"
(xoá 2 lần), xanh sau khi thêm.

Kiểm ngược, rồi trả lại code và test pass lại:

| Bỏ khỏi code | Test đỏ |
|---|---|
| hit test (luôn trả không che) | 4 |
| lớp đo translucent | 1 |
| kiểm route trong `didChangeDependencies` | 1 |
| kiểm placement dùng chung | 2 |
| chờ xác nhận trước khi gắn | 1 |
| hoãn tải lại lúc bị che | 4 |

Toàn bộ: `flutter test` pass, analyze package + example sạch, `dart format`
không đổi file nào (số liệu lần chạy cuối ở báo cáo).

**Đã thử trên máy** (emulator-5554 Android, simulator iPhone 17 Pro iOS; màn
"Collapsible cases" → "AdMob collapsible · bottom", banner đang bung):

- Cả 2 nền tảng, mỗi case dialog / UI che hiện sạch, đóng lại thì banner tải
  mới và bung lại (đếm `banner loaded` trong log):
  - dialog, bottom sheet, màn khác của app (Back về);
  - native toàn màn;
  - Welcome Back → inter → native toàn màn: chỉ tải lại 1 lần sau khi đóng
    hết;
  - màn lồng: dialog, bottom sheet ở Navigator gốc (hit test);
  - mở màn lồng (cùng placement): ad chuyển sang, không tải; đóng màn lồng ad
    chuyển về, không tải.
- Android: màn khác có banner collapsible (đầu màn): chỉ thấy phần bung ra của
  màn trên; Back thì màn dưới tải banner mới. Back khỏi màn banner: sạch.
- iOS: huỷ banner thì phần bung ra biến mất ngay.
- **Android: SDK đóng phần bung ra ~1 giây sau khi huỷ.** Log tạm (đã gỡ):
  biết bị che 21.338, gọi huỷ 21.345, popup gỡ 22.355; Back và dialog đều
  vậy. Thử huỷ ad trước rồi frame sau mới gỡ `AdWidget`: không nhanh hơn, đã
  trả lại.

**Giới hạn** (đã ghi trong tài liệu):

- Android: phần bung ra còn hiện một chút sau khi UI che mở, tới lúc SDK gỡ:
  Next-Gen 1.7.0 gỡ ngay sau khi huỷ, khoảng 0,1–0,5 giây sau khi dialog /
  màn bắt đầu mở (emulator Android 17 và Android 9); SDK cũ là ~1 giây. Package
  không tự ẩn popup (bước ẩn dưới đã gỡ).
- Không tính: UI không nhận chạm (toast `IgnorePointer`), UI chỉ đè một phần
  dải banner, ô nằm ngoài Navigator mở route (ô ở khung `ShellRoute` mà sheet
  mở trên Navigator lồng).
- Tính nhầm (tốn 1 request): `SnackBar` đè lên dải banner, trang bọc
  `IgnorePointer`, màn loading của package trước inter.
- Mỗi lần bị che tốn 1 request banner mới, banner mới bung lại.

**Chưa kiểm:**

- máy thật; Android 7–8 (Android 9 mới thử trên emulator);
- ad tải xong lúc app ở nền trên máy (test widget không tắt được frame);
- vuốt Back trên iOS rồi thả lại giữa chừng;
- xoay màn khi đang bị che; `SnackBar` / `IgnorePointer` trên máy;
- ảnh hưởng tới show rate / chính sách refresh của AdMob khi tải lại nhiều.

### Thêm: Android ẩn ngay phần bung ra trước khi huỷ (18/12/2026, đã gỡ 21/12/2026)

> **Đã gỡ.** Gỡ 18/12 sau khi lên Next-Gen 1.7.0 (SDK gỡ popup ngay sau
> `destroy()`, lệnh ẩn chưa kịp có tác dụng: "Sau khi lên Next-Gen", "Gỡ bước
> ẩn"), khôi phục 21/12 để đo lại trên Android 9 ("Khôi phục bước ẩn") rồi gỡ
> lại ("Gỡ lại bước ẩn"). Phần dưới giữ để biết đã làm và đã thử gì. Số "~1
> giây" bên dưới là của SDK cũ.

Lý do: SDK Android gỡ phần bung ra ~1 giây sau `AdView.destroy()`. Trong lúc
đó nó nằm trên dialog / màn vừa mở và vẫn nhận chạm, dễ bấm nhầm vào quảng
cáo. Plugin không có lệnh đóng nào khác (`dispose()` chỉ gọi
`adView.destroy()`, phía Dart chỉ có getter `isCollapsible`).

**Đã làm:**

- Kotlin `BannerPopupHider.kt` (mới), channel `core_ads/banner_popups`, lệnh
  `hideAll`: tìm cửa sổ con của cửa sổ Activity chạy Flutter có view thuộc
  `com.google.android.gms.ads` / `com.google.android.gms.internal.ads`
  (`WindowInspector` trên Android 10+, `WindowManagerGlobal.mViews` trên
  Android 7–9; đoạn tìm lấy lại từ hướng 1), cho view gốc `INVISIBLE` một
  lần. Không hẹn giờ, không hiện lại: SDK gỡ cửa sổ khi xong. Lỗi thì không
  ẩn gì. `CoreAdsPlugin` thêm `ActivityAware` để biết Activity.
- Dart `banner_popup_hider.dart` (mới): `BannerPopupHider.hideAll()` chỉ gọi
  trên Android, bỏ qua `MissingPluginException` / `PlatformException`.
- `AdsBanner` gọi ngay trước `CoreAds.clear` của banner collapsible đang gắn
  ad: lúc bị che (`_destroyAfterFrame`) và lúc widget bị gỡ khỏi cây
  (`dispose`). Không gọi khi còn `AdsBanner` collapsible khác đang gắn ad, vì
  lệnh ẩn mọi popup quảng cáo đang có. Ad chuyển sang ô khác cùng placement
  thì không huỷ nên cũng không ẩn.

Khác hướng 1: chỉ làm nhanh hơn, không phải cơ chế chính. Không tìm thấy popup
thì về đúng như không có bước này (SDK gỡ sau ~1 giây), không bao giờ để phần
bung ra nằm mãi trên màn. Không theo dõi, không token, không hiện lại, không
đụng iOS.

Đã cân nhắc rồi giữ như cũ (18/12/2026): với dialog / sheet / menu, chỉ ẩn
phần bung ra và giữ banner (đóng dialog không tốn request, không bung banner
mới). Không làm vì khi đó bước ẩn thành cơ chế chính cho case này, phụ thuộc
cấu trúc SDK Google không công bố (SDK đổi loại cửa sổ thì phần bung ra nằm
lại trên dialog), cần thêm token / hiện lại / xử lý popup gắn muộn, và iOS
vẫn phải xoá. Welcome Back cũng giữ cách xoá.

**Test** (`test/ad_widgets_test.dart`, nhóm con "Android ẩn ngay phần bung ra
trước khi huỷ", 7 test; channel giả ghi số placement đã xoá lúc gọi để biết
thứ tự):

- dialog che banner: ẩn trước khi huỷ, đúng 1 lần (đóng dialog không gọi
  thêm);
- gỡ ô đang có ad khỏi cây: ẩn trước khi huỷ;
- banner thường: không ẩn;
- còn banner collapsible khác (khung ngoài Navigator lồng) đang gắn ad: huỷ
  nhưng không ẩn;
- ad chuyển sang màn mới cùng placement rồi về: không ẩn;
- iOS: không gọi;
- native báo lỗi: vẫn huỷ, không ném lỗi.

Kiểm ngược, rồi trả lại code và test pass lại:

| Đổi trong code | Test đỏ |
|---|---|
| bỏ lệnh ẩn lúc bị che | 2 |
| ẩn sau `CoreAds.clear` | 2 |
| bỏ lệnh ẩn lúc `dispose` | 1 |
| bỏ kiểm banner khác đang gắn ad | 1 |
| bỏ chặn nền tảng | 1 |
| bỏ bắt `PlatformException` | 1 |

Toàn bộ: `flutter test` 339 pass, analyze package + example sạch, `dart
format` không đổi file nào.

**Đã thử trên máy** (emulator-5554, Android API 37; banner đang bung; mỗi
case chụp 3 ảnh liền nhau trên máy, ghi giờ máy để khớp logcat):

| Case | Bấm | Ẩn (log `hid 1 ad popup window(s)`) | Ảnh sạch lúc | SDK gỡ popup |
|---|---|---|---|---|
| dialog | 57.183 | 57.254 | 57.901 | 58.258 |
| bottom sheet | 45.133 | 45.229 | 45.815 | 46.236 |
| màn khác của app | 12.219 | 12.331 | 12.811 | 13.334 |
| native toàn màn (màn loading) | 35.019 | 35.345 | 35.631 | 36.417 |
| Back khỏi màn banner | 09.224 | 09.350 | 10.159 | 10.386 |
| mở màn có banner collapsible chồng lên | 35.077 | 35.186 | 35.496 | 36.191 |
| Back khỏi màn chồng lên | 54.306 | 54.372 | 54.839 | 55.385 |
| màn mở trong Navigator lồng | 58.860 | 58.958 | 59.367 | 00.117 |
| dialog Navigator gốc đè banner trong Navigator lồng (hit test) | 22.026 | 22.143 | 22.689 | 23.150 |
| Welcome Back (ô `showResumeNow`) | 14.849 | 15.096 | 15.509 | 16.105 |
| Welcome Back khi mở lại app từ nền (`am start` sau Home) | 06.940 | 08.157 | 09.097 | 09.170 |

- Lệnh ẩn chạy 66–326 ms sau khi bấm (màn loading mở chậm hơn); trước đây
  phần bung ra nằm trên tới lúc SDK gỡ (~1 giây).
- Ngay sau lệnh ẩn, `dumpsys window`: popup `mViewVisibility=0x4`,
  `isVisible=false`; `dumpsys input`: `inputConfig=NOT_VISIBLE` (không nhận
  chạm).
- Hai màn chồng nhau: phần bung ra của banner màn trên hiện bình thường
  (popup mới lúc 38.208), không bị ẩn nhầm; Back thì banner màn dưới tải mới
  và bung.
- Ad chuyển sang màn lồng (cùng placement): không có log ẩn.
- Đóng dialog / sheet / màn: banner tải mới và bung lại. Log không có lỗi.
- Welcome Back khi mở lại app: Welcome Back mở 1,2–1,7 giây sau khi app lên
  lại (lúc đó app đang ở màn banner, phần bung ra hiện như bình thường); lệnh
  ẩn chạy ngay khi Welcome Back mở.
- **Bấm thật vào vùng popup đã ẩn** (script chạy trên máy chỉ bấm khi
  `dumpsys input` báo popup `NOT_VISIBLE`, để khỏi trúng quảng cáo nếu ẩn
  hỏng): mở dialog 17.741, ẩn 17.838, kiểm `NOT_VISIBLE` 18.136, bấm nút
  "Đóng" của dialog (792, 1372; trong vùng popup `[0,1147][1078,2359]`)
  18.185, SDK gỡ popup 18.850. Dialog đóng, banner tải mới; app vẫn ở trên
  cùng, không có log lifecycle `inactive` / `paused` (không mở trình duyệt /
  Play do bấm trúng quảng cáo).

**Máy thật** (Samsung SM-A346E, Android 16 / API 36, qua Wi-Fi, chữ tiếng
Việt; popup `[0,1125][1080,2295]`):

| Case | Bấm | Ẩn | Ảnh sạch lúc | SDK gỡ popup |
|---|---|---|---|---|
| dialog | 31.966 | 32.172 | 32.526 | 33.177 |
| Back khỏi màn banner | 01.988 | 02.120 | 02.532 | 03.123 |
| Welcome Back (ô `showResumeNow`) | 11.372 | 11.669 | 11.966 | 12.753 |
| Welcome Back khi mở lại app từ nền | 25.359 | 25.942 | (chụp hụt) | 26.974 |

- SDK trên máy thật cũng gỡ popup ~1 giây sau khi huỷ, như emulator.
- Bấm thật: mở dialog 52.016, ẩn 52.140, kiểm `NOT_VISIBLE` 52.482, bấm
  "Đóng" (810, 1351; trong vùng popup) 52.551, SDK gỡ 53.144. Dialog đóng,
  banner tải mới, app vẫn ở trên cùng.
- Mở lại app lần 2 sau ~1 phút: không có Welcome Back, không ẩn, banner giữ
  nguyên (đúng).

**Android 9** (emulator API 28 Google APIs arm64 tạo riêng để thử, WebView 66,
Google Play services 21.45; đường liệt kê cửa sổ `WindowManagerGlobal.mViews`
qua reflection, API 28 là bản đầu tiên chặn hidden API):

- dialog: bấm 09.830, ẩn 10.051 (log `hid 1`, không có cảnh báo
  `cannot list windows`), ảnh 10.351 sạch;
- bấm thật: mở dialog 34.539, ẩn 34.662, `dumpsys input` báo popup
  `visible=false` 35.076, bấm "Đóng" (805, 1204; trong vùng popup
  `[0,1042][1078,2087]`) 35.093, popup bị SDK gỡ ~35.750. Dialog đóng, banner
  tải mới, app vẫn ở trên cùng.

**Chưa kiểm:** Android 7–8 (API 24–27; cùng đường `WindowManagerGlobal`, các
bản này chưa chặn hidden API nên ít rủi ro hơn API 28).

### Sau khi lên Next-Gen (mục 17, 18/12/2026)

Các số đo ở trên là với SDK cũ `play-services-ads` 25.5.0. Với Next-Gen 1.7.0:

- SDK gỡ phần bung ra nhanh hơn: chưa có bước ẩn thì popup bị gỡ 93–198 ms
  sau khi mở dialog, 199–324 ms sau khi mở màn khác (emulator), thay vì
  ~1 giây.
- Bộ lọc cũ (`com.google.android.gms.ads` / `com.google.android.gms.internal.ads`)
  không khớp popup của Next-Gen nên không ẩn gì. Đã đổi sang lớp Next-Gen:
  `com.google.android.libraries.ads.mobile.sdk.*` và gói nội bộ đã làm rối tên
  `ads_mobile_sdk`. Sau khi đổi: dialog và màn khác đều có log
  `hid 1 ad popup window(s)`, ảnh chụp sau đó sạch.
- Kiểm lại với Next-Gen (emulator API 37, bản example cài 16:20 có lớp
  Next-Gen và `BannerPopupHider`, 18/12/2026). Thời điểm SDK gỡ lấy theo log
  `PopupWindow ... Setting back callback null`:

  | Case | Thao tác | Ẩn (`hid 1`) | SDK gỡ | Ẩn → gỡ |
  |---|---|---|---|---|
  | dialog | 37.923 | 38.018 | 38.046 | 28 ms |
  | dialog | 21.406 | 21.483 | 21.486 | 3 ms |
  | dialog | 52.750 | 52.818 | 52.882 | 64 ms |
  | dialog | 32.406 | 32.490 | 32.492 | 2 ms |
  | bottom sheet | 42.438 | 42.529 | 42.595 | 66 ms |
  | Back | 52.408 | 52.477 | 52.480 | 3 ms |
  | quay lại app (Welcome Back) | 19.558 | 20.989 | 21.193 | 204 ms |
  | quay lại app (lần 2) | 54.404 | 55.592 | 55.799 | 207 ms |

  - `dumpsys input` lần dialog 52.750 (chụp liên tục): 52.835 và ~52.90 popup
    vẫn hiện (chỉ `NOT_FOCUSABLE`), còn kênh nhận chạm; ~52.96–52.98
    `NOT_VISIBLE`, mất kênh; 53.000 hết hẳn. Tức là lệnh ẩn chưa kịp áp
    (cần một lượt vẽ + WM cập nhật) thì SDK đã gỡ: popup thôi nhận chạm cùng
    lúc với lúc bị gỡ, không sớm hơn.
  - Quay lại app: popup `NOT_VISIBLE` suốt từ lúc mở app (Activity còn ở nền)
    tới lúc bị gỡ; Flutter báo `resumed` (56.156) sau khi SDK gỡ (55.799),
    nên popup không hiện lại trên Welcome Back.
  - Bấm thật (script chỉ bấm khi popup `NOT_VISIBLE` hoặc đã gỡ): lần chạy
    21.406 thấy popup còn hiện ở 21.482–21.732 rồi đã gỡ ở 21.802, nên không
    bấm gì. Popup không có lúc nào ở trạng thái "đã ẩn mà chưa gỡ" đủ lâu để
    bấm.
  - Kết luận: với Next-Gen 1.7.0 bước ẩn vẫn chạy đúng (tìm đúng popup, không
    lỗi) nhưng gần như không còn tác dụng: phần bung ra biến mất nhờ SDK gỡ
    ngay sau `destroy()`, không phải nhờ bước ẩn. Không gây hại.
  - Release notes Next-Gen 1.5.0–1.7.0 không có thay đổi về banner
    collapsible, popup, `AdView.destroy`, native ad hay `registerNativeAd`.
- Native collapsible (`NativeCollapsibleState`) với Next-Gen, Native UI
  gallery Collap2Expanded: thu gọn rồi mở rộng 3 vòng, vẫn đúng ad đã tải,
  `MediaView` có / mất theo layout, icon / tiêu đề / mô tả / CTA của layout
  thu gọn có cờ clickable (SDK đã gắn), 1 impression, không lỗi.
- Chưa kiểm với Next-Gen: máy thật (Samsung đang `unauthorized`), Android
  7–9 (đã xoá image API 28).

### Gỡ bước ẩn (18/12/2026)

> 21/12/2026 khôi phục để đo lại rồi gỡ lại, xem hai mục ngay dưới.

Lý do: số đo trên API 37 ở mục trên, bước ẩn không làm popup biến mất sớm
hơn; bỏ để package không phụ thuộc tên lớp nội bộ của SDK và đường reflection
`WindowManagerGlobal` trên Android 7–9.

**Đã gỡ:**

- `BannerPopupHider.kt`, channel `core_ads/banner_popups`, `ActivityAware`
  của `CoreAdsPlugin` (`CoreAdsPlugin.kt` về đúng như bản đã commit);
- `banner_popup_hider.dart` và 3 chỗ gọi trong `ads_banner.dart` (lúc bị che,
  lúc `dispose`, hàm `_hideExpandedPart`); phần còn lại của file không đổi;
- 7 test nhóm "Android ẩn ngay phần bung ra trước khi huỷ";
- tài liệu: `README.md` (Limits), `APP_INTEGRATION.md` (Giới hạn,
  checklist), `ADS_SHOW.md` (bỏ đoạn xử lý, viết lại Gioi han).

**Test:** `dart format` không đổi file nào; `flutter analyze` sạch (package,
example); `flutter test` 332 pass (339 trừ 7 test đã gỡ); build APK debug
example (Next-Gen) được, dex không còn `BannerPopupHider`.

**Thử trên máy sau khi gỡ:**

- Emulator API 37, từ thao tác tới lúc SDK gỡ popup: dialog 106 ms và 82 ms,
  bottom sheet 119 ms, Back 107 ms (khi còn bước ẩn: 72–157 ms). Không lỗi.
- Màn lồng cùng placement (ô "Mở màn có banner trong Navigator lồng"): ad
  chuyển sang màn lồng, vẫn cùng popup, không request mới; đóng màn lồng thì
  ad chuyển về màn ngoài. Đúng quy tắc placement dùng chung.
- Emulator Android 9 (tạo lại: API 28 Google APIs arm64, WebView 66, Google
  Play services 21.45 cũ hơn bản SDK cần, dựng hình bằng phần mềm):
  - banner Next-Gen lần đầu báo `no_fill` sau 61,9 giây, các lần sau tải được
    sau 12–15 giây; native Small1 `no_fill`;
  - đo ngay sau khi boot (emulator còn bận, mỗi lần `dumpsys` mất 0,3–0,5
    giây): cửa sổ popup mất sau dialog 1,3–2,0 giây, bottom sheet 0,94 giây,
    Back 1,7 giây;
  - đo lại khi emulator đã chạy ổn định (`dumpsys` còn 7 ms): cửa sổ popup
    mất sau dialog 294 / 310 / 432 ms, bottom sheet 282 / 978 / 1397 ms, Back
    1017 / 1246 / 1366 / 1408 ms; suốt lúc đó `dumpsys input` báo popup
    `visible=true`;
  - nhưng phần bung ra không còn hiện từ trước đó: ảnh chụp 528 ms sau khi
    bấm Back (đang giữa hiệu ứng chuyển màn) đã sạch, các ảnh sau cũng sạch.
    Tức là SDK bỏ phần nhìn thấy gần như ngay khi huỷ, cửa sổ trống còn lại
    thêm tới ~1,4 giây. Chưa thử bấm vào vùng đó (cửa sổ còn báo nhận chạm,
    có thể trúng quảng cáo). `screenrecord` lỗi encoder (`err=-38`) nên chỉ
    có ảnh chụp rời;
  - phần bung ra của banner test (Flood-It) vẽ méo trên máy này: ảnh bị kéo
    dài. Cùng mẫu đó trên API 37 vẽ đúng, nên là do WebView 66 vẽ trang HTML
    của AdMob, không phải code core_ads;
  - native ad (Small1, Big1) báo `no_fill` dù request trả HTTP 200; trên API
    37 tải bình thường. Image này có Google Play services 21.45 (SDK báo cần
    24.33) và WebView 66, không cập nhật được vì không có Play Store, nên
    chưa kết luận được cho máy Android 9 thật.
- Chưa kiểm: máy thật (Samsung, Android 9 thật).

### Khôi phục bước ẩn, đo lại trên Android 9 (18/12 và 21/12/2026)

Khôi phục đúng như trước khi gỡ, khác 2 chỗ: `BannerPopupHider.kt` ghi thêm
thời gian chạy vào log (`hid N ad popup window(s) … (X us)`) để đo chi phí;
chú thích bỏ "khoảng 1 giây", ghi số đo Next-Gen.

**Đã khôi phục:** `BannerPopupHider.kt`; channel `core_ads/banner_popups` và
`ActivityAware` trong `CoreAdsPlugin.kt`; `banner_popup_hider.dart`; 3 chỗ gọi
trong `ads_banner.dart`; 7 test nhóm "Android ẩn ngay phần bung ra trước khi
huỷ"; tài liệu: `README.md` (cơ chế, Limits), `APP_INTEGRATION.md` (cơ chế,
Giới hạn), `ADS_SHOW.md` (Xu ly, Gioi han).

**Test:** `dart format` không đổi file nào; `flutter analyze` sạch (package,
example); `flutter test` 339 pass; build APK debug example được, dex có
`BannerPopupHider`.

**Đo trên máy** (mốc 0 là lúc thao tác; `dumpsys input` đọc liên tục để biết
lúc popup thôi nhận chạm và lúc cửa sổ mất; lúc gọi ẩn lấy từ log `CoreAds`):

- Emulator API 37, dialog: ẩn +110 / +94 ms, SDK gỡ popup +169 / +100 ms.
  Lệnh ẩn chạy 0,3–0,7 ms.
- Emulator Android 9, 18/12, emulator đang chậm (app vừa cài lại), 16 lần:
  ẩn +0,37–0,65 giây, cửa sổ mất +0,97–2,2 giây; 13/16 lần thấy popup thôi
  nhận chạm trước khi cửa sổ mất, sớm 0,11–0,53 giây (1 lần 1,15 giây). Lệnh
  ẩn chạy 0,6–14 ms. Hôm đó bản không ẩn đo trước khi cài lại: dialog
  0,29–0,43 giây, Back 1,0–1,4 giây, nên chưa so được.
- Emulator Android 9, 21/12, đo xen kẽ 2 bản trong cùng một lần boot (không
  ẩn, có ẩn, không ẩn, có ẩn). Bản không ẩn là bản build tạm, sửa 1 dòng
  trong `banner_popup_hider.dart` cho `hideAll()` không làm gì, build xong
  trả file về ngay. Mỗi bản 16 lần, cửa sổ popup mất sau:

  | | Không ẩn | Có ẩn |
  |---|---|---|
  | dialog (8 lần) | 132–254 ms | 145–232 ms |
  | bottom sheet (4 lần) | 158–199 ms | 158–238 ms |
  | Back (4 lần) | 185–223 ms | 183–272 ms |

  Có ẩn: gọi ẩn ở +91–144 ms, cửa sổ mất 26–137 ms sau đó; 5/16 lần thấy
  popup thôi nhận chạm trước khi mất, sớm 21–59 ms. Lệnh ẩn chạy 0,17–1,4 ms,
  1 lần 11,3 ms (Back, giữa hiệu ứng chuyển màn).
- Bấm thật vào nút "Đóng" của dialog (nằm dưới vùng popup), script chỉ bấm
  khi `dumpsys input` báo popup đã thôi nhận chạm: 1 lần (18/12), bấm lúc cửa
  sổ popup vẫn còn (mất sau đó 273 ms): dialog đóng, app vẫn ở trên cùng,
  không mở quảng cáo. Lần còn lại script không thấy popup thôi nhận chạm nên
  không bấm.
- Popup của banner tải sau mỗi lần ẩn (đóng dialog / sheet, mở lại màn) vẫn
  hiện bình thường.

**Kết luận:**

- 1–2 giây đo hôm 18/12 là do emulator lúc đó chậm. Đo xen kẽ ngày 21/12
  không thấy bước ẩn làm SDK gỡ chậm hơn hay nhanh hơn.
- Máy chạy ổn định: SDK gỡ cửa sổ 26–137 ms sau khi huỷ, bước ẩn gần như
  không đổi gì (popup thôi nhận chạm sớm hơn vài chục ms, nếu có).
- Máy chậm: cửa sổ đã ẩn thôi nhận chạm sớm hơn 0,1–0,5 giây, bớt khả năng
  bấm nhầm quảng cáo trong lúc dialog / màn đang mở. Phần nhìn thấy SDK đã
  bỏ từ trước (ảnh chụp ở mục trên).
- Chi phí: dưới 1,5 ms trên main thread mỗi lần banner bị che (lúc emulator
  chậm tới 14 ms).
- Rủi ro như lúc gỡ: phụ thuộc tên lớp của SDK; Android 7–9 dùng reflection.
  Không tìm thấy thì không ẩn gì, popup mất khi SDK gỡ.
- Chưa kiểm: máy thật (Samsung Android 16, Android 9 thật); Android 7–8.

### Gỡ lại bước ẩn (21/12/2026)

Lý do: số đo xen kẽ ở mục trên, máy chạy ổn định thì bước ẩn không đổi gì;
chỉ máy chậm mới thôi nhận chạm sớm hơn 0,1–0,5 giây. Lợi ích nhỏ so với việc
phụ thuộc tên lớp nội bộ của SDK và reflection trên Android 7–9.

**Đã gỡ** (như lần gỡ 18/12): `BannerPopupHider.kt`; channel
`core_ads/banner_popups` và `ActivityAware` (`CoreAdsPlugin.kt` về đúng bản
đã commit); `banner_popup_hider.dart`; 3 chỗ gọi trong `ads_banner.dart`
(lúc bị che, lúc `dispose`, hàm `_hideExpandedPart`); 7 test nhóm "Android ẩn
ngay phần bung ra trước khi huỷ"; tài liệu: `README.md` (cơ chế, Limits),
`APP_INTEGRATION.md` (cơ chế, Giới hạn), `ADS_SHOW.md` (bỏ đoạn Xu ly, Gioi
han ghi đã thử và vì sao gỡ).

**Test:** `dart format` không đổi file nào; `flutter analyze` sạch (package,
example); `flutter test` 332 pass (339 trừ 7 test đã gỡ); build APK debug
example được, dex không còn `BannerPopupHider`.

**Thử trên máy sau khi gỡ:**

- Emulator API 37, đo bằng `dumpsys input` (mỗi lần đọc ~10 ms), từ thao tác
  tới lúc cửa sổ popup mất: dialog 233 / 251 / 333 / 255 ms, bottom sheet 210
  / 400 ms, Back 459 / 388 ms. Chậm hơn số đo 18/12 bằng log `CoreBackPreview`
  (82–119 ms); khác cách đo và lần chạy, chưa tách được vì sao. Không lỗi;
  popup của banner tải sau mỗi lần vẫn hiện bình thường.
- Emulator Android 9: không cài lại (đã xoá image), số đo bản không ẩn ở mục
  trên (132–254 ms).
- Tài liệu đổi dải thời gian thành 0,1–0,5 giây cho khớp số đo mới.
- Chưa kiểm: máy thật.

### Hướng 1 (17/12/2026, đã gỡ 18/12/2026): ẩn ở native

**Đã làm:**

- Dart:
  - `isAdRouteCovered` (`ad_host_showing.dart`) xét `ModalRoute.isCurrent` và
    `TickerMode`. `isAdHostCovered` = nó + `Offstage`; `isAdHostShowing` của
    mục 14 dùng lại.
  - `AdsBanner` collapsible: route bị che (màn khác, dialog, sheet, menu) thì
    `BannerPopupCover.cover(token)`, hết che thì `uncover(token)`. Mỗi banner
    một token, mỗi token chỉ báo 1 lần.
  - `AdsBanner` nghe thêm `ModalRoute.animation`: route bắt đầu pop (Back)
    thì ẩn ngay. Trước đây phần bung ra nằm trên màn dưới suốt hiệu ứng pop
    tới lúc banner bị huỷ; khi thử đã bấm trúng quảng cáo ở khoảng đó.
  - Huỷ widget lúc đang bị che thì `uncover(restore: false)`: banner bị xoá thì
    không cho phần bung ra hiện lại.
  - Banner collapsible tải xong lúc route bị che hay app ở nền: ô giữ khung
    chờ, route hiện lại mới gắn `AdWidget`. Đã gắn rồi thì bị che chỉ ẩn phần
    bung ra.
  - Banner collapsible không bị che vừa gắn ad thì gọi
    `BannerPopupCover.revealed()`, tức `stopWatching` (xem dưới).
- Channel `core_ads/ad_popups`: `hideBannerPopups {token, watchMs}`,
  `showBannerPopups {token, restore}`, `stopWatching`.
- Phía native (Android `AdPopupWindows.kt`, iOS `AdPopupViews.swift` mới):
  - Ẩn phần bung ra đang hiện lúc báo che và nhớ theo token. Android cho popup
    `INVISIBLE`, iOS `isHidden`. Lúc đó banner ở màn mới chưa kịp bung, nên
    không đụng tới nó.
  - Mỗi popup nhớ những ai đang giữ nó ẩn và chỉ hiện lại khi không còn ai.
    Android có thêm người giữ là màn ad toàn màn (`FullscreenAdLayer` cũ):
    banner bị che lúc màn ad toàn màn đang mở thì giữ chung, đóng màn ad toàn
    màn không làm popup hiện lại trên dialog.
  - **Phần bung ra gắn muộn:** thử trên iOS thấy dialog mở ngay sau khi banner
    vừa gắn thì phần bung ra vẫn nằm trên. SDK gắn nó sau khi ad vẽ xong, tức
    sau lệnh ẩn. Vì vậy sau khi báo che, native theo dõi thêm 3 s (quét
    100 ms một lần) và ẩn view mới xuất hiện:
    - chỉ đụng view chưa có lúc báo che, nên view vừa được trả cho banner màn
      dưới không bị ẩn lại;
    - dừng sớm khi màn hiện lại, hoặc khi có banner collapsible khác vừa gắn,
      vì từ lúc đó view mới có thể là của banner đó.
  - Log: Android `CoreAds: hid / showed N [late] ad popup window(s)`, iOS
    `[CoreAds] hid / showed N [late] ad overlay view(s)`.
- Example (`anchored_banner_screen.dart`): thêm ô mở bottom sheet và ô mở màn
  khác có banner collapsible; sửa chú thích.
- Tài liệu: `README.md` (đoạn collapsible banner), `APP_INTEGRATION.md` (mục
  `banner_collapsible`, checklist), `ADS_SHOW.md` (mục mới "Banner Collapsible
  Bi Route Cua App De Len"), `ADS_LOAD_AND_CACHE.md` (chờ gắn khi bị che).

**Giới hạn còn lại** (đã ghi trong tài liệu):

- Chỉ xét route gần nhất của ô. Ô nằm trong Navigator lồng mà dialog mở trên
  Navigator gốc (`showDialog` mặc định `useRootNavigator: true`) thì không tính
  là bị che. App mở dialog với `useRootNavigator: false` hoặc đặt dialog tránh
  vùng banner. Màn che kín mở trên Navigator gốc thì vẫn bắt được qua
  `TickerMode`, nhưng chỉ sau khi hiệu ứng chuyển màn xong.
- Thứ không phải route (`OverlayEntry`, toast) không được tính; lối thủ công ở
  hướng 2 chưa làm.
- Hiếm gặp: banner màn dưới vừa gắn, rồi màn mới có banner collapsible gắn ad
  trước khi phần bung ra của banner màn dưới kịp xuất hiện. Lúc đó đã dừng
  theo dõi, nên phần bung ra muộn của banner màn dưới lọt qua. Đây là suy ra
  từ code, chưa tạo lại được trên máy: banner màn mới phải tải qua mạng, thường
  lâu hơn lúc phần bung ra kịp gắn.

**Test** (`test/ad_widgets_test.dart` nhóm "banner collapsible bị route của app
đè lên", `test/banner_popup_cover_test.dart`):

- dialog, bottom sheet, màn khác: ẩn / hiện đúng 1 lần, cùng một token;
- banner thường: không báo gì;
- màn banner bị gỡ lúc đang bị che: `restore: false`, banner bị xoá;
- Back khỏi màn banner: ẩn ngay lúc bắt đầu pop, rồi `restore: false`;
- màn khác có banner collapsible: banner mới gắn thì `stopWatching`; Back thì
  ẩn phần của banner trên, trả cho banner dưới, rồi `restore: false` cho banner
  trên;
- tải xong lúc route bị che, hoặc lúc app ở nền: giữ khung chờ, hết che mới
  gắn;
- `BannerPopupCover`: mỗi token báo 1 lần, có `watchMs`, `stopWatching` chỉ gửi
  khi có banner bị che, chỉ chạy trên Android / iOS, lỗi channel không ném ra.

Kiểm ngược, rồi trả lại code và test pass lại:

| Bỏ khỏi code | Test đỏ |
|---|---|
| lệnh báo che | 2 |
| bước chờ gắn | 2 |
| `restore: false` | 1 |
| `revealed()` | 1 |
| bộ nghe animation của route | 2 |

Toàn bộ: `flutter test` 332 pass, analyze package + example sạch, `dart format`
không đổi file nào.

**Đã thử trên máy** (emulator-5554 Android, simulator iPhone 17 Pro iOS; màn
"Collapsible cases" → "AdMob collapsible · bottom"):

- Cả 2 nền tảng:
  - dialog, bottom sheet: phần bung ra ẩn, đóng thì hiện lại;
  - màn khác có banner collapsible: chỉ thấy phần bung ra của màn trên; Back
    thì Android trả popup cho màn dưới, iOS banner màn dưới ở dạng thu gọn
    (SDK tự thu);
  - Back khỏi màn banner: ẩn ngay lúc bắt đầu pop, màn danh sách không còn
    phần bung ra (iOS kiểm thêm bằng cây view);
  - banner vừa gắn thì dialog mở ngay (móc tạm trong example, đã gỡ): log
    `hid 1 late …`, dialog nằm trên, đóng thì hiện lại;
  - xoay ngang rồi xoay lại khi dialog đang mở: không lộ phần bung ra; banner
    tải lại vì bề ngang đổi, chờ tới khi đóng dialog mới gắn.
- Android:
  - banner tải xong khi dialog đã mở: giữ khung chờ, đóng dialog thì gắn và
    bung;
  - dialog đang mở, app ra nền rồi vào lại: Welcome Back → inter → native toàn
    màn, đóng hết thì dialog vẫn mở và popup vẫn ẩn; đóng dialog thì hiện.
- iOS: màn khác (màn che kín) và Back: không còn view bung ra nào trong window.

**Chưa kiểm:**

- Android 7–9 (đường đọc `WindowManagerGlobal`);
- máy thật;
- vuốt Back trên iOS rồi thả lại giữa chừng (route không pop, phần bung ra phải
  hiện lại; chưa có test);
- app dùng Navigator lồng;
- Next-Gen SDK.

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
- `BannerPopupHider.kt` (mục 16): bộ lọc đổi sang lớp Next-Gen, xem mục 16,
  "Sau khi lên Next-Gen". Sau đó đã gỡ bước ẩn (mục 16: "Gỡ bước ẩn",
  "Khôi phục bước ẩn", "Gỡ lại bước ẩn").
- Tài liệu: `README.md` (mục "Android: Next-Gen SDK only", Production
  Checklist, factory tự đăng ký), `APP_INTEGRATION.md` (mục 1, mục 7 giới hạn
  banner collapsible, checklist), `ADS_SHOW.md` (banner collapsible bị che).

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
  - banner collapsible: bung ra; mở dialog / màn khác thì có log ẩn (lúc đó
    còn bước ẩn), ảnh sạch (mục 16).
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

## 19. Package tự nhận diện user từ quảng cáo và máy test (`native_check`)

Trạng thái: **xong** (21/12/2026, chưa commit; yêu cầu: chuyển từ app vào
package, logic như base Android)

**Android** (`b32653f` attribution Adjust, `9e47179` `native_check`, `74bc97e`
Install Referrer và chờ ở Splash, `de4080e` không có token Adjust). Làm ở tầng
base (`core/ads`), màn của app con không làm gì:

- Nguồn user (`AdAudience.kt`, `InstallReferrerSource.kt`):
  - Play Install Referrer, đọc trên máy: có tham số khác rỗng `gclid` /
    `gbraid` / `wbraid` (Google Ads) hoặc `adjust_reftag` / `adjust_tracker`
    (link tracker Adjust) thì là user từ quảng cáo. Giải mã URL, tách theo `&`
    và `?`, tên tham số không phân biệt hoa thường.
  - Đọc một lần: OK thì lưu `isPaidReferrer`; máy không có Play
    (`FEATURE_NOT_SUPPORTED`) thì lưu `false`; lỗi khác / mất kết nối dịch vụ
    thì không lưu, lần mở sau đọc lại.
  - Attribution Adjust (lấy bằng `Adjust.getAttribution` lúc khởi tạo và
    listener attribution): network rỗng thì bỏ qua; chứa "organic" (không phân
    biệt hoa thường) hoặc bằng "Untrusted Devices" thì không phải marketing;
    còn lại là marketing. Lưu `isMarketingUser`.
  - Không có token Adjust (`adjustEnabled = false`): coi như attribution đã có,
    chỉ còn Install Referrer.
  - Kết quả: referrer cho thấy quảng cáo thì `true`, còn lại theo Adjust
    (`true` / `false` / `null` = chưa biết).
  - Splash gọi `awaitAudience(2 giây)`, trả số ms đã chờ để trừ vào thời gian
    tối thiểu: chờ referrer; rồi nếu nguồn user còn `null` và (`ads_profile = 2`
    hoặc chưa có cấu hình) thì chờ attribution. Lần sau có kết quả lưu nên
    không chờ.
- Máy test (`NativeAds.preloadCheck`, `AdAudience.onCheckNativeLoaded`):
  - Chỉ chạy khi `ads_profile = 3`, không Premium, native được phép, SDK sẵn
    sàng; mỗi lần mở app một lần (Splash gọi, SDK chưa dùng được thì chờ tới
    khi dùng được).
  - ID: `native_check` của bộ full nếu bật và có ID native, không thì bộ basic
    (`AdConfigDocument.nativeCheckIds`). Không theo bộ của user, vì bộ đó lại
    phụ thuộc kết quả check.
  - Tải đúng 1 native (unit không bidding), qua cổng mạng và nghỉ sau no-fill
    như mọi lượt tải (`mayLoad`); không tải bù, không tải lại.
  - Headline (bỏ khoảng trắng đầu) bắt đầu bằng "Test Ad", không phân biệt hoa
    thường, thì là máy test; headline khác thì không; headline rỗng thì bỏ qua.
    Tải lỗi giữ kết quả cũ. Lưu `isTestAdDevice`.
  - Ad không bỏ phí: `native_home_feed` lấy nó trước chuỗi ID riêng; không ai
    lấy thì nằm trong kho tới hết hạn.
- Chọn bộ (`resolveAdProfile`): Premium thì off; `ads_profile = 2`: marketing
  `true` thì full, còn lại (kể cả chưa biết) basic; `ads_profile = 3`: máy test
  `true` thì basic, còn lại (kể cả chưa check) full. `AdPolicy.profile` tính lại
  mỗi lần đọc nên kết quả mới áp ngay.
- Ba kết quả lưu trong `AppPreferences` (`isPaidReferrer`, `isMarketingUser`,
  `isTestAdDevice`, kiểu `Boolean?`).

**core_ads trước khi làm:** chỉ có luật chọn bộ (`AdsProfile.scenarioFor`,
`AdScript.selectScenario`, `updateAudience`) nhận `isMarketingUser` /
`isTestDevice` kiểu `bool` từ app; app tự tính, tự chờ, tự lưu. Không xử lý
`native_check`. `ads_profile` sai thì cả file bị từ chối.

**Đã làm:**

Nguồn user (`lib/src/audience/`):

- `InstallReferrerSource`: chép từ Android (`isGoogleAds`, `isAdjustTracker`,
  `isPaid`, `source`).
- `AdAudience` (`ChangeNotifier`): lưu 3 giá trị `bool?` trong
  SharedPreferences (`core_ads.is_paid_referrer`, `core_ads.is_marketing_user`,
  `core_ads.is_test_ad_device`); kết quả nhận được trong lần mở này thắng bản
  lưu. `start()` đọc bản lưu rồi đọc referrer một lần (OK lưu, không hỗ trợ lưu
  `false`, lỗi không lưu). `loadStored()` chỉ chờ bản lưu. `onAdjustAttribution`
  phân loại như Android; `onCheckNativeHeadline` đọc "Test Ad" (iOS thêm
  "Test mode", điểm đã chốt 5). Kết quả đổi thì
  báo listener.
- `awaitAudience(timeout 2 giây, needsAttribution)`: chờ referrer, rồi chờ
  attribution nếu nguồn còn `null` và cần; trả thời gian đã chờ.
- Plugin Android: `com.android.installreferrer:installreferrer:2.2`,
  `InstallReferrerReader.kt` (trả một lần, luôn `endConnection`), channel
  `core_ads/install_referrer`. iOS không có referrer (Dart trả `null`, coi như
  đã đọc).
- Package không phụ thuộc SDK Adjust: app chuyển network vào
  `ads.onAdjustAttribution(network)`. `adjustEnabled` (mặc định `false`): app
  không có Adjust thì không chờ attribution.

Chọn bộ:

- `AdsProfile.scenarioFor(isPremium, isMarketingUser: bool?, isTestAdDevice:
  bool?)`, `fromJson` lỏng như Android: thiếu / sai thì `1` (sai thì log
  `[CORE_ADS][REMOTE_CONFIG_ERROR]`), nhận cả số dạng chuỗi.
- Bỏ `AdScript.selectScenario`, `AdScenarioController.updateAudience`,
  `switchScenario` công khai và tham số `scenario` của `applyRemoteJson`; bỏ lỗi
  `scenario_required`.
- `AdScenarioController`: tham số mới `isPremium`, `adjustEnabled`,
  `nativeCheckReuseKey`; hàm `awaitAudience({source})`, `onAdjustAttribution`,
  `setPremium` (Future xong khi đã đổi bộ, kể cả khi phải chờ luồng đang chạy);
  `audience` để đọc kết quả. Kết quả đổi thì tự đổi bộ (đang bận / có luồng
  toàn màn / Welcome Back thì đổi sau). `applyRemoteJson` chọn bộ theo
  `ads_profile` của JSON mới.
- `initialize()` lần đầu chờ đọc xong bản lưu (chỉ SharedPreferences, không chờ
  referrer) rồi mới chọn bộ: thử trên máy ảo thấy nếu không chờ thì app có
  `initialScript` khởi tạo bộ FULL rồi đổi sang BASIC ngay (khởi tạo 2 lần, lượt
  `native_check` bị huỷ và tải lại).

`native_check`:

- `AdScript.nativeCheck`: placement `native_check` của bộ full (bật, có
  `ad_ids.native`), không thì bộ basic, không theo bộ đang chạy.
- `AdScenarioCoordinator.nativeCheckStep`: chỉ khi `ads_profile = 3` và bộ
  không off; placement riêng `native_check.check`, template của `native_check`.
- Controller tải sau khi `initialize()` (hoặc `applyRemoteJson` sau khởi tạo)
  thành công, mỗi lần mở app một lần, qua cổng mạng và nghỉ no-fill; lỗi thì
  thôi, chỉ chạy lại khi lượt tải bị huỷ vì khởi tạo lại (`load_cancelled`).
- Headline đọc ở tầng native (`NativeCollapsibleState.headline`, Kotlin /
  Swift; channel `core_ads/native_ad`), vì factory chạy trước khi Dart nhận
  `onAdLoaded` và Dart của `google_mobile_ads` không đọc được headline.
- Dùng lại ad: `nativeCheckReuseKey` (vd `native_home_feed`). `NativeManager`
  của placement thuộc key đó, trước khi gửi request, lấy ad check
  (`NativeAdTransfer.transferNative`): tầng native vẽ lại chính `NativeAdView`
  theo factory / style của placement nhận và gắn sang key mới; impression /
  click / paid báo theo placement nhận; hạn dùng tính từ lúc ad check tải.
  Chuyển lỗi thì bỏ ad check, tải như thường. `MemoryAdsService` có bản giả để
  test.

Tài liệu, example:

- `APP_INTEGRATION.md` (bảng mục 0, mục 1 bước 1–5, mục 2, bảng vị trí mục 7,
  mục 9, checklist), `README.md` (ví dụ khởi tạo, `ads_profile`, Validation,
  mục mới "User groups", "Changing the user group mid-session", "Updating the
  script", consent), `ADS_LOAD_AND_CACHE.md` (lượt tải `native_check`, dùng
  lại ad, cache native). `ADS_SHOW.md` không đổi.
- Example: `demo_ad_config.dart` thêm `native_check` (2 bộ, `Tiny1`) và
  `--dart-define=DEMO_ADS_PROFILE=<0..3>` để đổi `ads_profile`;
  `ScriptedDemoAds` truyền `isPremium`, `nativeCheckReuseKey:
  native_home_feed`; chip ở Overview hiện kết quả của package (`unknown` /
  `true` / `false`) và giả lập attribution / headline / Premium qua API thật.
- Adjust (theo yêu cầu bổ sung): example thêm `adjust_sdk` 5.9.0 (chỉ
  example, package không phụ thuộc), `lib/ads/demo_adjust.dart` khởi tạo
  đầu tiên trong `main()` khi chạy với `--dart-define=ADJUST_APP_TOKEN=<token>`
  (debug: sandbox), giữ `network` của `attributionCallback` /
  `Adjust.getAttribution()` tới khi có controller rồi chuyển cho controller;
  controller gọi `awaitAudience` trước lần khởi tạo đầu.
  APP_INTEGRATION mục 1 bước 3 có `AppAdjust` (khởi tạo đầu tiên trong
  `main()` như `Application.onCreate` của base Android, giữ attribution tới
  khi `attach(ads)`), giải thích attribution / `AdjustEnvironment`;
  README và `example/README.md` cập nhật theo. Android không phải khai báo
  thêm: Install Referrer có trong core_ads, `play-services-ads-identifier` có
  qua SDK AdMob.

**Đã chốt** (21/12/2026):

1. Lưu dữ liệu: thêm `shared_preferences`.
2. API: bỏ hẳn `isMarketingUser` / `isTestDevice`. Example muốn giả lập thì
   tự sửa biến sau.
3. `native_check` là placement trong JSON như các ad khác (`type` / `ad_type`
   `native`, `ad_ids.native`, `template` riêng). Nơi dùng lại ad check để hiện
   thì vẽ bằng template của placement đó (vd dùng ở màn home thì vẽ bằng
   template native của màn home).
4. `ads_profile` sai (không phải 0–3): theo Android, coi như `1`.
5. iOS: headline "Test mode" cũng là máy test (quảng cáo mẫu của SDK iOS ghi
   "Test mode: …", không phải "Test Ad: …"). Android giữ đúng luật base.

**Test:**

- `flutter analyze` (package, example) sạch; `dart format` không đổi file nào;
  `flutter test` 386 pass; test của example 3 pass.
- Unit mới:
  - `test/ad_audience_test.dart` (14): `InstallReferrerSource` (Google Ads,
    Adjust tracker, mã hoá URL, chữ hoa, giá trị rỗng, organic, null);
    attribution (Organic, "… Organic …", Untrusted Devices, rỗng giữ kết quả);
    referrer quảng cáo thắng Adjust organic; kết quả referrer OK / không hỗ trợ
    / lỗi; lưu và đọc lại ở lần mở sau; kết quả trong lần mở thắng bản lưu;
    headline "Test Ad" / "  test ad" / khác / rỗng; "Test mode" là máy test chỉ
    trên iOS; listener chỉ báo khi đổi;
    `awaitAudience` (đồng hồ giả): chờ referrer rồi attribution, không chờ
    khi không cần / referrer quảng cáo / không có Adjust, hết 2 giây, có bản
    lưu thì không chờ.
  - `test/native_check_test.dart` (11, có iOS "Test mode" → basic): ID bộ full trước, basic khi full
    thiếu / tắt / không có ID; chỉ `ads_profile = 3` và bộ không off; headline
    "Test Ad" thì đổi sang basic (khởi tạo lại, check không chạy lại); headline
    khác giữ full và `native_home_feed` lấy ad check không gửi request mới, lượt
    sau mới tải; không có key thì không cho ad; profile 1 / 2 / Premium không
    check; mất mạng không tải, không chạy lại trong lần mở; cấu hình về sau
    khởi tạo vẫn check đúng 1 lần; bản lưu "máy test" chọn basic ngay lần khởi
    tạo đầu (1 lần khởi tạo).
  - `ad_script_test.dart`: luật chọn bộ với `bool?`; `ads_profile` sai (5, -1,
    2.5, chuỗi, bool) log và đọc là 1, "3" dạng chuỗi đọc được.
  - `ad_scenario_controller_test.dart`: bỏ API cũ; attribution về muộn đổi
    BASIC → FULL (Organic không đổi, cùng bộ không khởi tạo lại), Premium tắt
    quảng cáo; đổi bộ chờ luồng toàn màn xong; kết quả máy test đổi FULL →
    BASIC và JSON mới vẫn theo kết quả đó.
- Build: APK debug (Next-Gen) và app iOS simulator đều qua.
- Emulator Android (Pixel 10 Pro, `DEMO_ADS_PROFILE=3`, xoá dữ liệu app):
  - referrer `utm_source=google-play&utm_medium=organic` → không phải quảng
    cáo, nguồn user `unknown`;
  - `native_check` tải ID test, headline "Test Ad: Flood-It!" → máy test, tự
    đổi sang basic;
  - mở lại app: chỉ khởi tạo 1 lần với basic (sau khi sửa `initialize()`),
    check chạy 1 lần, cùng kết quả;
  - dùng lại ad: build tạm đổi tiền tố "Test Ad" để headline mẫu bị coi là ad
    thật (đã trả lại, bản cài trên máy ảo là bản thường): mở Home thì
    `native_home_feed` lấy ad check (log "moved / reused", không có request
    `native_home_feed`), vẽ theo `dark_card` của Home thay vì `Tiny1`,
    impression báo cho `native_home_feed`.
- Simulator iOS (iPhone 17 Pro, `DEMO_ADS_PROFILE=3`, cài mới): không có
  referrer; `native_check` tải, đọc được headline qua Swift; mở Home thì
  `native_home_feed` lấy ad check (không request mới, impression đúng), vẽ
  giống hệt lượt tải thường của `native_home_feed` trên iOS. AdMob native ad
  validator: "No implementation issues found". Sau khi thêm "Test mode" (cài
  mới lại): headline "Test mode: Flood–It!" → máy test, tự đổi sang basic.

**Phát hiện / chưa kiểm:**

- iOS: native mẫu của Google có headline "Test mode: …" (Android là
  "Test Ad: …"), nên theo đúng luật Android thì iOS không bao giờ nhận ra máy
  test. Đã thêm "Test mode" cho iOS (điểm đã chốt 5). Chưa kiểm ad thật của
  unit thật trả cho máy test iOS (chỉ kiểm ID mẫu của Google).
- iOS: `native_home_feed` (`dark_card`: nền tối, CTA vàng) hiện nền trắng, CTA
  xanh ngay cả với lượt tải thường, không liên quan mục này; chưa tìm nguyên
  nhân.
- Referrer có `gclid` / `adjust_reftag` thật: chỉ kiểm được khi cài từ Play qua
  link có tham số; chưa kiểm (đã có unit test).
- Attribution Adjust thật: example không tích hợp Adjust, chỉ giả lập qua
  `onAdjustAttribution`.
- Máy thật.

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
      (mục 17); mã lỗi tải trên iOS đổi (no-fill ra `no_fill` thay vì
      `invalid_request`, mục 2); package tự nhận diện nguồn user / máy test,
      bỏ `AdScript.selectScenario`, `updateAudience`, `switchScenario` công
      khai và tham số `scenario` của `applyRemoteJson`, thêm `isPremium` /
      `setPremium` / `onAdjustAttribution` / `awaitAudience`; `ads_profile` sai
      đọc là 1 thay vì từ chối file (mục 19).
- [ ] Cập nhật `README.md`, `APP_INTEGRATION.md`, `ADS_LOAD_AND_CACHE.md`,
      `ADS_SHOW.md` theo các mục đã làm.
- [ ] `flutter analyze` sạch, `flutter test` pass, `dart format` không đổi file
      nào.
- [ ] Chạy example trên Android và iOS: có mạng, mất mạng, Wi-Fi không ra
      internet, máy ngang.

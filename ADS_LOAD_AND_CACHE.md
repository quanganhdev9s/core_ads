# Ads Load And Cache

Tài liệu này mô tả cơ chế load, waterfall, preload, retry và cache hiện tại của
package.

Show lifecycle được mô tả riêng trong `ADS_SHOW.md`.

Khi thay đổi bất kỳ logic nào liên quan đến các phần sau, phải cập nhật file
này trong cùng thay đổi:

- `CoreAds.load`, `CoreAds.getStatus`
- hạn dùng (`AdExpiry`, `AppOpenManager.expiration`)
- `AdsRepository.load`, `AdsRepository.getStatus`
- các manager trong `lib/src/ads/**`
- `GoogleAdsService.load`, `_loadWaterfall`, `clear`, `clearType`
- `NetworkGatedAdsService`, `AdsLoadBackoff` (chặn request khi mất mạng / đang
  nghỉ sau no-fill)
- `AdPlacement.preloadAfterShow`
- `AdUnitId`, `AdUnitIds`
- retry hoặc `clearOnDispose` của `AdsBanner`, `AdsNative`, `AdsCollapsibleNative`
- trả native theo impression (`NativeManager.release`, `CoreAds.releaseNative`)
- `CoreAds.initialize` khởi tạo lại (`AdsRepositoryImpl.handOverTo`)
- vé lượt tải của `GoogleAdsService` (`_requests`)
- inter Splash về muộn (`AdScenarioCoordinator.lateSplashInterFor`)

## Khái Niệm

### AdResult

`AdResult<T>` thể hiện kết quả của một operation async.

Ví dụ:

- `CoreAds.initialize(...)`
- `CoreAds.load(placement)`
- `CoreAds.showInterstitial(placement)`
- `CoreAds.showRewarded(...)`

`AdResult.success` nghĩa là operation vừa gọi thành công.
`AdResult.failure` nghĩa là operation vừa gọi thất bại và có `AdFailure`.

`AdResult` không đại diện cho trạng thái cache lâu dài của placement.

### AdLoadStatus

`AdLoadStatus` thể hiện trạng thái load/cache hiện tại của một placement.

Các trạng thái hợp lệ:

- `idle`: chưa load, đã clear, đã show xong và không còn ad ready, hoặc manager chưa tồn tại.
- `loading`: đang có request load.
- `ready`: đã load thành công và có ad cache sẵn sàng.
- `failed`: lần load gần nhất thất bại.

`shown`, `dismissed`, `impression` thuộc show lifecycle, không thuộc load
status. Các trạng thái đó đi qua `AdsCallbacks`.

## Load Flow Chung

Ứng dụng gọi:

```dart
await CoreAds.load(placement);
```

Luồng hiện tại:

1. `CoreAds.load` kiểm tra repository đã initialize chưa.
2. Nếu chưa có repository, trả `AdResult.failure(AdFailure.notReady())` và emit load status `failed`.
3. `AdsRepositoryImpl.load` emit `AdLoadStatus.loading`.
4. Repository chọn manager theo `placement.type`.
5. Manager kiểm tra điều kiện load.
6. Manager gọi `AdsService.load` qua lớp bọc `NetworkGatedAdsService`: máy
   chắc chắn mất mạng thì trả `offline` ngay, chuỗi ID đang nghỉ sau no-fill
   thì trả `backing_off` ngay; cả hai không gọi SDK (mục Mất Mạng, mục Nghỉ Sau
   No-Fill).
7. `GoogleAdsService` load theo ad unit id hoặc waterfall.
8. Repository emit:
   - `AdLoadStatus.ready` nếu result success.
   - `AdLoadStatus.failed` nếu result failure.
9. Repository trả `AdResult` cho caller.

`CoreAds.getStatus(placement)` đọc status từ manager hiện có. Nếu manager chưa
tồn tại, trả `AdLoadStatus.idle` và không tạo manager mới.

## Điều Kiện Được Load

### Tất Cả Ad Types

Manager chỉ load khi consent cho phép request ads:

```dart
consentManager.canRequestAds == true
```

Nếu không được request ads:

- status chuyển `failed`.
- trả `AdResult.failure(AdFailure.consentDenied())`.

### Banner Và Native

`BannerManager` và `NativeManager` có guard cache:

- nếu status đang `ready`, `load()` trả success ngay.
- không gọi SDK load lại.

Điều này tránh dispose/recreate `AdWidget` không cần thiết. Ngoại lệ: native
quá hạn dùng (mục Hạn Dùng) được bỏ và tải lại.

`CoreAdSlot` được dựng lúc `AdScenarioController` chưa khởi tạo xong (đang
khởi tạo, hoặc khởi tạo lỗi và đang chờ thử lại theo
`AdsConfig.retryInitOnNetworkRestore`) thì khi khởi tạo xong chỉ dựng ad (và
tải) lúc màn chứa nó đang hiện: route trên cùng, không phải tab ẩn, ticker
bật, app ở foreground. Slot ở màn khác tải khi màn đó hiện lại.

### Fullscreen Ads

Áp dụng cho:

- interstitial
- rewarded
- rewarded interstitial
- app open

Các manager fullscreen có guard:

- nếu status `ready`, `load()` trả success ngay.
- nếu đang có `_loadFuture`, các lần gọi `load()` tiếp theo dùng chung future đó.
- nếu status `idle` hoặc `failed`, sẽ load mới.

Mục tiêu là tránh nhiều load request song song và tránh mất ad cache đang ready.

### Mất Mạng

`AdsNetwork` (`lib/src/core/network/ads_network.dart`) đọc trạng thái mạng
từ hệ điều hành, không tự gửi request đi kiểm, ở hai mức như `NetworkState` của
base Android:

| Mức | Android | iOS | Sai khi | Dùng để |
|---|---|---|---|---|
| `hasInternet` | mạng mặc định có `NET_CAPABILITY_INTERNET` | `NWPath` `.satisfied` (`connectivity_plus`) | máy bay, tắt Wi-Fi và dữ liệu | gửi request hay không |
| `isOnline` | mạng đó có `NET_CAPABILITY_VALIDATED` | package tự kiểm: `captive.apple.com` trả "Success" trong 1 giây | thêm Wi-Fi không ra internet, Wi-Fi bắt đăng nhập | chờ ad, refresh ô |

- Android: plugin của package (`AdsNetworkStream.kt`, kênh `core_ads/network`)
  nghe callback mạng mặc định và gửi cả hai mức sang Dart. iOS: đường mạng từ
  `connectivity_plus`; iOS không cho app biết mạng có ra internet không nên
  `AdsIosNetworkSource` (`ads_internet_check.dart`) tự kiểm bằng 1 request GET
  tới `http://captive.apple.com/hotspot-detect.html`, hạn 1 giây (tính cả DNS,
  kết nối, trả lời). Lỗi mạng, chuyển hướng hay trang khác (trang đăng nhập
  Wi-Fi) là không ra ngay. Quá hạn lúc đang có mạng thì kiểm lại ngay 1 lần,
  quá hạn 2 lần liên tiếp mới là không ra (lần kiểm đầu lúc mở app có thể quá
  1 giây vì máy bận, DNS chưa có sẵn). Lỗi không phải lỗi mạng thì coi là có.
- Bật log debug thì mỗi lần trạng thái mạng đổi (cả hai nền tảng) log
  `network: AdsNetworkStatus(...)`, mỗi lần iOS kiểm log `network check: ...`.
- Lúc iOS kiểm: lúc bắt đầu nghe và mỗi khi đường mạng đổi; kiểm trượt thì thử
  lại sau 2, 4, 8, 16, 30 giây rồi mỗi 30 giây tới khi qua hoặc đường mạng đổi
  (đăng nhập Wi-Fi xong không làm đường mạng đổi), ngừng khi app ở nền; app
  quay lại mà lần trước trượt hoặc lần qua gần nhất cũ hơn 30 giây. Đang kiểm
  thì giữ giá trị cũ: mới mở app là có mạng, vừa có mạng lại là chưa.
- Chưa đọc được (chưa khởi tạo, kênh lỗi, thiếu quyền) thì coi là có mạng.
- Chỉ theo dõi mạng thật khi `CoreAds.initialize` dùng SDK thật (không truyền
  `repository` / `service`); test ép trạng thái bằng
  `AdsNetwork.instance.debugOverride`.

Chặn request:

- `AdsRepositoryImpl` đưa cho mọi manager service đã bọc
  `NetworkGatedAdsService`. `hasInternet` sai thì `load` trả
  `AdFailure.offline()` ngay, không gọi SDK; manager ghi status `failed` như
  một lần tải lỗi để chỗ đang chờ đi tiếp.
- Áp dụng cho mọi loại ad, kể cả banner và tải sẵn sau khi show.
- Máy có internet mà hệ thống chưa xác nhận (`hasInternet` đúng, `isOnline`
  sai) vẫn gửi request: chỉ chặn khi chắc chắn mất mạng.
- Ad đã nằm sẵn vẫn hiện được: chỉ chặn request, không chặn show.
- `offline` không phải no-fill: có mạng lại thì lần gọi sau tải ngay.

Giả lập (chỉ bản debug), như `ad_sim` của base Android:
`CoreAds.debugNetworkSimulation = AdsNetworkSimulation.offline` (như máy
bay) hoặc `.noInternet` (Wi-Fi không ra internet: `isOnline` sai, lượt tải treo
20 giây rồi trả `network_error`). Example có công tắc ở màn Overview.

### Nghỉ Sau No-Fill

Như `LoadBackoff` của base Android: cả chuỗi ID không ra ad thì chuỗi đó nghỉ
một lúc, để các lần gọi kế tiếp (mở lại màn, tải sẵn, hẹn giờ tải lại của ô)
không gửi lại cả chuỗi ngay. Mỗi lần thử lại là thêm vài request không khớp,
kéo match rate xuống khi fill thấp.

- Mốc nghỉ: 30 → 60 → 120 → 300 giây theo số lần lỗi liên tiếp, mốc cuối lặp
  lại. Tải được ad thì về 0. Đếm bằng đồng hồ không lùi (`Stopwatch`), chỉnh
  giờ máy không ảnh hưởng.
- Khoá theo loại ad + danh sách ID (`AdsLoadBackoff`,
  `lib/src/core/load/load_backoff.dart`): các placement cùng chuỗi ID dùng chung
  một khoảng nghỉ, kể cả banner (base Android giữ khoảng nghỉ banner theo từng
  ô).
- Tính vào khoảng nghỉ: lượt waterfall lỗi với `no_fill`, `invalid_request`,
  `internal_error` (AdMob nhận request mà không trả ad). Không tính: `offline`
  (không gửi request), `network_error`, mã hết giờ, `load_cancelled`, lỗi cấu
  hình / plugin. Base Android tính mọi lượt lỗi đã gửi request; core_ads bỏ lỗi
  mạng để ô trống vẫn tải ngay khi có mạng lại (mục Mất Mạng).
- ID sai không bị nghỉ: Android (Next-Gen SDK) báo ID sai là `network_error`
  (server trả HTTP 400 / 403), lỗi về trong chưa tới 1 giây. Bắt lúc QA qua log
  debug: mạng bình thường mà `code=network_error` ngay sau `START LOAD`.
- Trong lúc nghỉ, `NetworkGatedAdsService.load` trả `AdFailure.backingOff()`
  (`backing_off`) ngay, không gọi SDK; manager ghi `failed`, chỗ đang chờ đi
  tiếp. Mất mạng kiểm trước: vừa mất mạng vừa đang nghỉ thì trả `offline`.
- Reward và rewarded interstitial không nghỉ: user tự bấm xem.
- `CoreAds.loadBackoffRemaining(placement)` trả thời gian còn nghỉ
  (`Duration.zero` là tải được ngay); ô banner / native dùng để hẹn giờ.
- Khoảng nghỉ giữ qua `CoreAds.initialize` (JSON mới, đổi FULL / BASIC); chuỗi
  không còn trong cấu hình mới thì bị bỏ. `CoreAds.dispose` bỏ hết.
- Bật log debug thì thấy `no ad (no_fill), backing off 30s` lúc bắt đầu nghỉ
  và `no ad last time, backing off Ns more, request not sent` lúc bị chặn.

Mã lỗi của SDK: plugin trả nguyên mã từng nền tảng, hai bên đánh số khác nhau
(Android 3 = no fill; iOS 1 = no fill, 3 = lỗi máy chủ). `adLoadErrorCode`
(`lib/src/services/ad_error_codes.dart`) đổi theo nền tảng; trước bản 1.0.1,
no-fill trên iOS bị ghi thành `invalid_request`.

### Hạn Dùng

Ad đã tải mà chưa dùng không được giữ mãi: để lâu, lúc hiện có thể không còn
được trả tiền.

| Loại | Hạn tính từ lúc tải xong | Ở đâu |
|---|---|---|
| Native, interstitial, rewarded, rewarded interstitial | 1 giờ | `AdExpiry` (`lib/src/core/cache/ad_expiry.dart`) trong từng manager |
| App open | 60 phút | `AppOpenManager.expiration` |

Khi ad quá hạn (native / inter / reward / reward inter):

- `status` (và `CoreAds.getStatus`) trả `idle`, `canShow` trả `false`, nên
  luồng hiện coi như chưa có ad và tải lại.
- `load()` giải phóng ad cũ (`AdsService.clear`) rồi tải ad mới.
- `show()` (fullscreen) giải phóng ad cũ và trả failure `expired`.

Native chỉ tính hạn khi **chưa gắn vào widget nào**. `CoreAds.nativeAd`
(widget dựng `AdWidget`) đánh dấu ad đã gắn (`NativeManager.markRendered`); từ
đó ad thuộc về widget, không bị bỏ vì hạn, vì bỏ đi sẽ làm mất ad đang hiện.
Lần tải mới (refresh, clear) tính hạn lại từ đầu.

App open: hết hạn khi show thì trả failure `expired`; `handleAppResume` gặp ad
hết hạn thì tải lại.

### Tải Sẵn Theo Luồng Của `AdScenarioController`

- Bù Splash (`splash_fallback`): `markSplashAdMissed(preload: true)` (hoặc
  `showSplashAds(..., preloadSplashFallback: true)`) tải ngay mọi bước của plan
  bù ở placement đầu danh sách (inter và / hoặc native theo `ad_type`, hoặc 1
  inter thường khi placement tắt). App truyền `true` khi user đi luồng lần đầu
  (chưa `setupCompleted`).
- Màn Welcome Back mặc định: mở màn mới tải native chân màn
  (`native_welcome_back.native`) và mọi bước của `on_resume`; không tải lúc app
  xuống nền. Native sau inter của `on_resume` (`<resume>.native_inter`) là
  placement riêng, dùng `ad_ids.native` của chính `on_resume`, nên không tranh
  ad với native chân màn. Native chân màn theo impression như mọi `AdsNative`
  (xem "Native Theo Impression"): đóng màn thì ad đã có impression bị bỏ, lần
  sau tải mới; ad chưa kịp hiện được giữ cho lần quay lại sau.
- Nút Continue của màn mặc định chỉ dùng ad đã tải xong (không chờ thêm); lượt
  tải chưa xong vẫn chạy tiếp cho lần sau.
- Native full Onboarding (`type: onboarding`): lần đầu app gọi
  `preloadNative(key)` lúc vào Onboarding. Sau đó `showOnboardingAds` ở 1 trang
  trong `pages` trả kết quả thì package tự tải sẵn cho trang sau trong `pages`
  (nếu còn trang sau và placement bật). Luồng chỉ trả kết quả khi native cũ đã
  gỡ hẳn: lúc bị huỷ native bỏ ad đã có impression (xem "Native Theo
  Impression"), tải sớm hơn thì `NativeManager` thấy ad cũ còn `ready` nên bỏ
  qua lệnh tải, rồi ad cũ bị dọn. Ad chưa có impression (user đóng trước khi
  native kịp hiện) thì giữ cho trang sau, không tải thêm. Lệnh tải trùng trong
  lúc đang tải dùng chung lượt tải.
- `native_check` (chỉ khi `ads_profile: 3`, không Premium): sau khi
  `initialize()` (hoặc `applyRemoteJson` sau khởi tạo) thành công, controller
  tải 1 native ở placement riêng `native_check.check`, ID lấy từ bộ `full`
  trước, không có thì `basic`, template của `native_check`. Mỗi lần mở app 1
  lần: qua cổng mạng và nghỉ sau no-fill như mọi lệnh tải; tải lỗi hay không
  có mạng thì thôi, không thử lại (chỉ tải lại khi lượt tải bị huỷ vì khởi tạo
  lại, `load_cancelled`). Tải xong thì đọc headline ở tầng native (Kotlin /
  Swift) để biết máy test; Dart của `google_mobile_ads` không đọc được
  headline.
- Dùng lại ad của `native_check` (`nativeCheckReuseKey`, như
  `native_home_feed` của base Android): lần tải của placement native thuộc key
  đó (`<key>.native`, `<key>.native@<template>`…) trước khi gửi request hỏi
  `native_check.check` có ad sẵn không. Có thì chuyển ad sang (ad chỉ dùng 1
  lần, lượt sau tải mới): tầng native vẽ lại chính `NativeAdView` theo factory /
  style của placement nhận và gắn sang key mới; impression / click / paid báo
  theo placement nhận; hạn dùng tính từ lúc ad check tải xong. Chuyển lỗi
  (view đã bị huỷ, template không có) thì bỏ ad check và tải như thường. Đổi
  bộ quảng cáo / khởi tạo lại CoreAds thì ad check theo quy tắc chung (xem
  "Khởi Tạo Lại Giữ Ad Đã Tải"): còn `native_check.check` với cùng ID thì
  giữ.

## Waterfall

Một placement có thể dùng single ad unit id:

```dart
AdUnitIds({
  placement: 'ca-app-pub-xxx/unit',
})
```

Hoặc dùng typed config để hỗ trợ waterfall:

```dart
AdUnitIds.typed({
  placement: AdUnitId.waterfall([
    'ca-app-pub-xxx/high',
    'ca-app-pub-xxx/mid',
    'ca-app-pub-xxx/backfill',
  ]),
})
```

Waterfall áp dụng trong `GoogleAdsService` cho:

- banner
- native
- interstitial
- rewarded
- rewarded interstitial
- app open

Quy trình waterfall:

1. Lấy list ad unit ids từ `AdUnitIds.idsFor(placement)`.
2. Nếu list rỗng, trả `missing_ad_unit_id`.
3. Thử load id ở index `0`.
4. Nếu success, cache ad và trả success.
5. Nếu fail, log failure và thử id tiếp theo.
6. Chỉ trả failure khi toàn bộ ids fail.

`onFailed`/load failure chỉ nên được app xem là fail cuối cùng của placement.
Các fail ở giữa waterfall là fallback nội bộ.

## Preload Sau Khi Show

`AdPlacement` có:

```dart
preloadAfterShow
```

Mặc định là `true`.

Áp dụng cho fullscreen managers:

- interstitial
- rewarded
- rewarded interstitial
- app open

Sau khi show success:

1. Manager set load status về `idle` vì ad fullscreen đã bị consume.
2. Nếu `preloadAfterShow == true`, manager gọi `load()` lại.
3. Nếu preload thành công, status quay về `ready`.
4. Nếu preload fail, status là `failed`.

Nếu `preloadAfterShow == false`, sau show success status giữ ở `idle`.

Banner/native không có preload sau show vì chúng không có show operation riêng.

## Retry

Package không tự retry vô hạn khi load fail.

### Widget Retry

`AdsBanner` và `AdsNative` có:

- `errorBuilder(context, retry)`
- `showRetryButton`

Khi user bấm retry:

- widget gọi lại `CoreAds.load(placement)`.
- nếu success, widget render `CoreAds.banner(...)` hoặc `CoreAds.nativeAd(...)`.
- nếu fail, widget tiếp tục hiển thị error.

### Refresh Chỉ Khi Màn Đang Hiện

`refreshRate` (`refresh_ms`) chỉ tải lại khi màn chứa ô đang hiện
(`isAdHostShowing` trong `lib/src/ads/ad_host_showing.dart`): app `resumed`,
route của ô ở trên cùng (không bị màn khác, dialog, sheet hay ad toàn màn che),
ticker bật (không ở tab đang ẩn) và không nằm trong `Offstage`.

| Ô | Đếm từ | Tới hạn lúc màn không hiện |
| --- | --- | --- |
| `AdsBanner` (`banner`, `banner_collapsible`) | lúc tải xong | chờ, màn hiện lại thì tải ngay |
| `AdsCollapsibleNative` lúc đang thu gọn | lúc native hiện | chờ, màn hiện lại thì tải native mới và mở rộng ngay |
| `AdsNative` (`native_as_banner`, native thu gọn lúc mở rộng) | lúc ad hiện | huỷ hẹn; màn hiện lại thì đếm lại đủ `refreshRate` |
| `AdsFullScreenNative` | lúc ad hiện | hẹn lại sau `refreshRate` |

- Màn hiện lại được biết qua route (`ModalRoute`) / ticker
  (`didChangeDependencies`) và `WidgetsBindingObserver` (app `resumed`).
- Ô banner trống vì tải lỗi mà có mạng lại lúc màn đang ẩn: cũng chờ màn hiện
  lại mới tải.
- Base Android (`BannerSlotReloader`) làm giống `AdsBanner`: tới hạn lúc màn
  chưa `RESUMED` thì chờ, `onResume` thì tải ngay; base không xét vị trí cuộn.

### Ô Banner / Native Khi Mất Mạng

- Tới `refreshRate` (`refresh_ms`) mà `isOnline` sai: không `CoreAds.clear`,
  ô giữ ad đang hiện, hẹn lại sau `refreshRate`. Áp dụng cho `AdsNative`,
  `AdsBanner`, khung thu gọn của `AdsCollapsibleNative` và
  `AdsFullScreenNative`.
- Ô đang trống vì lượt tải trước lỗi: khi `isOnline` chuyển từ sai sang đúng
  thì tải lại ngay, không chờ `refreshRate`. `AdsNative` / `AdsBanner` ở màn
  đang bị che thì tải khi màn hiện lại. Ô đang có ad không tải lại khi mạng về.
- `CoreAds.clear` do app gọi vẫn xoá như thường.
- Hạn chế: máy có internet mà hệ thống không bao giờ xác nhận được thì ô không
  refresh (giống base Android).

### Ô Banner / Native Khi Đang Nghỉ Sau No-Fill

- Tới `refreshRate` mà chuỗi ID của ô đang nghỉ (ô khác cùng ID, lượt tải sẵn
  vừa lỗi): không `CoreAds.clear`, ô giữ ad đang hiện, hẹn lại lúc hết nghỉ
  (không theo `refreshRate`). Áp dụng cho `AdsNative`, `AdsBanner`, khung thu
  gọn của `AdsCollapsibleNative` và `AdsFullScreenNative`.
- `AdsNative` tải lỗi: thử lại sau cái dài hơn giữa `refreshRate` và khoảng
  nghỉ còn lại. Tới hạn mà vẫn còn nghỉ (vd chuỗi vừa lỗi thêm ở ô khác) thì
  hẹn lại, không gửi lượt tải chỉ để báo lỗi. `AdsBanner` tới hạn lúc đang nghỉ
  cũng hẹn lại lúc hết nghỉ.
- Không có `refreshRate` thì ô không tự thử lại, như trước.
- `CoreAds.clear` do app gọi vẫn xoá; lượt tải sau đó trả `backing_off` nếu
  còn nghỉ (giống khi mất mạng).

### SDK Tự Refresh Banner (AdMob Console)

Khác `refreshRate` (package tự đếm, tải banner mới): ad unit bật tự refresh
trên AdMob console thì SDK tự tải lại trên chính `BannerAd` đang hiện và gọi
lại listener của nó (`onAdLoaded` / `onAdFailedToLoad`).

- Nhận biết: listener của ad đang nằm trong cache (`_bannerAds[placement]`)
  được gọi lại là lượt refresh; lượt tải đầu và các ID waterfall chưa vào
  cache.
- Refresh lỗi: không `dispose`, không bỏ khỏi cache (SDK giữ banner cũ trên
  màn và thử lại ở chu kỳ sau; huỷ thì ô trống và mất luôn lượt tự refresh).
  `getStatus` vẫn `ready`; lỗi giữ ở `CoreAds.bannerRefreshFailure(placement)`.
  Báo `AdsCallbacks.onFailed` (`isRefresh: true`) và
  `AdsBanner.onRefreshFailed`. Không tính vào nghỉ sau no-fill (không phải
  request của app).
- Refresh thành công: `bannerRefreshFailure` về null, báo
  `AdsCallbacks.onLoaded` (`isRefresh: true`) và `AdsBanner.onRefreshed`.
- Tải mới, `CoreAds.clear` hay rời màn xoá ad cũng xoá lỗi refresh.
- Chỉ iOS: plugin `google_mobile_ads` 9.3.0 bản Next-Gen trên Android không
  gắn callback refresh cho `BannerAd`, nên Dart không nhận được gì (SDK vẫn
  refresh, lỗi vẫn giữ banner cũ).
- Base Android không dùng tự refresh của AdMob (`refresh_ms` do app đếm), nên
  khuyên tắt refresh trên console khi dùng `refreshRate`.
- Test: `test/banner_refresh_test.dart`.

### Waterfall Không Phải Retry

Waterfall là fallback trong một lần load operation.

Ví dụ 3 ids:

```text
id_0 fail -> id_1 fail -> id_2 success
```

Vẫn được xem là một lần `CoreAds.load` success.

### Fullscreen Retry

Fullscreen không tự retry sau load fail.

Ứng dụng có thể gọi lại:

```dart
await CoreAds.load(placement);
```

hoặc dùng UI listener/status để hiện nút retry.

## Cache

Cache được lưu theo `AdPlacement`.

`GoogleAdsService` giữ các map riêng:

- `_bannerAds`
- `_interstitialAds`
- `_rewardedAds`
- `_rewardedInterstitialAds`
- `_appOpenAds`
- `_nativeAds`

Repository cũng giữ manager theo placement:

- `_bannerManagers`
- `_interstitialManagers`
- `_rewardManagers`
- `_rewardedInterstitialManagers`
- `_appOpenManagers`
- `_nativeManagers`

Vì key là `AdPlacement`, nếu app cần 2 banner/native cùng hiển thị đồng thời,
nên dùng 2 placement khác nhau. Hai placement có thể dùng cùng ad unit id.

Không dùng cùng một placement cho 2 `AdWidget` đồng thời, vì cùng một native/banner
ad instance không thể mount ở nhiều vị trí trong widget tree.

## Cache Theo Ad Type

### Banner

- Load success cache `BannerAd` vào `_bannerAds[placement]`.
- `BannerManager` status `ready` nghĩa là có cached banner.
- Khi load mới thực sự chạy, service dispose cached banner cũ trước.
- `AdsBanner` mặc định `clearOnDispose: false`: widget dispose thì banner vẫn
  nằm trong cache cho lần sau. `clearOnDispose: true` thì gọi
  `CoreAds.clear(placement)` khi widget cuối cùng dùng placement rời đi.
- Banner collapsible (`banner_collapsible`, `config.collapsible`) luôn bị xoá
  như `clearOnDispose: true`: trên Android SDK chỉ đóng phần bung ra (cửa sổ
  popup) khi banner bị huỷ, giữ trong cache thì phần bung ra nổi trên màn
  trước sau khi Back. Quay lại màn thì tải banner mới (base Android cũng huỷ
  `AdView` khi đóng Activity).
- Banner collapsible bị UI Flutter khác che (route bị đè, hoặc hit test sau
  frame thấy UI khác nằm trên): ô bỏ `AdWidget` rồi gọi `CoreAds.clear` (huỷ
  ad) nếu đã gắn, trừ khi ô khác cùng placement đang không bị che (ad chuyển
  sang đó). Lệnh tải lại do xoá cache báo về lúc đang che thì hoãn; hết che
  mới tải banner mới (1 request). Chi tiết: `ADS_SHOW.md`, mục "Banner
  Collapsible Bi UI Flutter De Len".
- Banner collapsible tải xong lúc bị che hay app ở nền: ad nằm sẵn trong cache,
  ô vẫn hiện khung chờ; thấy hết che mới gắn ad (không tải lại). Mỗi lần tải
  xong đều chờ hit test xác nhận không bị che rồi mới gắn.

### Native

- Load success cache `NativeAd` vào `_nativeAds[placement]`.
- `NativeManager` status `ready` nghĩa là có cached native ad (còn hạn, hoặc
  đã gắn vào widget).
- Khi load mới thực sự chạy, service dispose cached native cũ trước.
- `AdsNative` mặc định `clearOnDispose: false`: theo impression (xem "Native
  Theo Impression"). `clearOnDispose: true` thì luôn bỏ ad khi widget cuối
  cùng dùng placement rời đi.
- Ad đã có impression mà không còn gắn vào widget nào (`isSpent`) được báo
  `idle` như ad quá hạn; lần tải sau bỏ nó và lấy ad mới.
- Nếu cùng màn có nhiều native widgets, mỗi widget nên có placement riêng.
- Ad của `native_check.check` chỉ nằm trong cache tới khi placement của
  `nativeCheckReuseKey` lấy (xem "Tải Sẵn Theo Luồng"); không truyền key thì ad
  nằm đó tới hết hạn / khởi tạo lại.

### Interstitial

- Load success cache `InterstitialAd` vào `_interstitialAds[placement]`.
- Load success ghi lại màn hình đang ngang hay dọc
  (`InterstitialManager.loadedInLandscape`, `CoreAds.interstitialLoadedInLandscape`):
  SDK hiện inter theo chiều lúc tải, native toàn màn sau inter khoá theo chiều
  này.
- Inter Splash về muộn được placement inter lặp lại dùng trước (xem "Inter
  Splash Về Muộn"); inter chưa hiện của placement cùng chuỗi ID được placement
  chưa có ad lấy (xem "Lấy Ad Chưa Dùng Của Placement Cùng Chuỗi ID").
- Show success dispose/remove ad trong service callback.
- Gọi show mà 5 giây không phủ màn (`fullscreen_not_covered`, cả App Open):
  service dispose/remove ad, lần sau tải mới.
- Sau show, manager status về `idle`.
- Nếu `preloadAfterShow` true, manager load lại để tạo cache mới.

### Rewarded

- Với script quảng cáo, reward / reward inter chỉ tải khi user bấm xem
  (`AdScenarioController.showRewardAds`), không tải sẵn khi mở màn: phần lớn
  user không bấm. Chưa tải xong thì phủ màn chờ tối đa 15 giây; hết giờ thì lượt
  tải vẫn chạy, ad về nằm cache cho lần bấm sau (hạn 1 giờ).
- Load success cache `RewardedAd` vào `_rewardedAds[placement]`.
- Show success dispose/remove ad trong service callback.
- Reward callback chỉ gọi khi SDK xác nhận user earned reward.
- Sau show, preload theo `placement.preloadAfterShow`.

### Rewarded Interstitial

- Load success cache `RewardedInterstitialAd` vào `_rewardedInterstitialAds[placement]`.
- Show success dispose/remove ad trong service callback.
- Sau show, preload theo `placement.preloadAfterShow`.

### App Open

- Load success cache `AppOpenAd` vào `_appOpenAds[placement]`.
- Manager lưu `_loadedAt`.
- Show kiểm tra `_isShowing`, status `ready`, expiration và fullscreen cooldown.
- Show success dispose/remove ad trong service callback.
- Sau show, preload theo `placement.preloadAfterShow`.

## Không Bỏ Phí Ad Đã Tải

Theo base Android 1.0.2 (`AdIdPool`, `NativeAds.release`). Package vẫn quản
lý ad theo placement (trạng thái, hạn dùng, khoảng nghỉ, log theo key), nhưng
placement chưa có ad lấy được ad chưa dùng của placement khác cùng loại, cùng
chuỗi ID, nên dùng ad gần như kho theo ID của base.

### Native Theo Impression

`AdsNative` (cả `CoreAdSlot`, `AdsFullScreenNative`, native chân màn Welcome
Back) mặc định không xoá ad khi bị huỷ mà trả ad (`CoreAds.releaseNative`),
như `NativeAds.release` của base:

- Repository nghe `onImpression` của service (bọc callback trước khi gọi
  callback của app) và đánh dấu ad của `NativeManager`.
- Widget cuối cùng dùng placement rời đi lúc màn chứa nó đã đóng (pop, thay
  màn): ad đã có impression thì `CoreAds.clear` (lần mở sau tải ad mới); chưa
  có impression (user rời màn trước khi ad kịp hiện) thì giữ, hạn dùng tính
  tiếp từ giờ tải gốc (ad thôi được coi là đang gắn vào widget).
- Ad bị trả về mà chưa có impression thì placement khác cùng chuỗi ID lấy
  được (xem "Lấy Ad Chưa Dùng Của Placement Cùng Chuỗi ID").
- Ô bị huỷ khi màn vẫn mở (cuộn khỏi danh sách, đổi tab không giữ state) thì
  chưa trả: quay lại vẫn thấy ad đó, như RecyclerView của base. Màn đó đóng
  (`ModalRoute.popped`) mà không còn ô nào dùng placement thì trả.
- Ô đổi sang placement khác thì trả ad cũ ngay.
- Impression về sau khi đã trả: ad thành `isSpent`, lần tải sau lấy ad mới.
- Trả nhiều lần cũng như một lần. `clearOnDispose: true` vẫn luôn xoá.
- Repository tự cấp (không phải `AdsRepositoryImpl`): không làm gì.

### Khởi Tạo Lại Giữ Ad Đã Tải

`CoreAds.initialize` lần sau (`applyRemoteJson` với JSON mới, đổi bộ FULL /
BASIC, `native_check`, Premium) dùng tiếp service của lần trước (service do
CoreAds tự tạo, hoặc app truyền lại đúng service đó) rồi
`AdsRepositoryImpl.handOverTo` chuyển ad sang repository mới, đồng bộ ngay khi
repository mới bắt đầu được dùng:

- Placement còn trong cấu hình mới với cùng chuỗi ID (native: cùng template,
  style) thì giữ ad đã tải kèm giờ tải gốc, và nhận luôn lượt tải đang chạy
  (ad về thì vào repository mới, không tải lại).
- Placement đã tắt hoặc đổi ID: bỏ ad (`service.clear`), lượt tải đang chạy
  hết hiệu lực.
- Banner luôn bỏ (ô banner tải lại khi `CoreAdSlot` dựng lại).
- Ad toàn màn đang hiện để nguyên cho lượt hiện đó tự xong.
- Không có quyền tải ad (consent): bỏ hết.
- Mốc khoảng nghỉ của ad toàn màn chép sang repository mới.
- Khởi tạo lại lỗi: repository cũ dùng tiếp, service giữ cấu hình cũ, không
  huỷ gì.

### Ad Về Muộn

`GoogleAdsService` cấp một "vé" (`_requests`) cho mỗi lượt tải của mọi loại ad
(trước đây chỉ native). `clear`, `clearType`, `dispose` và lượt tải mới của
cùng placement làm vé cũ hết hiệu lực:

- Ad về với vé đã hết hiệu lực bị huỷ ngay, không cất vào cache (trước đây ad
  về sau `clear` / sau khởi tạo lại bị cất cho manager đã bỏ hoặc service đã
  huỷ, rò ad, lần tải sau lại huỷ nó rồi gửi request mới).
- Lỗi về muộn của lượt cũ không đụng tới ad của lượt mới.
- Chuỗi ID của lượt cũ dừng, không thử ID kế tiếp (`load_cancelled`).
- Lượt bị huỷ vẫn báo `onFailed` với mã `load_cancelled` như mọi lượt tải lỗi
  (native báo vậy từ trước, nay mọi loại ad); app đếm lỗi tải thì bỏ qua mã
  này.

Ad về sau khởi tạo lại không bị huỷ vì service dùng tiếp và vé còn hiệu lực
(xem trên).

### Lấy Ad Chưa Dùng Của Placement Cùng Chuỗi ID

Như kho ad theo ID của base (`AdIdPool`, `FullScreenAdCache`): placement chưa
có ad lấy ad đã tải mà chưa dùng của placement khác **cùng loại** (native lấy
native, inter lấy inter, App Open lấy App Open, reward lấy reward, reward
inter lấy reward inter) và **cùng chuỗi ID** (`ad_ids` giống hệt, cùng thứ
tự), không gửi request. Khác chuỗi ID thì không lấy, để AdMob (tính theo ID)
và sự kiện của app (tính theo placement) không lệch nhau.

- Ad tải sớm nhất (hết hạn trước) được lấy trước. Ad giữ giờ tải gốc.
- Native: chỉ lấy ad **đã bị trả về** (xem "Native Theo Impression": màn đóng
  mà chưa có impression, hoặc ad về sau khi màn đã đóng) và từ đó placement
  của nó chưa được gọi tải lại. Native tải sẵn cho màn sắp mở (vd native sau
  inter, native trang sau) không bị lấy: màn đó đang chờ nó, và placement lấy
  sẽ gắn ad lên màn ngay nên không trả lại được. Ad được vẽ lại bằng template /
  style của placement nhận (`transferNative`, chỉ với template của package;
  factory của app thì không chuyển được, placement nhận tự tải). Trong lúc
  chuyển, lượt tải của placement cho đợi kết quả.
- Inter, App Open, reward, reward inter: lấy ad còn hạn, không đang hiện, không
  có lượt tải đang chạy, lúc placement nhận được tải (trước khi gửi request) và
  lúc sắp hiện mà chưa có ad (`showInterstitial`, `showAppOpen`,
  `showRewarded`, luồng của `AdScenarioController` trước khi mở màn chờ). Placement
  cho đi thành chưa có ad; lần tải / lần hiện sau của nó lấy lại ad rảnh của
  placement khác hoặc gửi request. Vì vậy mỗi chuỗi ID thường chỉ có một ad
  rảnh, như base: ai hiện trước dùng trước.
- Placement nhận được báo `onLoaded` (không có request mới); impression, click,
  doanh thu (`onPaid`, gửi Adjust) sau đó tính cho placement nhận. `adUnitId`
  trong sự kiện vẫn là ID thật đã tải.
- Placement cho đi nhận `AdsLoadNotifier` mới (`idle`).
- API: `CoreAds.takeLoadedAd(placement)` (app gọi khi muốn biết có ad để hiện
  ngay trước khi tự mở màn chờ; tải và hiện của package đã tự gọi). Log:
  `<key>: took unused ad of <key>`, `<key>: took unused native of <key>`.
- Không lấy khi không có quyền tải ad (consent). Banner không lấy (gắn theo ô,
  như base).

### Inter Splash Về Muộn

Splash hết `splash_timeout_ms` rồi ad inter của nó mới về: Splash chỉ hiện một
lần nên ad đó nằm tới hết hạn. Như base Android (`interLookupIds`: tìm ID
Splash trước rồi tới ID của placement), placement `type: inter` lặp lại
(`inter_home`, `inter_inapp`…) lấy ad đó trước ad của chính nó, kể cả khác
chuỗi ID (`AdScenarioCoordinator.lateSplashInterFor`):

- Ad Splash là ad inter đã tải, còn hạn của một placement `type: splash` bất
  kỳ.
- Không áp cho placement trong `splash_fallback` (đã có lần hiện bù riêng).
  Khác base: package không biết placement inter nào chỉ hiện một lần (base
  loại Language, inter sau Onboarding), nên mọi placement `type: inter` khác
  đều dùng.
- Lúc có ad Splash, `preloadScenario` không tải inter của placement.
- Ngay trước khi hiện (khoảng nghỉ cho phép), ad Splash chuyển sang placement;
  ad của placement (nếu có) sang Splash, để inter lặp lại sau lấy. Khoảng nghỉ
  chưa hết thì không chuyển: lần này không hiện, ad Splash để cho lần sau.
- Khoảng nghỉ, khoá toàn màn, nhịp `step`, mốc đã hiện tính cho placement
  đang hiện; `onBeforeInterstitialShow` nhận placement đó. Sự kiện của SDK
  (hiện, impression, doanh thu) cũng mang placement đang hiện; AdMob vẫn tính
  doanh thu cho ID Splash (`adUnitId` trong sự kiện).
- API: `CoreAds.takeLoadedAd(placement, preferAdOf: splashInter)`,
  `CoreAds.hasInterstitialAd`.

## Clear Cache

Clear từng placement:

```dart
await CoreAds.clear(placement);
```

Clear theo type:

```dart
await CoreAds.clearType(AdType.interstitial);
```

Khi clear:

1. Repository remove/dispose manager tương ứng.
2. Service remove/dispose ad instance trong cache map.
3. `AdsReloadNotifier` báo widget visible reload lại nếu cần.

`clearType(type)` clear mọi placement đã có manager thuộc type đó, sau đó gọi
service clear theo type.

## Load Listener

`CoreAds.addLoadListener` cho UI listen tiến trình/kết quả của load operation
được phát ra khi app gọi `CoreAds.load(...)`.

Listener này không phải source of truth cho trạng thái cache hiện tại của
placement. Nếu UI cần biết trạng thái hiện tại sau các flow như show, clear,
hoặc preload nội bộ sau fullscreen show, hãy đọc `CoreAds.getStatus(placement)`.

```dart
CoreAds.addLoadListener((event) {
  final placement = event.placement;
  final status = event.status;
  final failure = event.failure;
});
```

`AdsLoadNotifier` dùng queue FIFO và `addPostFrameCallback` khi event phát ra
trong build/layout/paint frame.

Lý do:

- tránh listener UI gọi `setState` khi Flutter đang build.
- giữ đúng thứ tự event, ví dụ `loading -> ready`.

Nếu event đầu tiên phải defer sau frame, các event tiếp theo cũng vào queue để
không bị `ready` chạy trước `loading`.

## Những Điểm Cần Nhớ Khi Sửa Code

- Không thêm auto retry vô hạn nếu chưa có config rõ ràng.
- Không load lại khi placement đang `ready` trừ khi có clear/refresh chủ động.
- Không tạo manager mới chỉ để đọc status. Nếu manager chưa tồn tại, status là `idle`.
- Fullscreen ad sau show không còn cache cũ; status phải về `idle` trước khi preload.
- Banner/native dùng `AdWidget`; không share cùng placement cho nhiều widget đồng thời.
- Chặn request theo `AdsNetwork.hasInternet` (chỉ khi chắc chắn mất mạng);
  thôi chờ ad và quyết định refresh ô theo `AdsNetwork.isOnline`.
- Chặn request khi chuỗi ID đang nghỉ sau no-fill (`AdsLoadBackoff`); chỗ tự
  tải lại (ô, luồng chờ) hỏi `CoreAds.loadBackoffRemaining` trước để không mở
  màn chờ / xoá ad đang hiện chỉ để nhận `backing_off`.
- Khi thay đổi load/cache/preload/retry/waterfall, cập nhật file này.

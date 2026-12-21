# core_ads 1.0.1: những gì được cập nhật

Bản 1.0.1 của core_ads theo base Android 1.0.2 (`androidbasetemplate`, gồm cả
Next-Gen SDK 1.7.0) và một số yêu cầu thêm. File này chỉ ghi những gì đã làm
xong. Số mục giữ như lúc lên kế hoạch, vì code và tài liệu có chỗ trỏ tới
"`UPDATE_1.0.1.md` mục N"; mục 3, 4, 6, 7 chưa làm nên chưa có ở đây.

## App phải sửa

- **Android chỉ build với Next-Gen SDK 1.7.0:** build với
  `--dart-define=USE_NEXT_GEN_SDK=true`; thiếu cờ thì build dừng kèm thông báo.
  App tự đăng ký native factory Android thì dùng lớp Next-Gen
  (`com.google.android.libraries.ads.mobile.sdk.nativead.*`, gắn ad bằng
  `registerNativeAd`). Mediation là việc của app (mục 17).
- **Package tự chọn bộ quảng cáo** theo nguồn user và máy test (mục 19):
  - bỏ `AdScript.selectScenario`, `AdScenarioController.updateAudience`,
    `switchScenario` công khai, tham số `scenario` của `applyRemoteJson` và
    lỗi `scenario_required`;
  - thêm cho `AdScenarioController`: `isPremium`, `adjustEnabled`,
    `nativeCheckReuseKey`, `setPremium`, `onAdjustAttribution`,
    `awaitAudience`, `audience`.
- **Remote Config:** mọi lần mở app chờ fetch tối đa 5 giây trước
  `applyRemoteJson` lần đầu; lỗi / quá giờ thì dùng bản đã activate lần trước;
  JSON rỗng (lần cài đầu) thì không gọi `applyRemoteJson`, vẫn `initialize()`
  (mục 9).
- **Cờ tuổi:** `tagForChildDirectedTreatment`, `tagForUnderAgeOfConsent` của
  `AdsRequestConfig` bị deprecated, dùng `ageRestrictedTreatment` (mục 5).
- **Mã lỗi:** thêm `offline` (mục 1) và `backing_off` (mục 2). Trên iOS,
  no-fill nay là `no_fill` thay vì `invalid_request` (mục 2). App thống kê
  theo mã lỗi thì cập nhật theo.

## Hành vi đổi (không cần sửa code)

- Luồng toàn màn chờ ad tối đa 5 giây thay vì chờ không giới hạn (mục 12).
- Reward hiện xong tính vào khoảng nghỉ inter (mục 10).
- `CoreAdSlot` của banner mặc định là banner adaptive (mục 5).
- Banner collapsible bị huỷ khi rời màn hoặc bị UI của app che, hết che thì
  tải banner mới (mục 15, 16).
- Màn loading và native toàn màn mở trên Navigator gốc (mục 15).
- `refresh_ms` chỉ tải lại khi màn đang hiện (mục 14).
- `ads_profile` sai (không phải 0–3) đọc là `1`, không từ chối cả file
  (mục 19).

---

## 1. Xử lý offline

- Package theo dõi mạng hai mức (app không thấy): `hasInternet` (có đường
  mạng) và `isOnline` (đã ra internet: Android `NET_CAPABILITY_VALIDATED`, iOS
  tự kiểm ở mục 13).
- Chắc chắn mất mạng: không gửi request, trả `offline` ngay. Ad đã tải vẫn
  hiện được.
- Mạng chưa ra internet: request vẫn gửi nhưng không bắt user chờ. Không mở
  màn loading, lượt chờ đang chạy dừng; quay lại app mà chưa có ad sẵn thì
  không mở màn chờ / Welcome Back.
- Ô banner / native tới `refresh_ms` lúc chưa ra internet thì giữ ad, hẹn lại.
  Ô đang trống vì tải lỗi thì tải ngay khi có mạng lại (Android chờ
  `refresh_ms`).
- Debug: `CoreAds.debugNetworkSimulation` (`offline`, `noInternet`); example
  có công tắc ở màn Overview.

## 2. Nghỉ sau no-fill

- Cả chuỗi ID không ra ad (`no_fill`, `invalid_request`, `internal_error`) thì
  chuỗi đó nghỉ 30 → 60 → 120 → 300 giây (mốc cuối lặp lại); tải được thì về
  0. Placement cùng loại ad và cùng ID dùng chung một khoảng nghỉ.
- Trong lúc nghỉ: trả `backing_off`, không gọi SDK. Luồng toàn màn không mở
  màn loading / màn nền native cho ad đang nghỉ; inter đã sẵn vẫn hiện, bỏ
  native sau nó; quay lại app mà mọi ad đều đang nghỉ thì không mở gì.
- Ô banner / native tới hạn lúc chuỗi đang nghỉ thì giữ ad; ô tải lỗi thử lại
  lúc hết nghỉ.
- Không tính: mất mạng, `network_error`, hết giờ, lượt bị huỷ. Reward không
  nghỉ. ID sai trên Android báo về là `network_error` nên không bị nghỉ (đã
  chốt); bắt lúc QA qua log debug.
- API mới: `CoreAds.loadBackoffRemaining(placement)`.
- Sửa mã lỗi tải trên iOS: đọc theo `GADErrorCode` của iOS (trước đọc theo mã
  Android nên no-fill bị ghi thành `invalid_request`).
- Khác Android: Android tính mọi lần lỗi đã gửi request, banner nghỉ theo từng
  ô.

## 5. Lên `google_mobile_ads` 9.3.0

- `google_mobile_ads` 9.3.0: iOS SDK 13.13, UMP Android 4.0.0 / iOS 3.1.0
  (Android chạy Next-Gen 1.7.0, mục 17).
- Banner adaptive giữ bản thường như base (bản large của 9.3.0 cao gấp đôi).
- `CoreAdSlot` của banner mặc định `BannerAdConfig.anchoredAdaptive()` (trước
  là 320×50); bề ngang gửi SDK làm tròn xuống, tối thiểu 320 dp; khung chờ cao
  60 như shimmer của base. `AdsBanner` dùng trực tiếp vẫn mặc định 320×50.
- `AdsRequestConfig.ageRestrictedTreatment` (`unspecified` / `teen` /
  `child`). Hai cờ cũ vẫn dùng được: `true` thành `child`, `false` thành
  `unspecified`; đặt nhiều cờ thì lấy mức chặt nhất.
- Example: `--dart-define=DEMO_CONSENT=true` và nút "Privacy options" để thử
  UMP.

## 8. Onboarding

- `CoreAdSlot(onStatusChanged:)` báo `AdSlotStatus`: `pending`, `loading`,
  `loaded`, `shown`, `unavailable`; gọi ngoài lượt build nên app `setState`
  được.
- `showOnboardingAds` lúc quảng cáo chưa dùng được (đang khởi tạo / chờ thử
  lại) thì chờ khởi tạo tối đa 3 giây, nằm trong `readyTimeout`; hết giờ thì
  bỏ trang, mất mạng thì không chờ.
- Example làm lại Onboarding theo Android: chấm và nút Next nằm trong từng
  trang; Next giữ chỗ khi chưa hiện, hiện ở max(`next_delay_ms`, min(native có
  kết quả, 3 giây)); native trang N hiện thì tải trước native trang N + 1.
  Logic nút Next là của app (`APP_INTEGRATION.md` mục 5).

## 9. Tài liệu: Splash chờ cấu hình

- Chỉ sửa tài liệu (`APP_INTEGRATION.md` mục 1, 3, checklist; `README.md`):
  cách chờ Remote Config ở mục "App phải sửa", kèm code mẫu.

## 10. Reward tính vào khoảng nghỉ inter

- Reward và rewarded interstitial hiện xong không lỗi (kể cả user đóng sớm)
  thì ghi mốc như inter: inter sau đó chờ `inter_gap_ms`, App Open chờ
  `open_inter_gap_ms`. Reward vẫn không bị khoảng nghỉ chặn. Placement trong
  `inter_gap_ignore` không ghi.

## 11. Màn chờ khi bấm xem reward

- `showRewardAds(context, key, onRewardEarned:, loading:, readyTimeout:)` trả
  `AdRewardResult` (`rewarded` / `skipped` / `unavailable`).
- Có ad sẵn thì hiện ngay. Chưa có thì phủ màn chờ (mặc định `AdLoadingView`),
  chờ tối đa 15 giây; nút X đóng màn và trả `skipped`. Tải lỗi, hết giờ hoặc
  chưa ra internet thì màn đổi sang "Couldn't load ad" + "Try again" (đã dịch
  67 ngôn ngữ). Lượt tải không bị huỷ, lần bấm sau hiện ngay.
- Không chạy chồng với luồng toàn màn khác (`fullscreen_flow_active`).

## 12. Hạn chờ mặc định 5 giây cho luồng toàn màn

- `showFullscreenAds` và `showOnboardingAds` mặc định chờ ad tối đa 5 giây
  (`defaultFullscreenReadyTimeout`), hết giờ thì đi tiếp (`not_ready`), lượt
  tải vẫn chạy nền. Truyền `Duration.zero` thì chờ không giới hạn như trước.
- Không đổi: Splash (theo `splash_timeout_ms`), resume (5 giây), Welcome Back
  (3 giây), reward (15 giây).

## 13. iOS tự kiểm internet (Wi-Fi không ra internet)

- iOS không cho app biết mạng có ra internet không, nên package tự kiểm bằng
  một request tới `captive.apple.com` (hạn 1 giây; quá hạn 2 lần liền mới coi
  là không ra). Kiểm lúc bắt đầu, khi đường mạng đổi, khi app quay lại mà lần
  kiểm trước trượt hoặc đã cũ hơn 30 giây; trượt thì thử lại sau 2, 4, 8, 16,
  30 giây rồi mỗi 30 giây.
- Nhờ vậy trên iOS, Wi-Fi không ra internet / bắt đăng nhập cũng không bắt
  user chờ (mục 1). Android không đổi.
- Giới hạn: mạng bắt buộc qua proxy HTTP thì kiểm trượt dù ad vẫn tải được.

## 14. `refresh_ms` chỉ tải lại khi màn đang hiện

- `AdsBanner` và khung thu gọn của `AdsCollapsibleNative`: tới hạn
  `refresh_ms` lúc màn bị che hoặc app ở nền thì chờ, màn hiện lại thì tải
  ngay (như `BannerSlotReloader` của base).

## 15, 16. Màn ad toàn màn và banner collapsible

- Màn loading và native toàn màn mở trên Navigator gốc, phủ cả thanh tab /
  khung ngoài khi gọi từ màn trong Navigator lồng (như Activity của base).
- Banner collapsible luôn bị huỷ khi rời màn (như base huỷ `AdView` khi đóng
  Activity); quay lại thì tải banner mới.
- Phần bung ra của banner collapsible không còn nằm trên dialog / bottom sheet
  / màn app mở: route của banner bị đè, hoặc hit test 3 điểm thấy UI khác nằm
  trên, thì package bỏ `AdWidget`, giữ khoảng trống, huỷ banner; hết che thì
  tải banner mới. Ô khác cùng placement đang không bị che thì ad chuyển sang
  ô đó.
- Giới hạn: Android còn thấy phần bung ra khoảng 0,1–0,5 giây sau khi UI che
  mở; mỗi lần bị che tốn 1 request banner mới; UI không nhận chạm hoặc chỉ đè
  một phần dải banner thì không tính là che.

## 17. Android chỉ chạy Next-Gen SDK 1.7.0

- Native factory Kotlin của package dùng lớp Next-Gen.
- Build Android dừng kèm thông báo khi thiếu `USE_NEXT_GEN_SDK=true`; example
  tự thêm cờ trong `example/android/settings.gradle.kts`.
- Package không khai adapter mediation nào.

## 18. Biểu tượng AdChoices ở góc trên trái (Android, iOS)

- Mẫu native tự đặt `AdChoicesView` ở góc trên trái như base (nhánh Next-Gen
  của plugin bỏ qua `adChoicesPlacement`), góc phải để cho nút X / Next / thu
  gọn.
- Tiny1 và dải thu gọn có nút chữ: ô riêng cạnh CTA. Mẫu khác: ô ở góc thẻ,
  nội dung lùi 16 khi phần tử đầu không phải media; mẫu cao cố định lấy bớt lề
  dưới nên chiều cao ô không đổi. Nhãn "Ad" của mẫu Full dời sang 32.
- iOS: ô ở góc nằm trên viền và không bị góc bo cắt.

## 19. Package tự nhận diện user từ quảng cáo và máy test (`native_check`)

- Nguồn user (như base Android):
  - Play Install Referrer (Android) có `gclid` / `gbraid` / `wbraid` /
    `adjust_reftag` / `adjust_tracker` thì là user từ quảng cáo;
  - attribution Adjust do app chuyển vào `onAdjustAttribution(network)`:
    "organic" hoặc "Untrusted Devices" thì không phải marketing, còn lại là
    marketing. Package không phụ thuộc SDK Adjust; `adjustEnabled: false` thì
    không chờ attribution.
  - `awaitAudience` chờ tối đa 2 giây, trả thời gian đã chờ để trừ vào thời
    gian tối thiểu của Splash.
- Máy test: khi `ads_profile = 3`, mỗi lần mở app tải 1 native `native_check`
  (bộ full, không có thì bộ basic); headline bắt đầu bằng "Test Ad" (iOS thêm
  "Test mode") thì là máy test.
- Chọn bộ: Premium thì tắt; `ads_profile = 2`: marketing thì full, còn lại
  basic; `ads_profile = 3`: máy test thì basic, còn lại full. Kết quả đổi thì
  package tự đổi bộ (đợi luồng toàn màn đang chạy xong).
- Kết quả lưu trong SharedPreferences (thêm `shared_preferences`);
  `initialize()` lần đầu chờ đọc bản lưu rồi mới chọn bộ.
- `nativeCheckReuseKey` (ví dụ `native_home_feed`): placement đó lấy ad check
  để hiện thay vì gửi request mới, vẽ bằng template của placement đó.
- Example: thêm `adjust_sdk` 5.9.0 (chỉ example), chạy với
  `--dart-define=ADJUST_APP_TOKEN=<token>`; `--dart-define=DEMO_ADS_PROFILE`
  để đổi `ads_profile`.

# core_ads 1.0.1: những gì được cập nhật

Theo base Android 1.0.2 và một số yêu cầu thêm. Mục 1–14 cùng số với bản kế
hoạch (code và tài liệu có chỗ trỏ tới "mục N"); mục 3, 5, 6 chưa làm. Mục 14
gộp cả mục 15 của bản kế hoạch nên các mục sau lùi một số. Cách dùng chi tiết ở
`README.md` và `APP_INTEGRATION.md`.

## App phải sửa

- Android build với `--dart-define=USE_NEXT_GEN_SDK=true`; native factory
  Android riêng của app dùng lớp Next-Gen (mục 15).
- Bỏ `AdScript.selectScenario`, `updateAudience`, `switchScenario` và tham số
  `scenario` của `applyRemoteJson`: package tự chọn bộ quảng cáo. App truyền
  `isPremium`, `adjustEnabled` và chuyển attribution Adjust vào
  `onAdjustAttribution` (mục 17).
- Mọi lần mở app chờ Remote Config tối đa 5 giây trước `applyRemoteJson` lần
  đầu; JSON rỗng thì chỉ `initialize()` (mục 8).
- Cờ tuổi: dùng `ageRestrictedTreatment` thay hai cờ cũ (mục 4).
- Mã lỗi mới `offline`, `backing_off`; trên iOS, no-fill nay là `no_fill` thay
  vì `invalid_request` (mục 1, 2).
- `showFullscreenAds` / `startResumeAds` không truyền `loading` nay có màn chờ
  `AdLoadingView`; muốn như cũ (không có màn chờ) thì truyền `loading: null`
  (mục 18).

## Đã cập nhật

- **1. Offline:** mất mạng thì không gửi request; mạng chưa ra internet thì
  không bắt user chờ ad. Ô đang có ad thì giữ, ô trống tải ngay khi có mạng
  lại.
- **2. Nghỉ sau no-fill:** chuỗi ID không ra ad nghỉ 30 → 60 → 120 → 300 giây,
  trong lúc nghỉ không gửi request (reward không nghỉ). API mới
  `CoreAds.loadBackoffRemaining`.
- **4. `google_mobile_ads` 9.3.0** (iOS SDK 13.13): banner adaptive giữ bản
  thường như base; `CoreAdSlot` của banner mặc định là adaptive.
- **7. Onboarding:** `CoreAdSlot(onStatusChanged:)` báo trạng thái ô; example
  làm lại nút Next theo Android.
- **8. Splash chờ cấu hình:** chỉ sửa tài liệu.
- **9. Reward tính vào khoảng nghỉ inter:** xem reward xong thì inter / App
  Open chờ như sau một inter.
- **10. Màn chờ reward:** `showRewardAds` phủ màn chờ tối đa 15 giây, có nút X
  và Try again khi tải lỗi.
- **11. Luồng toàn màn chờ ad tối đa 5 giây** (trước đây không giới hạn).
- **12. iOS tự kiểm internet** để nhận ra Wi-Fi không ra internet.
- **13. `refresh_ms` chỉ tải lại khi màn đang hiện.**
- **14. Banner collapsible:** huỷ khi rời màn hoặc bị dialog / màn khác
  che, hết che thì tải banner mới; màn ad toàn màn mở trên Navigator gốc.
- **15. Android chỉ chạy Next-Gen SDK 1.7.0.**
- **16. AdChoices ở góc trên trái** (Android, iOS).
- **17. Package tự nhận diện user** từ quảng cáo (Install Referrer, Adjust) và
  máy test (`native_check`) để chọn bộ quảng cáo.
- **18. Màn chờ mặc định cho inter và resume:** `showFullscreenAds` và
  `startResumeAds` không truyền `loading` thì phủ `AdLoadingView` trong lúc chờ
  ad (trước đây không có màn chờ). Không có nút đóng / Try again, Back không
  đóng. Splash, Onboarding không đổi.

# core_ads 1.0.1: những gì được cập nhật

Theo base Android 1.0.2 và một số yêu cầu thêm. Mục 1–15 giữ số như lúc lên
kế hoạch (code và tài liệu có chỗ trỏ tới "mục N"); mục 3, 4, 6, 7 chưa làm.
Mục 15 gộp cả mục 16 cũ nên các mục sau lùi một số. Cách dùng chi tiết ở
`README.md` và `APP_INTEGRATION.md`.

## App phải sửa

- Android build với `--dart-define=USE_NEXT_GEN_SDK=true`; native factory
  Android riêng của app dùng lớp Next-Gen (mục 16).
- Bỏ `AdScript.selectScenario`, `updateAudience`, `switchScenario` và tham số
  `scenario` của `applyRemoteJson`: package tự chọn bộ quảng cáo. App truyền
  `isPremium`, `adjustEnabled` và chuyển attribution Adjust vào
  `onAdjustAttribution` (mục 18).
- Mọi lần mở app chờ Remote Config tối đa 5 giây trước `applyRemoteJson` lần
  đầu; JSON rỗng thì chỉ `initialize()` (mục 9).
- Cờ tuổi: dùng `ageRestrictedTreatment` thay hai cờ cũ (mục 5).
- Mã lỗi mới `offline`, `backing_off`; trên iOS, no-fill nay là `no_fill` thay
  vì `invalid_request` (mục 1, 2).

## Đã cập nhật

- **1. Offline:** mất mạng thì không gửi request; mạng chưa ra internet thì
  không bắt user chờ ad. Ô đang có ad thì giữ, ô trống tải ngay khi có mạng
  lại.
- **2. Nghỉ sau no-fill:** chuỗi ID không ra ad nghỉ 30 → 60 → 120 → 300 giây,
  trong lúc nghỉ không gửi request (reward không nghỉ). API mới
  `CoreAds.loadBackoffRemaining`.
- **5. `google_mobile_ads` 9.3.0** (iOS SDK 13.13): banner adaptive giữ bản
  thường như base; `CoreAdSlot` của banner mặc định là adaptive.
- **8. Onboarding:** `CoreAdSlot(onStatusChanged:)` báo trạng thái ô; example
  làm lại nút Next theo Android.
- **9. Splash chờ cấu hình:** chỉ sửa tài liệu.
- **10. Reward tính vào khoảng nghỉ inter:** xem reward xong thì inter / App
  Open chờ như sau một inter.
- **11. Màn chờ reward:** `showRewardAds` phủ màn chờ tối đa 15 giây, có nút X
  và Try again khi tải lỗi.
- **12. Luồng toàn màn chờ ad tối đa 5 giây** (trước đây không giới hạn).
- **13. iOS tự kiểm internet** để nhận ra Wi-Fi không ra internet.
- **14. `refresh_ms` chỉ tải lại khi màn đang hiện.**
- **15. Banner collapsible:** huỷ khi rời màn hoặc bị dialog / màn khác
  che, hết che thì tải banner mới; màn ad toàn màn mở trên Navigator gốc.
- **16. Android chỉ chạy Next-Gen SDK 1.7.0.**
- **17. AdChoices ở góc trên trái** (Android, iOS).
- **18. Package tự nhận diện user** từ quảng cáo (Install Referrer, Adjust) và
  máy test (`native_check`) để chọn bộ quảng cáo.

# Quy tắc native ads trong cấu hình quảng cáo

Mỗi placement có `type` (vị trí) và `ad_type` (luồng). Native xuất hiện ở các
tổ hợp sau; `template` chọn layout và phải đúng nhóm. Tên template không tồn
tại (gõ sai) thì placement bị tắt riêng; tên đúng nhưng sai nhóm với `ad_type`
(vd web đổi sang `native_as_banner` mà còn giữ template Collap) thì bỏ template
đó, dùng mặc định của `ad_type` (cột bên dưới). Cả 2 đều có log
`[CORE_ADS][REMOTE_CONFIG_ERROR]`.

| `type` | `ad_type` | Nhóm template | Mặc định khi thiếu `template` | Hiển thị bằng |
|---|---|---|---|---|
| `native` | `native` | Big / Small / Tiny / Full | `Big1` | `CoreAdSlot` (Full: app tự đặt `AdsFullScreenNative`) |
| `banner` | `native_as_banner` | Small / Tiny | `Small1` | `CoreAdSlot` |
| `banner` | `native_as_banner_collap` | Collap | `Collap1` | `CoreAdSlot` (thu gọn tại chỗ, về mép trên / dưới theo `collapsible_position`) |
| `inter`, `splash`, `resume` | `native_as_inter`, `inter_then_native` | Full | `Full1` | `showFullscreenAds` |
| `onboarding` | `native` | Full | `Full1` | `showOnboardingAds` |

`native_as_banner_collap` là collapse của base. Tới `refresh_ms` (tính từ lúc
native hiện), slot tải native mới và mở rộng lại, kể cả khi user đã thu gọn.

Template riêng khai báo trong `templates` ở gốc file: `base` là template gốc,
các key còn lại là style ghi đè (`cta_bg`, `card_bg`, `title_text_sp`…).

Native toàn màn hình (`native_as_inter`, `inter_then_native`, `onboarding`)
chỉ mở khi ad đã tải được, nên không bao giờ hiện trang rỗng. Với luồng kiểu
Inter (kể cả của placement `type: resume`), lúc user đóng native được tính như
1 lần Inter cho `inter_gap_ms` và `open_inter_gap_ms`.

## 1 placement, nhiều màn

Mỗi placement có 1 ad trong cache, AdMob chỉ cho gắn ad vào 1 `AdWidget`. Màn
chồng nhau, tab hay dialog dùng chung placement được base tự xử lý: chỗ ở route
đang current và không bị ẩn (`TickerMode` bật, là tab đang chọn của
`IndexedStack`, không nằm trong `Visibility` ẩn, không phải trang keep-alive
của `PageView`/`TabBarView` đã cuộn khỏi màn) giữ ad, chỗ còn lại là khoảng
trống cùng kích thước; đổi chỗ qua 2 frame. Hai chỗ cùng hiện trên 1 màn thì chỉ 1 chỗ có ad
(kèm cảnh báo debug), muốn cả 2 có ad phải dùng placement riêng.

Khi placement có mảng `templates` (cùng ad unit, mỗi màn 1 giao diện), app
chọn template theo màn bằng tên template hoặc `desc`:

```dart
CoreAdSlot(controller: ads, placementKey: 'native_inapp', template: 'Màn Setting')
```

Phần tử đầu là template chính (dùng khi không truyền `template`). Template
khác dùng AdPlacement riêng `<key>.native@<template>` vì layout của native gắn
với ad lúc tải.

## Language

`native_language` và `native_language_2` là 2 placement riêng, mỗi cái có
`ad_ids` và `template` riêng. `AdsLanguageStartNative` hiện placement thứ nhất
trước khi user chọn ngôn ngữ, placement thứ hai sau khi chọn. Màn Language mở
từ Cài đặt thì app tự đặt `CoreAdSlot` cho `native_language_2` và
`native_language_small`.

```dart
AdsLanguageStartNative(
  controller: ads,
  placementKey: 'native_language',
  selectedPlacementKey: 'native_language_2',
  hasSelectedLanguage: selectedLanguage != null,
)
```

Mã nguồn: [widget Flutter](lib/src/ads/native/ads_language_start_native.dart),
[factory Android](android/src/main/kotlin/com/quanganh/core_ads/NativeAdLayouts.kt),
[factory iOS](ios/core_ads/Sources/core_ads/NativeAdLayouts.swift).

## Onboarding

Native trong từng trang là placement riêng (`native_onboarding_1`,
`native_onboarding_2`…), app đặt `CoreAdSlot` ở cuối trang tương ứng.

Trang native toàn màn hình chèn giữa các trang là placement `type: onboarding`.
`pages` liệt kê các trang (đếm từ 1) mà sau đó chèn native. Ví dụ:

```json
"native_full_onboarding": {
  "type": "onboarding",
  "ad_type": "native",
  "enable": true,
  "ad_ids": {"native": ["ca-app-pub-…/7566976621"]},
  "template": "full1_custom",
  "wait_ms": 3000,
  "pages": [2]
}
```

Gọi `showOnboardingAds` sau mỗi lần rời 1 trang Onboarding, trừ trang cuối, kèm
số trang vừa xong (đếm từ 1). Base không tự đếm trang: số trang nằm trong
`pages` thì mở ad, kể cả khi user vuốt lùi rồi đi qua trang đó lần nữa. Với ví
dụ trên chỉ sau trang 2 mới mở ad. Nút rời trang native theo
`settings.onboarding_full_close_button` (`next` hoặc `x`), hiện sau `wait_ms`.

```dart
await ads.showOnboardingAds(
  context,
  'native_full_onboarding',
  page: page, // trang vừa xong, từ 1
);
if (!context.mounted) return;
// Chuyển sang trang onboarding tiếp theo.
```

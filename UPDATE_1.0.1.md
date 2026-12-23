# core_ads 1.0.1: những gì được cập nhật

Theo base Android 1.0.2 và một số yêu cầu thêm. Mục 1–14 cùng số với bản kế
hoạch (code và tài liệu có chỗ trỏ tới "mục N"). Mục 14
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
- `AdsCollapsibleNative.collapseClickCounts` và `AdScenarioStep.collapseClickCounts`
  đổi thành `openAd` / `collapseOpenAd` kiểu `CollapseOpenAdPolicy`
  (`open_ad_on_clicks` cũ là `CollapseOpenAdPolicy(openOnClicks: {...})`). File
  cấu hình `version: 2` của web đã đọc được (mục 24).

## Đã cập nhật

- **1. Offline:** mất mạng thì không gửi request; mạng chưa ra internet thì
  không bắt user chờ ad. Ô đang có ad thì giữ, ô trống tải ngay khi có mạng
  lại.
- **2. Nghỉ sau no-fill:** chuỗi ID không ra ad nghỉ 30 → 60 → 120 → 300 giây,
  trong lúc nghỉ không gửi request (reward không nghỉ). API mới
  `CoreAds.loadBackoffRemaining`.
- **3. Không bỏ phí ad đã tải:**
  - Native trong màn theo impression như `NativeAds.release` của Android: màn
    đóng thì ad đã hiện bị bỏ, ad chưa kịp hiện được giữ cho lần sau. Áp cả
    native toàn màn và Welcome Back (trước đây luôn bỏ).
  - `applyRemoteJson` / đổi bộ giữa phiên giữ ad (và lượt tải đang chạy) của
    placement còn cùng ID; trước đây bỏ hết.
  - Ad về sau `clear` / khởi tạo lại bị huỷ, không rò.
  - Placement chưa có ad lấy ad chưa dùng của placement cùng loại, cùng chuỗi
    ID thay vì gửi request, như kho theo ID của Android: inter / App Open /
    reward lúc tải và lúc sắp hiện; native chỉ lấy ad đã bị trả về (màn đóng
    mà chưa có impression). Sự kiện, kể cả doanh thu, tính cho placement nhận.
  - Inter Splash về muộn được placement `type: inter` lặp lại lấy trước
    (không áp cho placement trong `splash_fallback`); sự kiện mang placement
    đang hiện. API mới `CoreAds.releaseNative`, `CoreAds.takeLoadedAd`,
    `CoreAds.hasInterstitialAd`.
- **4. `google_mobile_ads` 9.3.0** (iOS SDK 13.13): banner adaptive giữ bản
  thường như base; `CoreAdSlot` của banner mặc định là adaptive.
- **5. Log debug thời gian chờ ad:** bật `enableDebugLogs` thì mỗi lần luồng
  toàn màn / reward chờ ad xong ghi `[App Ads] <placement>: waited … ms (limit
  …) → <kết quả> · online=…`. API mới `CoreAds.isOnline`; example ghi thời
  gian Splash chuyển màn và lúc Next của Onboarding hiện, như base Android.
- **6. Mẫu native co giãn theo ô** (Android, iOS), như `TemplateScale` /
  `TemplateScaler` của base: cả mẫu nhân theo chiều rộng ô / 360 (0.7–1.5,
  không quá tỉ lệ cạnh ngắn màn), Tiny / Small / Card cao theo cùng tỉ lệ, Full
  nhỏ theo cả chiều cao màn. Thiếu chỗ thì media co tới 120, rồi mẫu thu nhỏ
  tới 70%, rồi media tới 40; chỉ dưới `NativeAdTemplate.fitMinHeight` mới cắt
  đáy. Media không cao hơn khung, ảnh co vừa bên trong; góc bo 8 của khung
  media (Android, iOS như `AdMediaFrame` của base: bo khung, ảnh khác tỉ lệ
  khung thì góc ảnh vẫn vuông) cũng nhân theo tỉ lệ. Nhãn "Ad" trên iOS không
  còn hiện thành "…" ở tỉ lệ làm lề thành số lẻ. Collap mở rộng tối đa
  75% màn, Language / Get Start tối đa 40%, shimmer nhân cùng tỉ lệ. iPad dùng
  tỉ lệ thay cho cỡ iPad riêng. Ngoài `CoreAdSlot`: truyền `slotWidth` cho
  `heightForScreen` hoặc dùng `NativeAdTemplate.slotHeight`.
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
- **18. Màn chờ mặc định cho inter, Onboarding và resume:**
  `showFullscreenAds`, `showOnboardingAds` và `startResumeAds` không truyền
  `loading` thì phủ `AdLoadingView` trong lúc chờ ad (trước đây không có màn
  chờ; native Onboarding chờ trên màn nền của native). Không có nút đóng / Try
  again, Back không đóng. Truyền `loading: null` thì như cũ. `showSplashAds`
  vẫn mặc định không có màn chờ (màn Splash của app đã là màn chờ).
- **19. Banner tự refresh của AdMob:** refresh lỗi không còn huỷ banner đang
  hiện (trước đây ô trống, mất luôn tự refresh, trạng thái vẫn `ready`). Báo
  qua `AdsCallbacks.onLoaded` / `onFailed` (`isRefresh`), `AdsBanner.onRefreshed`
  / `onRefreshFailed`, đọc lỗi ở `CoreAds.bannerRefreshFailure`. Chỉ iOS:
  plugin bản Next-Gen trên Android không báo refresh. Nên tắt refresh trên
  console, dùng `refresh_ms`.
- **20. `inter_gap_ignore` như base Android:** placement trong danh sách chỉ
  không bị `inter_gap_ms` chặn (luồng kiểu Inter, kể cả resume), vẫn chờ
  `open_inter_gap_ms`. Hiện xong vẫn ghi mốc, nên sau inter Splash / Language /
  Onboarding, App Open và inter kế tiếp chờ đủ khoảng cách (trước đây hiện sát
  ngay sau). Không còn áp cho `aoa` và reward. App Open của Splash
  (`type: splash`) không bị khoảng cách chặn nhưng vẫn ghi mốc.
  `FullscreenAdCooldownConfig.ignored…PlacementKeys` đổi nghĩa theo.
- **21. Collap1 trên Android có sao và FREE như Figma:** dạng mở rộng hiện
  hàng `[Ad] ★ FREE` dưới tiêu đề (trước chỉ có `Ad`). Sao theo `starRating`
  của ad, ad không có rating thì ẩn. iOS giữ bố cục Figma riêng (`Ad` cạnh
  tiêu đề, không sao / FREE).
- **22. Chữ FREE chỉ hiện khi app trong ad miễn phí:** mọi mẫu có FREE (Android:
  Big5, Big6, LanguageStart, Collap1, Collap2; iOS: Small1, LanguageStart) đọc
  `price` của ad. Có giá mà không có chữ số nào khác 0 (`FREE`, `MIỄN PHÍ`,
  `$0.00`) thì hiện; app trả phí (`$4.99`) hoặc ad không phải app (không có
  giá) thì ẩn. Trước đây luôn hiện FREE.
- **23. Big2 trên Android: CTA cùng hàng nội dung:** icon | `[Ad]` tiêu đề /
  sao / mô tả 2 dòng, nút CTA thấp (40) bên phải cùng hàng, thay cho hàng CTA
  riêng bên dưới. Phần cố định quanh media còn 104 (trước 144), media cao hơn.
  iOS không đổi.
- **24. Nút thu gọn mở quảng cáo theo `version` của file (base 1.1.0):**
  `version` chọn bộ key của `native_as_banner_collap`. `1` (hoặc file không
  ghi `version`): `open_ad_on_clicks`, như trước. `2`: `open_ad_click_from` /
  `open_ad_percent` / `open_ad_percent_step` như base. Trước lần bấm
  `click_from` nút chỉ thu gọn; từ đó mỗi lần bấm mở quảng cáo với tỉ lệ
  `percent` %, mỗi lần trượt cộng `percent_step` điểm (tối đa 100). Mở được
  quảng cáo bằng bất kỳ cách nào (nút, thẻ, CTA) thì đếm lại. Bộ đếm theo vị
  trí, giữ trong phiên app. Key của định dạng kia còn trong file thì báo
  `REMOTE_CONFIG_ERROR` và bỏ qua. Trước đây file `version` khác 1 bị loại cả
  file (mất hết quảng cáo); nay `version` không còn chặn việc đọc file.
- **25. Native toàn màn Android: nút đóng to, có vành đệm, không đè quảng cáo
  (base 1.1.1):** mẫu Full1–Full5 chừa dải trên cùng 72dp không co giãn, nhãn
  Ad của Full2–4 nằm trong dải, media bắt đầu dưới dải. Nút X / Next / đếm
  ngược: vùng bấm 56 (nút chữ 72 × 40), vòng tròn 40 nền tối viền trắng, quanh
  nút vành đệm 8 nuốt chạm. Áp cho native sau inter, `native_as_inter` và trang
  native Onboarding. iOS không đổi.
- **26. `media_height_dp` là chiều cao tối đa của media, không còn là chiều cao
  cố định:** áp cho mẫu có media co giãn (Big, LanguageStart, Collap mở rộng),
  như `AdFitFrame` của base. Media lấy phần còn lại của thẻ nhưng không cao quá
  số này. Trần nhân theo tỉ lệ của mẫu nhưng không dưới 120 (AdMob không phân
  phát ad video vào MediaView nhỏ hơn 120 × 120; trước đây `media_height_dp`
  120 ở ô hẹp cho media ~117). Thiếu chỗ thì media co trước, tới 120, rồi mới
  thu nhỏ cả mẫu. Trước đây media giữ đúng số đó: ô thấp thì chữ, icon, nút CTA bị đẩy ra ngoài
  thẻ (Android: Big2 + 400 mất dòng mô tả, Big1 + 400 mất CTA).
  - Ô native (`CoreAdSlot`, LanguageStart, Welcome Back) thu lại vừa phần cố
    định (nhân tỉ lệ theo chiều rộng ô) + trần media khi nhỏ hơn chiều cao
    thường của mẫu, nên không còn khoảng trống dưới CTA. App truyền
    `nativeHeight` thì giữ nguyên.
  - Mẫu có media trong hàng cao cố định (iOS Small2/3, Card) không áp
    `media_height_dp` nữa, giống Android (trước iOS đổi cả chiều cao hàng).
  - Android: media cao cố định (Card1) nhận trần khi mẫu đã thu hết mức. Trước
    đây trần được đặt nhưng không có tác dụng vì View dùng lại kết quả đo cũ.
- **27. iOS: ảnh của Small2, Small3, Card1 giữ tối thiểu 120 × 120:** mẫu co
  giãn theo ô (mục 6) trước đây nhân cả ảnh vuông 120 theo tỉ lệ, nên ô hẹp
  hơn 360 cho ảnh nhỏ hơn 120 (iPhone 17 Pro, ô 346: ảnh ~115; ô hẹp hết mức:
  ~84). Bộ kiểm tra native của AdMob báo `MediaView is too small for video`,
  AdMob coi media dưới 120 là lỗi tích hợp. Nay ảnh không nhỏ dưới 120 (tỉ lệ
  > 1 vẫn to theo), chữ, nút, lề nhỏ theo tỉ lệ như cũ.
  - Ô native trên iOS cao thêm phần ảnh không co (`NativeAdType.iosUnscaledHeight`:
    Small2 136 gồm ảnh và lề trên 16 chừa góc AdChoices, Small3 / Card1 120):
    ô 346 cao 146 / 145 / 236 thay vì 141 / 141 / 231. Ô rộng từ 360 không
    đổi. App tự đặt `nativeHeight` cho các mẫu này trên iOS thì cần đủ số
    mới.
  - Ô thấp hơn cả mẫu đã thu nhỏ hết mức thì ảnh co cho vừa thay vì đẩy nút ra
    ngoài ô. Android không đổi (Small không có media).

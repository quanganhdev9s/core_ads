import 'package:flutter/material.dart';

import '../core/l10n/ad_strings.dart';

/// Màn chờ tải quảng cáo có sẵn: vòng xoay và chữ "Loading ad" ở giữa.
///
/// Là màn chờ mặc định (tham số `loading`) của `showFullscreenAds`,
/// `showOnboardingAds`, `startResumeAds` và `showRewardAds`
/// (`AdScenarioController`); `showSplashAds` mặc định không có màn chờ (màn
/// Splash của app đã là màn chờ), app tự truyền nếu cần. Base phủ nó lên toàn
/// màn, nền theo `scaffoldBackgroundColor` của theme.
///
/// Màn chờ của `showRewardAds` được package bọc thêm nút đóng (X) và màn báo
/// lỗi tải với nút "Try again" quanh mọi widget `loading` (kể cả widget riêng
/// của app), không nằm trong widget này. Các màn chờ khác không có, và chặn
/// Back: user không tự đóng được, màn tự gỡ khi ad hiện, tải lỗi hoặc hết giờ.
///
/// Chữ:
/// - App truyền [message] thì dùng chữ của app. [message] chạy mỗi lần vẽ nên
///   app đổi ngôn ngữ thì chữ đổi theo, kể cả `startResumeAds` chỉ gọi 1 lần
///   lúc mở app.
/// - Không truyền: chữ có sẵn của package theo ngôn ngữ của app, 67 ngôn ngữ
///   (bảng ở `lib/src/core/l10n/ad_strings.dart`); ngôn ngữ khác dùng tiếng
///   Anh.
///
/// ```dart
/// // Hàm top-level / static thì widget vẫn `const` được.
/// String loadingAdText(BuildContext context) => S.of(context).loadingAd;
///
/// loading: const AdLoadingView(message: loadingAdText),
/// ```
class AdLoadingView extends StatelessWidget {
  const AdLoadingView({this.message, this.textStyle, super.key});

  /// Chữ dưới vòng xoay; null = chữ có sẵn của package theo ngôn ngữ app.
  final AdTextBuilder? message;

  /// Gộp lên kiểu chữ mặc định (`bodyLarge` của theme).
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = message?.call(context) ?? AdStrings.loadingAd(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            if (text.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                text,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge
                    ?.copyWith(color: theme.colorScheme.onSurface)
                    .merge(textStyle),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

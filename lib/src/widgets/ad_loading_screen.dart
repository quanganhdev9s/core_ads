import 'dart:async';

import 'package:flutter/material.dart';

import '../core/l10n/ad_strings.dart';

/// Điều khiển màn loading toàn màn của package: nút đóng (luôn hiện) và màn
/// báo lỗi có nút "Try again" khi tải quảng cáo lỗi.
///
/// Luồng ad giữ một [AdLoadingPrompt] cho mỗi màn loading, chờ kết quả tải
/// qua [raceDismiss] và gọi [askRetry] khi tải lỗi.
final class AdLoadingPrompt extends ChangeNotifier {
  final Completer<void> _dismissed = Completer<void>();
  Completer<bool>? _decision;
  bool _failed = false;

  /// Màn đang báo tải lỗi, chờ user chọn Try again hoặc đóng.
  bool get isFailed => _failed;

  /// User đã đóng màn, hoặc màn đã bị gỡ.
  bool get isDismissed => _dismissed.isCompleted;

  /// Xong khi user bấm nút đóng hoặc màn bị gỡ.
  Future<void> get dismissed => _dismissed.future;

  /// User bấm nút đóng (hoặc màn bị gỡ): thôi chờ.
  void dismiss() {
    if (_dismissed.isCompleted) return;
    _dismissed.complete();
    _decision?.complete(false);
  }

  /// User bấm Try again: màn quay lại trạng thái chờ.
  void retry() => _decision?.complete(true);

  /// Chờ [work]; user đóng màn trước thì trả [whenDismissed]. [work] vẫn chạy
  /// tiếp phía sau (lượt tải không bị huỷ).
  Future<T> raceDismiss<T>(Future<T> work, T whenDismissed) {
    if (isDismissed) return Future.value(whenDismissed);
    return Future.any<T>([work, dismissed.then((_) => whenDismissed)]);
  }

  /// Đổi màn sang báo lỗi tải; xong khi user chọn: `true` = Try again (màn
  /// quay lại trạng thái chờ), `false` = đóng.
  Future<bool> askRetry() {
    if (isDismissed) return Future.value(false);
    final decision = _decision = Completer<bool>();
    _failed = true;
    notifyListeners();
    return decision.future.whenComplete(() {
      _decision = null;
      _failed = false;
      if (!isDismissed) notifyListeners();
    });
  }
}

/// Màn loading toàn màn của package: [loading] của app, nút đóng ở góc trên
/// phải, và khi [AdLoadingPrompt.isFailed] thì phủ màn báo lỗi tải với nút
/// "Try again". Nền theo `scaffoldBackgroundColor` của theme.
class AdLoadingScreen extends StatelessWidget {
  const AdLoadingScreen({
    required this.loading,
    required this.prompt,
    super.key,
  });

  final Widget loading;
  final AdLoadingPrompt prompt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        loading,
        ListenableBuilder(
          listenable: prompt,
          builder: (context, _) => prompt.isFailed
              ? ColoredBox(
                  color: theme.scaffoldBackgroundColor,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            AdStrings.loadFailed(context),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: prompt.retry,
                            child: Text(AdStrings.tryAgain(context)),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        SafeArea(
          child: Align(
            alignment: AlignmentDirectional.topEnd,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: IconButton(
                onPressed: prompt.dismiss,
                tooltip: Localizations.of<MaterialLocalizations>(
                  context,
                  MaterialLocalizations,
                )?.closeButtonTooltip,
                icon: Icon(
                  Icons.close,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

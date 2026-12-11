import 'package:device_preview/device_preview.dart';
import 'package:device_preview/presets.dart';
import 'package:flutter/material.dart';

/// Đổi máy giả lập (device_preview) để thử màn hình ngắn: máy nhỏ, xoay
/// ngang, chữ phóng to; và mở màn Welcome Back ở giao diện sáng / tối. Chỉ có
/// ở bản debug (`DevicePreview.enable` trong `main.dart`); bản release không
/// có controller nên không hiện gì.
class DevicePreviewChips extends StatelessWidget {
  const DevicePreviewChips({required this.onWelcomeBack, super.key});

  /// Mở màn Welcome Back, gọi sau khi đã đổi độ sáng giả lập.
  final Future<void> Function() onWelcomeBack;

  @override
  Widget build(BuildContext context) {
    final controller = DevicePreview.maybeController;
    if (controller == null) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      children: [
        // Độ sáng hệ thống giả lập: app theo `ThemeMode.system` nên màn
        // Welcome Back đổi sáng / tối theo. Cỡ màn giữ theo chip đang chọn.
        for (final (label, brightness) in const [
          ('Welcome Back · sáng', Brightness.light),
          ('Welcome Back · tối', Brightness.dark),
        ])
          ActionChip(
            avatar: Icon(
              brightness == Brightness.dark
                  ? Icons.dark_mode_outlined
                  : Icons.light_mode_outlined,
            ),
            label: Text(label),
            onPressed: () async {
              await controller.update(
                (s) => s.copyWith(platformBrightness: brightness),
              );
              // Mở ngay, lúc theme còn đang chuyển: package tự tải lại native
              // theo màu mới.
              await onWelcomeBack();
            },
          ),
        ActionChip(
          label: const Text('SE 375×667'),
          onPressed: () => controller.applyPreset(DevicePresets.iPhoneSe3),
        ),
        ActionChip(
          label: const Text('SE ngang'),
          onPressed: () => controller.applyPreset(
            DevicePresets.iPhoneSe3,
            orientation: Orientation.landscape,
          ),
        ),
        ActionChip(
          label: const Text('320×480'),
          // Máy Android cũ, màn nhỏ nhất thường gặp.
          onPressed: () => controller.apply(
            const DeviceSimulation(
              screenSize: Size(320, 480),
              devicePixelRatio: 2,
              padding: EdgeInsets.only(top: 24),
              viewPadding: EdgeInsets.only(top: 24),
            ),
          ),
        ),
        ActionChip(
          label: const Text('Chữ 200%'),
          onPressed: () =>
              controller.update((s) => s.copyWith(textScaleFactor: 2.0)),
        ),
        ActionChip(label: const Text('Máy thật'), onPressed: controller.reset),
      ],
    );
  }
}

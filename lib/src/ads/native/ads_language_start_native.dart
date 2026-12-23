import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../script/ad_scenario_controller.dart';
import 'ads_native.dart';
import 'native_ad_template.dart';

/// Hiển thị placement thứ nhất trước khi chọn ngôn ngữ, placement thứ hai sau đó.
/// Mỗi placement có ad unit và template riêng trong config v2.
///
/// Native không cao quá [maxScreenShare] chiều cao màn, kể cả [height] app
/// đặt, như màn Language của base Android: mẫu có media co giãn co media rồi
/// thu nhỏ cả mẫu cho vừa (xem `NativeAdTemplate.slotHeight`).
class AdsLanguageStartNative extends StatelessWidget {
  const AdsLanguageStartNative({
    required this.controller,
    required this.placementKey,
    required this.selectedPlacementKey,
    required this.hasSelectedLanguage,
    super.key,
    this.height,
    this.width = double.infinity,
    this.showRetryButton = false,
  });

  final AdScenarioController controller;
  final String placementKey;
  final String selectedPlacementKey;
  final bool hasSelectedLanguage;
  final double? height;
  final double width;
  final bool showRetryButton;

  /// Phần chiều cao màn tối đa của native.
  static const maxScreenShare = 0.4;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      if (!controller.isInitialized) return const SizedBox.shrink();
      final key = hasSelectedLanguage ? selectedPlacementKey : placementKey;
      final step = controller.resolve(key).native;
      if (step == null) return const SizedBox.shrink();
      final screen = MediaQuery.sizeOf(context);
      return LayoutBuilder(
        builder: (context, constraints) {
          final slotWidth = width.isFinite
              ? width
              : constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : screen.width;
          final template = NativeAdTemplate.forFactory(
            step.placement.nativeFactoryId,
          );
          final cap = screen.height * maxScreenShare;
          final slot =
              template.slotHeight(
                screen: screen,
                slotWidth: slotWidth,
                preferred: height,
                maxHeight: cap,
                mediaHeight: step.placement.nativeStyle?.mediaHeight,
              ) ??
              360;
          // Mẫu cao cố định (Small, Tiny) cũng không quá trần; mẫu có media co
          // giãn đã tính trần ở slotHeight (không thấp hơn mức còn vừa).
          final hasFlexibleMedia = template.minHeight() != null;
          return AdsNative(
            key: ValueKey('${controller.revision}-${step.placement.key}'),
            placement: step.placement,
            width: width,
            height: hasFlexibleMedia ? slot : math.min(slot, cap),
            refreshRate: step.refreshRate,
            showRetryButton: showRetryButton,
          );
        },
      );
    },
  );
}

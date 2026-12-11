import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config/ad_placement.dart';
import 'native_ad_style.dart';
import 'native_ad_template.dart';

/// Nền của native toàn màn: màu theo template Full (hoặc `card_background`
/// trong style của placement), thanh trạng thái và thanh điều hướng cùng màu.
/// Dùng chung cho [AdsFullScreenNative] và màn nền mở sẵn dưới inter để hai
/// thứ khớp màu, native gắn vào không đổi nền.
class FullScreenNativeBackdrop extends StatelessWidget {
  const FullScreenNativeBackdrop({
    required this.placement,
    this.child,
    super.key,
  });

  final AdPlacement placement;
  final Widget? child;

  /// Màu nền của native toàn màn của [placement].
  static Color colorFor(AdPlacement placement) {
    if (placement.nativeStyle?.color(NativeAdStyleKeys.cardBackground)
        case final color?) {
      return color;
    }
    return NativeAdTemplate.forFactory(placement.nativeFactoryId).dark
        ? const Color(0xFF1B1B1B)
        : const Color(0xFFFFFFFF);
  }

  @override
  Widget build(BuildContext context) {
    final backgroundColor = colorFor(placement);
    final darkBackground =
        ThemeData.estimateBrightnessForColor(backgroundColor) ==
        Brightness.dark;
    final overlayStyle =
        (darkBackground
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            .copyWith(
              statusBarColor: backgroundColor,
              systemNavigationBarColor: backgroundColor,
              systemNavigationBarIconBrightness: darkBackground
                  ? Brightness.light
                  : Brightness.dark,
            );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: ColoredBox(
        color: backgroundColor,
        child: child ?? const SizedBox.expand(),
      ),
    );
  }
}

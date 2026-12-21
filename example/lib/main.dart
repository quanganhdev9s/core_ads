import 'dart:async';

import 'package:device_preview/device_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'ads/demo_adjust.dart';
import 'ads/demo_audience_timeline.dart';
import 'app/core_ads_example_app.dart';

void main() {
  // Chỉ để xem luồng nhận diện user ở Overview: chép log debug của package
  // (`[App Ads] audience: …`) vào dòng thời gian, vẫn in ra console như cũ.
  runZoned(
    () {
      // Mốc 0 của dòng thời gian = lúc vào main().
      final timeline = DemoAudienceTimeline.instance;
      // Binding của DevicePreview (app thật:
      // WidgetsFlutterBinding.ensureInitialized()), cần có trước Adjust.
      DevicePreview.enable(enabled: kDebugMode);
      // Adjust đầu tiên, trước mọi await (Firebase, Remote Config…): lần cài
      // đầu attribution cần 1 vòng gửi–nhận với server Adjust, bắt đầu sớm
      // thì Splash ít phải chờ. Như base Android khởi tạo trong
      // Application.onCreate.
      DemoAdjust.start();
      timeline.app(
        DemoAdjust.enabled
            ? 'main(): khởi tạo Adjust đầu tiên (attribution về trước khi có '
                  'controller thì được giữ lại)'
            : 'main(): không có ADJUST_APP_TOKEN, không khởi tạo Adjust',
      );
      runApp(const CoreAdsExampleApp());
    },
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) {
        parent.print(zone, line);
        DemoAudienceTimeline.instance.onPrint(line);
      },
    ),
  );
}

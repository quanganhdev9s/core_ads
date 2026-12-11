import 'package:flutter/material.dart';

import '../pages/scripted_ads_flow_page.dart';
import 'example_locales.dart';
import 'example_navigator.dart';

class CoreAdsExampleApp extends StatelessWidget {
  const CoreAdsExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: exampleNavigatorKey,
      title: 'core_ads example',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blueGrey),
        useMaterial3: true,
      ),
      // Màn Welcome Back mặc định theo độ sáng của theme: theo máy.
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blueGrey,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      // Ngôn ngữ theo máy: chữ có sẵn của core_ads (màn chờ quảng cáo,
      // Welcome Back, nút Next) đổi theo. App thật thêm delegate localization
      // của app vào đây.
      localizationsDelegates: exampleLocalizationsDelegates,
      supportedLocales: exampleSupportedLocales,
      home: const ScriptedAdsFlowPage(),
    );
  }
}

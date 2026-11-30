import 'package:flutter/material.dart';

import '../pages/scripted_ads_flow_page.dart';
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
      home: const ScriptedAdsFlowPage(),
    );
  }
}

import 'package:core_ads/core_ads.dart';
import 'package:core_ads_example/app/example_locales.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('every supported language opens with Material widgets and '
      'translated core_ads texts', (tester) async {
    for (final locale in exampleSupportedLocales) {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: exampleLocalizationsDelegates,
          supportedLocales: exampleSupportedLocales,
          home: Scaffold(
            // AppBar, BackButton, Tooltip cần MaterialLocalizations.
            appBar: AppBar(leading: const BackButton(), title: const Text('t')),
            body: const AdLoadingView(),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$locale');

      final text = tester
          .widget<Text>(
            find.descendant(
              of: find.byType(AdLoadingView),
              matching: find.byType(Text),
            ),
          )
          .data;
      if (locale.languageCode == 'en') {
        expect(text, 'Loading ad');
      } else {
        expect(text, isNot('Loading ad'), reason: '$locale');
      }
    }
  });

  testWidgets('languages Flutter lacks keep their text direction', (
    tester,
  ) async {
    for (final (code, direction) in [
      ('sd', TextDirection.rtl),
      ('yo', TextDirection.ltr),
      ('ar', TextDirection.rtl),
    ]) {
      late TextDirection actual;
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(code),
          localizationsDelegates: exampleLocalizationsDelegates,
          supportedLocales: exampleSupportedLocales,
          home: Builder(
            builder: (context) {
              actual = Directionality.of(context);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pump();
      expect(actual, direction, reason: code);
    }
  });

  testWidgets('a device language outside the list falls back to English', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('xh'),
        localizationsDelegates: exampleLocalizationsDelegates,
        supportedLocales: exampleSupportedLocales,
        home: const Scaffold(body: AdLoadingView()),
      ),
    );
    await tester.pump();
    expect(find.text('Loading ad'), findsOneWidget);
  });
}

import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/core/l10n/ad_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// [child] dưới `Localizations` của ngôn ngữ [locale]; null = không có
  /// `Localizations` nào phía trên.
  Widget inLocale(Locale? locale, Widget child) {
    final page = Directionality(
      textDirection: TextDirection.ltr,
      child: Material(child: child),
    );
    if (locale == null) return page;
    return Localizations(
      locale: locale,
      delegates: const [DefaultWidgetsLocalizations.delegate],
      child: page,
    );
  }

  testWidgets('default text follows the app language, English otherwise', (
    tester,
  ) async {
    for (final (locale, text) in [
      (null, 'Loading ad'),
      (const Locale('en', 'US'), 'Loading ad'),
      (const Locale('vi'), 'Đang tải quảng cáo'),
      (const Locale('vi', 'VN'), 'Đang tải quảng cáo'),
      (const Locale('es', 'MX'), 'Cargando anuncio'),
      (const Locale('ja'), '広告を読み込んでいます'),
      (const Locale('zh'), '正在加载广告'),
      (const Locale('zh', 'CN'), '正在加载广告'),
      (const Locale('zh', 'TW'), '正在載入廣告'),
      (
        const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        '正在載入廣告',
      ),
      (const Locale('in'), 'Memuat iklan'),
      (const Locale('tl'), 'Nilo-load ang ad'),
      (const Locale('nb'), 'Laster inn annonse'),
      (const Locale('jw'), 'Ngemot iklan'),
      (const Locale('sw'), 'Loading ad'),
    ]) {
      await tester.pumpWidget(inLocale(locale, const AdLoadingView()));
      expect(find.text(text), findsOneWidget, reason: '$locale');
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    }
  });

  Locale localeOf(String language) => language == 'zh_Hant'
      ? const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')
      : Locale(language);

  testWidgets('every listed language has its own translation', (tester) async {
    expect(AdStrings.languages.length, greaterThanOrEqualTo(20));
    final loading = <String>{};
    for (final language in AdStrings.languages) {
      late BuildContext context;
      await tester.pumpWidget(
        inLocale(
          localeOf(language),
          Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      for (final text in [
        AdStrings.loadingAd(context),
        AdStrings.welcomeBack(context),
        AdStrings.continueLabel(context),
        AdStrings.next(context),
        AdStrings.loadFailed(context),
        AdStrings.tryAgain(context),
      ]) {
        expect(text.trim(), isNotEmpty, reason: language);
      }
      if (language != 'en') {
        expect(AdStrings.welcomeBack(context), isNot('Welcome Back'));
        expect(AdStrings.continueLabel(context), isNot('Continue'));
        expect(AdStrings.next(context), isNot('Next'));
        expect(AdStrings.loadFailed(context), isNot("Couldn't load ad"));
        expect(AdStrings.tryAgain(context), isNot('Try again'));
      }
      loading.add(AdStrings.loadingAd(context));
    }
    // Không ngôn ngữ nào rơi về tiếng Anh vì sai mã.
    expect(loading, hasLength(AdStrings.languages.length));
  });

  testWidgets('Android resource languages, with regions and old codes, '
      'all get a translation', (tester) async {
    // Thư mục `values-*` của app Android: `bn-rBD` = Locale('bn', 'BD').
    const androidCodes = [
      'af',
      'am',
      'ar',
      'az',
      'be',
      'bn',
      'bn-rBD',
      'ca',
      'ceb',
      'cs',
      'da',
      'de',
      'el',
      'es',
      'es-rES',
      'es-rUS',
      'et',
      'fa',
      'fi',
      'fr',
      'fr-rCA',
      'ga',
      'gl',
      'gu',
      'ha',
      'hi',
      'hr',
      'hu',
      'ig',
      'in',
      'it',
      'ja',
      'jv',
      'kk',
      'km',
      'kn',
      'ko',
      'ml',
      'mr',
      'ms',
      'my',
      'ne',
      'nl',
      'no',
      'pa',
      'pl',
      'ps',
      'pt',
      'pt-rBR',
      'ro',
      'ru',
      'sd',
      'si',
      'sk',
      'sl',
      'sr',
      'su',
      'sv',
      'ta',
      'te',
      'tg',
      'th',
      'tl',
      'tr',
      'uk',
      'ur',
      'uz',
      'vi',
      'yo',
      'zh',
      'zh-rCN',
      'zh-rHK',
      'zh-rTW',
    ];
    late BuildContext context;
    for (final code in androidCodes) {
      final parts = code.split('-r');
      final locale = Locale(parts[0], parts.length > 1 ? parts[1] : null);
      await tester.pumpWidget(
        inLocale(
          locale,
          Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(AdStrings.loadingAd(context), isNot('Loading ad'), reason: code);
      final text = AdStrings.next(context);
      switch (code) {
        case 'zh-rHK' || 'zh-rTW':
          expect(AdStrings.loadingAd(context), '正在載入廣告');
        case 'zh-rCN':
          expect(AdStrings.loadingAd(context), '正在加载广告');
        case 'in':
          expect(text, 'Berikutnya');
        case 'tl':
          expect(text, 'Susunod');
        case 'no':
          expect(text, 'Neste');
      }
    }
    expect(androidCodes, hasLength(73));
  });

  testWidgets('Next button: package text by language, app text, and long '
      'words fit the 56 px button', (tester) async {
    Future<void> pump(Locale locale, {AdTextBuilder? label}) =>
        tester.pumpWidget(
          inLocale(
            locale,
            Align(
              alignment: Alignment.topRight,
              child: NativeAdCloseButton(
                onPressed: () {},
                textButton: true,
                label: label,
              ),
            ),
          ),
        );

    await pump(const Locale('en'));
    expect(find.text('Next'), findsOneWidget);
    await pump(const Locale('vi'));
    expect(find.text('Tiếp'), findsOneWidget);
    await pump(const Locale('vi'), label: (_) => 'Bỏ qua');
    expect(find.text('Bỏ qua'), findsOneWidget);

    for (final language in AdStrings.languages) {
      await pump(localeOf(language));
      expect(tester.takeException(), isNull, reason: language);
      expect(
        tester.getSize(find.byType(NativeAdCloseButton)),
        const Size(56, 48),
        reason: language,
      );
      // Chữ (đã thu nhỏ) nằm trong nút trừ lề 6 px mỗi bên.
      expect(
        tester.getSize(find.byType(FittedBox)).width,
        lessThanOrEqualTo(44),
        reason: language,
      );
    }
  });

  testWidgets('Welcome Back style: package text by language, app text '
      'follows the app language', (tester) async {
    late BuildContext context;
    Future<void> pump(Locale locale) => tester.pumpWidget(
      inLocale(
        locale,
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );

    const packageTexts = AdWelcomeBackStyle();
    await pump(const Locale('vi'));
    expect(packageTexts.titleText(context), 'Chào mừng quay lại');
    expect(packageTexts.continueText(context), 'Tiếp tục');
    expect(packageTexts.countdownText(context, 3), 'Tiếp tục (3)');
    await pump(const Locale('en'));
    expect(packageTexts.titleText(context), 'Welcome Back');
    expect(packageTexts.countdownText(context, 2), 'Continue (2)');

    final appTexts = AdWelcomeBackStyle(
      title: (c) =>
          Localizations.localeOf(c).languageCode == 'vi' ? 'Xin chào' : 'Hi',
      continueLabel: (_) => 'OK',
    );
    expect(appTexts.titleText(context), 'Hi');
    expect(appTexts.countdownText(context, 1), 'OK (1)');
    await pump(const Locale('vi'));
    expect(appTexts.titleText(context), 'Xin chào');
  });

  testWidgets(
    'app text is read at build time, so it follows the app language',
    (tester) async {
      // Như localization của app: chữ lấy theo ngôn ngữ của context.
      String appText(BuildContext context) =>
          Localizations.localeOf(context).languageCode == 'vi'
          ? 'Chờ chút nhé'
          : 'Hold on';

      // Cùng một widget (như `startResumeAds` nhận 1 lần lúc mở app), app đổi
      // ngôn ngữ sau đó.
      final loading = AdLoadingView(message: appText);
      await tester.pumpWidget(inLocale(const Locale('en'), loading));
      expect(find.text('Hold on'), findsOneWidget);

      await tester.pumpWidget(inLocale(const Locale('vi'), loading));
      await tester.pump();
      expect(find.text('Chờ chút nhé'), findsOneWidget);
      expect(find.text('Đang tải quảng cáo'), findsNothing);
    },
  );

  testWidgets('empty app text shows only the spinner', (tester) async {
    await tester.pumpWidget(inLocale(null, AdLoadingView(message: (_) => '')));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(Text), findsNothing);
  });
}

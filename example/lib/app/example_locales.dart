import 'package:flutter/cupertino.dart' show CupertinoLocalizations;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// Ngôn ngữ của app mẫu: đủ các thư mục `values-*` thường dùng ở app Android,
/// cũng là các ngôn ngữ có chữ dịch sẵn của core_ads ("Loading ad", "Welcome
/// Back", "Continue", "Next").
///
/// `en` đứng đầu: máy đặt ngôn ngữ ngoài danh sách thì app dùng tiếng Anh. Mã
/// theo Flutter: Android `in` là `id`, `tl` là `fil` (giữ cả `tl`), `no` là
/// `nb` (giữ cả `no`). Có vùng (`es-US`, `zh-TW`…) để máy đặt vùng đó khớp
/// đúng; chữ của core_ads dùng bản chung của ngôn ngữ, riêng `zh-TW`, `zh-HK`
/// và `zh-Hant` là tiếng Trung phồn thể.
const exampleSupportedLocales = <Locale>[
  Locale('en'),
  Locale('af'),
  Locale('am'),
  Locale('ar'),
  Locale('az'),
  Locale('be'),
  Locale('bn'),
  Locale('bn', 'BD'),
  Locale('ca'),
  Locale('ceb'),
  Locale('cs'),
  Locale('da'),
  Locale('de'),
  Locale('el'),
  Locale('es'),
  Locale('es', 'ES'),
  Locale('es', 'US'),
  Locale('et'),
  Locale('fa'),
  Locale('fi'),
  Locale('fil'),
  Locale('fr'),
  Locale('fr', 'CA'),
  Locale('ga'),
  Locale('gl'),
  Locale('gu'),
  Locale('ha'),
  Locale('hi'),
  Locale('hr'),
  Locale('hu'),
  Locale('id'),
  Locale('ig'),
  Locale('it'),
  Locale('ja'),
  Locale('jv'),
  Locale('kk'),
  Locale('km'),
  Locale('kn'),
  Locale('ko'),
  Locale('ml'),
  Locale('mr'),
  Locale('ms'),
  Locale('my'),
  Locale('nb'),
  Locale('ne'),
  Locale('nl'),
  Locale('no'),
  Locale('pa'),
  Locale('pl'),
  Locale('ps'),
  Locale('pt'),
  Locale('pt', 'BR'),
  Locale('ro'),
  Locale('ru'),
  Locale('sd'),
  Locale('si'),
  Locale('sk'),
  Locale('sl'),
  Locale('sr'),
  Locale('su'),
  Locale('sv'),
  Locale('ta'),
  Locale('te'),
  Locale('tg'),
  Locale('th'),
  Locale('tl'),
  Locale('tr'),
  Locale('uk'),
  Locale('ur'),
  Locale('uz'),
  Locale('vi'),
  Locale('yo'),
  Locale('zh'),
  Locale('zh', 'CN'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  Locale('zh', 'HK'),
  Locale('zh', 'TW'),
];

/// Delegate localization của Flutter, thêm bản tiếng Anh dự phòng.
///
/// Flutter chưa có chữ Material / Cupertino / Widgets cho ceb, ha, ig, jv, sd,
/// su, tg, yo (Cupertino thiếu cả ps). Thiếu thì app lỗi khi máy đặt các ngôn
/// ngữ này (`No MaterialLocalizations found`), nên các ngôn ngữ đó dùng chữ hệ
/// thống tiếng Anh của Flutter (tooltip, nút Back…), hướng chữ vẫn theo ngôn
/// ngữ (sd viết từ phải sang trái). Chữ của core_ads vẫn đúng ngôn ngữ. Bản
/// dự phòng đứng sau nên ngôn ngữ Flutter có sẵn vẫn dùng bản của Flutter.
const exampleLocalizationsDelegates = <LocalizationsDelegate<Object?>>[
  ...GlobalMaterialLocalizations.delegates,
  _EnglishMaterialFallback(),
  _EnglishCupertinoFallback(),
  _WidgetsFallback(),
];

class _EnglishMaterialFallback
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _EnglishMaterialFallback();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      GlobalMaterialLocalizations.delegate.load(const Locale('en'));

  @override
  bool shouldReload(_EnglishMaterialFallback old) => false;
}

class _EnglishCupertinoFallback
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const _EnglishCupertinoFallback();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      GlobalCupertinoLocalizations.delegate.load(const Locale('en'));

  @override
  bool shouldReload(_EnglishCupertinoFallback old) => false;
}

class _WidgetsFallback extends LocalizationsDelegate<WidgetsLocalizations> {
  const _WidgetsFallback();

  /// Ngôn ngữ viết từ phải sang trái mà Flutter chưa có.
  static const _rtl = {'sd'};

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<WidgetsLocalizations> load(Locale locale) =>
      SynchronousFuture<WidgetsLocalizations>(
        _FallbackWidgetsLocalizations(
          _rtl.contains(locale.languageCode)
              ? TextDirection.rtl
              : TextDirection.ltr,
        ),
      );

  @override
  bool shouldReload(_WidgetsFallback old) => false;
}

class _FallbackWidgetsLocalizations extends DefaultWidgetsLocalizations {
  const _FallbackWidgetsLocalizations(this.textDirection);

  @override
  final TextDirection textDirection;
}

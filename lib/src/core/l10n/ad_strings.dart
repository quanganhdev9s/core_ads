import 'package:flutter/widgets.dart';

/// Chữ do app đưa vào, lấy lúc vẽ theo [BuildContext] để dùng localization
/// của app (`(context) => S.of(context).loadingAd`). Chạy mỗi lần vẽ nên app
/// đổi ngôn ngữ thì chữ đổi theo.
typedef AdTextBuilder = String Function(BuildContext context);

/// Chữ có sẵn của package, dịch sẵn các ngôn ngữ thông dụng; ngôn ngữ khác
/// dùng tiếng Anh.
///
/// Ngôn ngữ lấy theo `Localizations` của app (`MaterialApp.locale` /
/// `supportedLocales`), không theo máy: app chỉ khai báo tiếng Anh thì chữ
/// luôn là tiếng Anh.
abstract final class AdStrings {
  /// "Loading ad": chữ của `AdLoadingView`.
  static String loadingAd(BuildContext context) => _of(context).loadingAd;

  /// "Welcome Back": tiêu đề màn Welcome Back mặc định.
  static String welcomeBack(BuildContext context) => _of(context).welcomeBack;

  /// "Continue": nút của màn Welcome Back mặc định.
  static String continueLabel(BuildContext context) =>
      _of(context).continueLabel;

  /// "Next": nút chữ rời native toàn màn giữa các trang Onboarding.
  static String next(BuildContext context) => _of(context).next;

  static _Texts _of(BuildContext context) =>
      _texts[_language(Localizations.maybeLocaleOf(context))] ?? _texts['en']!;

  /// Mã ngôn ngữ trong bảng: `languageCode`, bỏ vùng (`es-US`, `fr-CA`,
  /// `pt-BR`, `bn-BD`, `zh-CN` dùng bản chung của ngôn ngữ đó). Riêng tiếng
  /// Trung phồn thể (script `Hant`, hoặc Đài Loan / Hồng Kông / Ma Cao) là
  /// `zh_Hant`.
  static String _language(Locale? locale) {
    if (locale == null) return 'en';
    final code = locale.languageCode;
    if (code == 'zh' &&
        (locale.scriptCode == 'Hant' ||
            const {'TW', 'HK', 'MO'}.contains(locale.countryCode))) {
      return 'zh_Hant';
    }
    // Mã cũ / mã khác của cùng ngôn ngữ (Android dùng `in`, `tl`, `no`).
    return switch (code) {
      'in' => 'id',
      'tl' => 'fil',
      'jw' => 'jv',
      'nb' || 'nn' => 'no',
      _ => code,
    };
  }

  // Tiếng Việt theo base Android (`values-vi/strings.xml`).
  static const _texts = <String, _Texts>{
    'en': (
      loadingAd: 'Loading ad',
      welcomeBack: 'Welcome Back',
      continueLabel: 'Continue',
      next: 'Next',
    ),
    'af': (
      loadingAd: 'Advertensie word gelaai',
      welcomeBack: 'Welkom terug',
      continueLabel: 'Gaan voort',
      next: 'Volgende',
    ),
    'am': (
      loadingAd: 'ማስታወቂያ በመጫን ላይ',
      welcomeBack: 'እንኳን በደህና ተመለሱ',
      continueLabel: 'ቀጥል',
      next: 'ቀጣይ',
    ),
    'ar': (
      loadingAd: 'جارٍ تحميل الإعلان',
      welcomeBack: 'مرحبًا بعودتك',
      continueLabel: 'متابعة',
      next: 'التالي',
    ),
    'az': (
      loadingAd: 'Reklam yüklənir',
      welcomeBack: 'Yenidən xoş gəldiniz',
      continueLabel: 'Davam et',
      next: 'Növbəti',
    ),
    'be': (
      loadingAd: 'Загрузка рэкламы',
      welcomeBack: 'З вяртаннем',
      continueLabel: 'Працягнуць',
      next: 'Далей',
    ),
    'bn': (
      loadingAd: 'বিজ্ঞাপন লোড হচ্ছে',
      welcomeBack: 'আবার স্বাগতম',
      continueLabel: 'চালিয়ে যান',
      next: 'পরবর্তী',
    ),
    'ca': (
      loadingAd: 'S\'està carregant l\'anunci',
      welcomeBack: 'Benvingut de nou',
      continueLabel: 'Continua',
      next: 'Següent',
    ),
    'ceb': (
      loadingAd: 'Nag-load ang ad',
      welcomeBack: 'Maayong pagbalik',
      continueLabel: 'Padayon',
      next: 'Sunod',
    ),
    'cs': (
      loadingAd: 'Načítání reklamy',
      welcomeBack: 'Vítejte zpět',
      continueLabel: 'Pokračovat',
      next: 'Další',
    ),
    'da': (
      loadingAd: 'Indlæser annonce',
      welcomeBack: 'Velkommen tilbage',
      continueLabel: 'Fortsæt',
      next: 'Næste',
    ),
    'de': (
      loadingAd: 'Anzeige wird geladen',
      welcomeBack: 'Willkommen zurück',
      continueLabel: 'Weiter',
      next: 'Weiter',
    ),
    'el': (
      loadingAd: 'Φόρτωση διαφήμισης',
      welcomeBack: 'Καλώς ήρθατε ξανά',
      continueLabel: 'Συνέχεια',
      next: 'Επόμενο',
    ),
    'es': (
      loadingAd: 'Cargando anuncio',
      welcomeBack: 'Bienvenido de nuevo',
      continueLabel: 'Continuar',
      next: 'Siguiente',
    ),
    'et': (
      loadingAd: 'Reklaami laadimine',
      welcomeBack: 'Tere tulemast tagasi',
      continueLabel: 'Jätka',
      next: 'Järgmine',
    ),
    'fa': (
      loadingAd: 'در حال بارگیری تبلیغ',
      welcomeBack: 'خوش برگشتید',
      continueLabel: 'ادامه',
      next: 'بعدی',
    ),
    'fi': (
      loadingAd: 'Ladataan mainosta',
      welcomeBack: 'Tervetuloa takaisin',
      continueLabel: 'Jatka',
      next: 'Seuraava',
    ),
    'fil': (
      loadingAd: 'Nilo-load ang ad',
      welcomeBack: 'Maligayang pagbabalik',
      continueLabel: 'Magpatuloy',
      next: 'Susunod',
    ),
    'fr': (
      loadingAd: 'Chargement de la publicité',
      welcomeBack: 'Bon retour',
      continueLabel: 'Continuer',
      next: 'Suivant',
    ),
    'ga': (
      loadingAd: 'Fógra á lódáil',
      welcomeBack: 'Fáilte ar ais',
      continueLabel: 'Lean ar aghaidh',
      next: 'Ar aghaidh',
    ),
    'gl': (
      loadingAd: 'Cargando o anuncio',
      welcomeBack: 'Benvido de novo',
      continueLabel: 'Continuar',
      next: 'Seguinte',
    ),
    'gu': (
      loadingAd: 'જાહેરાત લોડ થઈ રહી છે',
      welcomeBack: 'ફરી સ્વાગત છે',
      continueLabel: 'ચાલુ રાખો',
      next: 'આગળ',
    ),
    'ha': (
      loadingAd: 'Ana loda talla',
      welcomeBack: 'Barka da dawowa',
      continueLabel: 'Ci gaba',
      next: 'Na gaba',
    ),
    'hi': (
      loadingAd: 'विज्ञापन लोड हो रहा है',
      welcomeBack: 'फिर से स्वागत है',
      continueLabel: 'जारी रखें',
      next: 'आगे',
    ),
    'hr': (
      loadingAd: 'Učitavanje oglasa',
      welcomeBack: 'Dobro došli natrag',
      continueLabel: 'Nastavi',
      next: 'Dalje',
    ),
    'hu': (
      loadingAd: 'Hirdetés betöltése',
      welcomeBack: 'Üdv újra itt',
      continueLabel: 'Folytatás',
      next: 'Tovább',
    ),
    'id': (
      loadingAd: 'Memuat iklan',
      welcomeBack: 'Selamat datang kembali',
      continueLabel: 'Lanjutkan',
      next: 'Berikutnya',
    ),
    'ig': (
      loadingAd: 'Na-ebudata mgbasa ozi',
      welcomeBack: 'Nnọọ ọzọ',
      continueLabel: 'Gaa n\'ihu',
      next: 'Na-esote',
    ),
    'it': (
      loadingAd: 'Caricamento annuncio',
      welcomeBack: 'Bentornato',
      continueLabel: 'Continua',
      next: 'Avanti',
    ),
    'ja': (
      loadingAd: '広告を読み込んでいます',
      welcomeBack: 'おかえりなさい',
      continueLabel: '続ける',
      next: '次へ',
    ),
    'jv': (
      loadingAd: 'Ngemot iklan',
      welcomeBack: 'Sugeng rawuh maneh',
      continueLabel: 'Terusake',
      next: 'Sabanjure',
    ),
    'kk': (
      loadingAd: 'Жарнама жүктелуде',
      welcomeBack: 'Қайта қош келдіңіз',
      continueLabel: 'Жалғастыру',
      next: 'Келесі',
    ),
    'km': (
      loadingAd: 'កំពុងផ្ទុកពាណិជ្ជកម្ម',
      welcomeBack: 'សូមស្វាគមន៍ការត្រឡប់មកវិញ',
      continueLabel: 'បន្ត',
      next: 'បន្ទាប់',
    ),
    'kn': (
      loadingAd: 'ಜಾಹೀರಾತು ಲೋಡ್ ಆಗುತ್ತಿದೆ',
      welcomeBack: 'ಮರಳಿ ಸುಸ್ವಾಗತ',
      continueLabel: 'ಮುಂದುವರಿಸಿ',
      next: 'ಮುಂದೆ',
    ),
    'ko': (
      loadingAd: '광고 로드 중',
      welcomeBack: '다시 오신 걸 환영해요',
      continueLabel: '계속',
      next: '다음',
    ),
    'ml': (
      loadingAd: 'പരസ്യം ലോഡ് ചെയ്യുന്നു',
      welcomeBack: 'വീണ്ടും സ്വാഗതം',
      continueLabel: 'തുടരുക',
      next: 'അടുത്തത്',
    ),
    'mr': (
      loadingAd: 'जाहिरात लोड होत आहे',
      welcomeBack: 'पुन्हा स्वागत आहे',
      continueLabel: 'सुरू ठेवा',
      next: 'पुढे',
    ),
    'ms': (
      loadingAd: 'Memuatkan iklan',
      welcomeBack: 'Selamat kembali',
      continueLabel: 'Teruskan',
      next: 'Seterusnya',
    ),
    'my': (
      loadingAd: 'ကြော်ငြာ ဖွင့်နေသည်',
      welcomeBack: 'ပြန်လည် ကြိုဆိုပါသည်',
      continueLabel: 'ဆက်လုပ်ရန်',
      next: 'ရှေ့သို့',
    ),
    'ne': (
      loadingAd: 'विज्ञापन लोड हुँदैछ',
      welcomeBack: 'फेरि स्वागत छ',
      continueLabel: 'जारी राख्नुहोस्',
      next: 'अर्को',
    ),
    'nl': (
      loadingAd: 'Advertentie laden',
      welcomeBack: 'Welkom terug',
      continueLabel: 'Doorgaan',
      next: 'Volgende',
    ),
    'no': (
      loadingAd: 'Laster inn annonse',
      welcomeBack: 'Velkommen tilbake',
      continueLabel: 'Fortsett',
      next: 'Neste',
    ),
    'pa': (
      loadingAd: 'ਵਿਗਿਆਪਨ ਲੋਡ ਹੋ ਰਿਹਾ ਹੈ',
      welcomeBack: 'ਮੁੜ ਜੀ ਆਇਆਂ ਨੂੰ',
      continueLabel: 'ਜਾਰੀ ਰੱਖੋ',
      next: 'ਅੱਗੇ',
    ),
    'pl': (
      loadingAd: 'Ładowanie reklamy',
      welcomeBack: 'Witaj ponownie',
      continueLabel: 'Dalej',
      next: 'Dalej',
    ),
    'ps': (
      loadingAd: 'اعلان بارېږي',
      welcomeBack: 'بېرته ښه راغلاست',
      continueLabel: 'دوام ورکړئ',
      next: 'بل',
    ),
    'pt': (
      loadingAd: 'Carregando anúncio',
      welcomeBack: 'Bem-vindo de volta',
      continueLabel: 'Continuar',
      next: 'Próximo',
    ),
    'ro': (
      loadingAd: 'Se încarcă anunțul',
      welcomeBack: 'Bine ai revenit',
      continueLabel: 'Continuă',
      next: 'Înainte',
    ),
    'ru': (
      loadingAd: 'Загрузка рекламы',
      welcomeBack: 'С возвращением',
      continueLabel: 'Продолжить',
      next: 'Далее',
    ),
    'sd': (
      loadingAd: 'اشتهار لوڊ ٿي رهيو آهي',
      welcomeBack: 'ڀلي ڪري آيا',
      continueLabel: 'جاري رکو',
      next: 'اڳيون',
    ),
    'si': (
      loadingAd: 'දැන්වීම පූරණය වෙමින්',
      welcomeBack: 'නැවත සාදරයෙන් පිළිගනිමු',
      continueLabel: 'ඉදිරියට යන්න',
      next: 'ඊළඟ',
    ),
    'sk': (
      loadingAd: 'Načítava sa reklama',
      welcomeBack: 'Vitajte späť',
      continueLabel: 'Pokračovať',
      next: 'Ďalej',
    ),
    'sl': (
      loadingAd: 'Nalaganje oglasa',
      welcomeBack: 'Dobrodošli nazaj',
      continueLabel: 'Nadaljuj',
      next: 'Naprej',
    ),
    'sr': (
      loadingAd: 'Учитавање огласа',
      welcomeBack: 'Добро дошли назад',
      continueLabel: 'Настави',
      next: 'Даље',
    ),
    'su': (
      loadingAd: 'Ngamuat iklan',
      welcomeBack: 'Wilujeng sumping deui',
      continueLabel: 'Teraskeun',
      next: 'Salajengna',
    ),
    'sv': (
      loadingAd: 'Läser in annons',
      welcomeBack: 'Välkommen tillbaka',
      continueLabel: 'Fortsätt',
      next: 'Nästa',
    ),
    'ta': (
      loadingAd: 'விளம்பரம் ஏற்றப்படுகிறது',
      welcomeBack: 'மீண்டும் வருக',
      continueLabel: 'தொடர்க',
      next: 'அடுத்து',
    ),
    'te': (
      loadingAd: 'ప్రకటన లోడ్ అవుతోంది',
      welcomeBack: 'తిరిగి స్వాగతం',
      continueLabel: 'కొనసాగించండి',
      next: 'తర్వాత',
    ),
    'tg': (
      loadingAd: 'Боргирии реклама',
      welcomeBack: 'Боз хуш омадед',
      continueLabel: 'Идома додан',
      next: 'Баъдӣ',
    ),
    'th': (
      loadingAd: 'กำลังโหลดโฆษณา',
      welcomeBack: 'ยินดีต้อนรับกลับมา',
      continueLabel: 'ดำเนินการต่อ',
      next: 'ถัดไป',
    ),
    'tr': (
      loadingAd: 'Reklam yükleniyor',
      welcomeBack: 'Tekrar hoş geldiniz',
      continueLabel: 'Devam et',
      next: 'İleri',
    ),
    'uk': (
      loadingAd: 'Завантаження реклами',
      welcomeBack: 'З поверненням',
      continueLabel: 'Продовжити',
      next: 'Далі',
    ),
    'ur': (
      loadingAd: 'اشتہار لوڈ ہو رہا ہے',
      welcomeBack: 'واپسی پر خوش آمدید',
      continueLabel: 'جاری رکھیں',
      next: 'اگلا',
    ),
    'uz': (
      loadingAd: 'Reklama yuklanmoqda',
      welcomeBack: 'Yana xush kelibsiz',
      continueLabel: 'Davom etish',
      next: 'Keyingi',
    ),
    'vi': (
      loadingAd: 'Đang tải quảng cáo',
      welcomeBack: 'Chào mừng quay lại',
      continueLabel: 'Tiếp tục',
      next: 'Tiếp',
    ),
    'yo': (
      loadingAd: 'Ń gbé ìpolówó wọlé',
      welcomeBack: 'Ẹ kú àbọ̀ padà',
      continueLabel: 'Tẹ̀síwájú',
      next: 'Èyí tó kàn',
    ),
    'zh': (
      loadingAd: '正在加载广告',
      welcomeBack: '欢迎回来',
      continueLabel: '继续',
      next: '下一步',
    ),
    'zh_Hant': (
      loadingAd: '正在載入廣告',
      welcomeBack: '歡迎回來',
      continueLabel: '繼續',
      next: '下一步',
    ),
  };

  /// Các ngôn ngữ có bản dịch (cho test và tài liệu).
  @visibleForTesting
  static Iterable<String> get languages => _texts.keys;
}

typedef _Texts = ({
  String loadingAd,
  String welcomeBack,
  String continueLabel,
  String next,
});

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

  /// "Couldn't load ad": báo lỗi của màn loading toàn màn khi tải quảng cáo lỗi.
  static String loadFailed(BuildContext context) => _of(context).loadFailed;

  /// "Try again": nút của màn loading toàn màn khi tải quảng cáo lỗi.
  static String tryAgain(BuildContext context) => _of(context).tryAgain;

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
      loadFailed: 'Couldn\'t load ad',
      tryAgain: 'Try again',
    ),
    'af': (
      loadingAd: 'Advertensie word gelaai',
      welcomeBack: 'Welkom terug',
      continueLabel: 'Gaan voort',
      next: 'Volgende',
      loadFailed: 'Kon nie advertensie laai nie',
      tryAgain: 'Probeer weer',
    ),
    'am': (
      loadingAd: 'ማስታወቂያ በመጫን ላይ',
      welcomeBack: 'እንኳን በደህና ተመለሱ',
      continueLabel: 'ቀጥል',
      next: 'ቀጣይ',
      loadFailed: 'ማስታወቂያውን መጫን አልተቻለም',
      tryAgain: 'እንደገና ሞክር',
    ),
    'ar': (
      loadingAd: 'جارٍ تحميل الإعلان',
      welcomeBack: 'مرحبًا بعودتك',
      continueLabel: 'متابعة',
      next: 'التالي',
      loadFailed: 'تعذّر تحميل الإعلان',
      tryAgain: 'حاول مرة أخرى',
    ),
    'az': (
      loadingAd: 'Reklam yüklənir',
      welcomeBack: 'Yenidən xoş gəldiniz',
      continueLabel: 'Davam et',
      next: 'Növbəti',
      loadFailed: 'Reklam yüklənmədi',
      tryAgain: 'Yenidən cəhd edin',
    ),
    'be': (
      loadingAd: 'Загрузка рэкламы',
      welcomeBack: 'З вяртаннем',
      continueLabel: 'Працягнуць',
      next: 'Далей',
      loadFailed: 'Не ўдалося загрузіць рэкламу',
      tryAgain: 'Паўтарыць',
    ),
    'bn': (
      loadingAd: 'বিজ্ঞাপন লোড হচ্ছে',
      welcomeBack: 'আবার স্বাগতম',
      continueLabel: 'চালিয়ে যান',
      next: 'পরবর্তী',
      loadFailed: 'বিজ্ঞাপন লোড করা যায়নি',
      tryAgain: 'আবার চেষ্টা করুন',
    ),
    'ca': (
      loadingAd: 'S\'està carregant l\'anunci',
      welcomeBack: 'Benvingut de nou',
      continueLabel: 'Continua',
      next: 'Següent',
      loadFailed: 'No s\'ha pogut carregar l\'anunci',
      tryAgain: 'Torna-ho a provar',
    ),
    'ceb': (
      loadingAd: 'Nag-load ang ad',
      welcomeBack: 'Maayong pagbalik',
      continueLabel: 'Padayon',
      next: 'Sunod',
      loadFailed: 'Wala ma-load ang ad',
      tryAgain: 'Sulayi pag-usab',
    ),
    'cs': (
      loadingAd: 'Načítání reklamy',
      welcomeBack: 'Vítejte zpět',
      continueLabel: 'Pokračovat',
      next: 'Další',
      loadFailed: 'Reklamu se nepodařilo načíst',
      tryAgain: 'Zkusit znovu',
    ),
    'da': (
      loadingAd: 'Indlæser annonce',
      welcomeBack: 'Velkommen tilbage',
      continueLabel: 'Fortsæt',
      next: 'Næste',
      loadFailed: 'Annoncen kunne ikke indlæses',
      tryAgain: 'Prøv igen',
    ),
    'de': (
      loadingAd: 'Anzeige wird geladen',
      welcomeBack: 'Willkommen zurück',
      continueLabel: 'Weiter',
      next: 'Weiter',
      loadFailed: 'Anzeige konnte nicht geladen werden',
      tryAgain: 'Erneut versuchen',
    ),
    'el': (
      loadingAd: 'Φόρτωση διαφήμισης',
      welcomeBack: 'Καλώς ήρθατε ξανά',
      continueLabel: 'Συνέχεια',
      next: 'Επόμενο',
      loadFailed: 'Η φόρτωση της διαφήμισης απέτυχε',
      tryAgain: 'Δοκιμάστε ξανά',
    ),
    'es': (
      loadingAd: 'Cargando anuncio',
      welcomeBack: 'Bienvenido de nuevo',
      continueLabel: 'Continuar',
      next: 'Siguiente',
      loadFailed: 'No se pudo cargar el anuncio',
      tryAgain: 'Reintentar',
    ),
    'et': (
      loadingAd: 'Reklaami laadimine',
      welcomeBack: 'Tere tulemast tagasi',
      continueLabel: 'Jätka',
      next: 'Järgmine',
      loadFailed: 'Reklaami laadimine ebaõnnestus',
      tryAgain: 'Proovi uuesti',
    ),
    'fa': (
      loadingAd: 'در حال بارگیری تبلیغ',
      welcomeBack: 'خوش برگشتید',
      continueLabel: 'ادامه',
      next: 'بعدی',
      loadFailed: 'بارگیری آگهی ناموفق بود',
      tryAgain: 'دوباره امتحان کنید',
    ),
    'fi': (
      loadingAd: 'Ladataan mainosta',
      welcomeBack: 'Tervetuloa takaisin',
      continueLabel: 'Jatka',
      next: 'Seuraava',
      loadFailed: 'Mainoksen lataus epäonnistui',
      tryAgain: 'Yritä uudelleen',
    ),
    'fil': (
      loadingAd: 'Nilo-load ang ad',
      welcomeBack: 'Maligayang pagbabalik',
      continueLabel: 'Magpatuloy',
      next: 'Susunod',
      loadFailed: 'Hindi na-load ang ad',
      tryAgain: 'Subukan muli',
    ),
    'fr': (
      loadingAd: 'Chargement de la publicité',
      welcomeBack: 'Bon retour',
      continueLabel: 'Continuer',
      next: 'Suivant',
      loadFailed: 'Impossible de charger l\'annonce',
      tryAgain: 'Réessayer',
    ),
    'ga': (
      loadingAd: 'Fógra á lódáil',
      welcomeBack: 'Fáilte ar ais',
      continueLabel: 'Lean ar aghaidh',
      next: 'Ar aghaidh',
      loadFailed: 'Níorbh fhéidir an fógra a luchtú',
      tryAgain: 'Bain triail eile as',
    ),
    'gl': (
      loadingAd: 'Cargando o anuncio',
      welcomeBack: 'Benvido de novo',
      continueLabel: 'Continuar',
      next: 'Seguinte',
      loadFailed: 'Non se puido cargar o anuncio',
      tryAgain: 'Téntao de novo',
    ),
    'gu': (
      loadingAd: 'જાહેરાત લોડ થઈ રહી છે',
      welcomeBack: 'ફરી સ્વાગત છે',
      continueLabel: 'ચાલુ રાખો',
      next: 'આગળ',
      loadFailed: 'જાહેરાત લોડ થઈ શકી નથી',
      tryAgain: 'ફરી પ્રયાસ કરો',
    ),
    'ha': (
      loadingAd: 'Ana loda talla',
      welcomeBack: 'Barka da dawowa',
      continueLabel: 'Ci gaba',
      next: 'Na gaba',
      loadFailed: 'Ba a iya loda tallan ba',
      tryAgain: 'Sake gwadawa',
    ),
    'hi': (
      loadingAd: 'विज्ञापन लोड हो रहा है',
      welcomeBack: 'फिर से स्वागत है',
      continueLabel: 'जारी रखें',
      next: 'आगे',
      loadFailed: 'विज्ञापन लोड नहीं हो सका',
      tryAgain: 'फिर से कोशिश करें',
    ),
    'hr': (
      loadingAd: 'Učitavanje oglasa',
      welcomeBack: 'Dobro došli natrag',
      continueLabel: 'Nastavi',
      next: 'Dalje',
      loadFailed: 'Oglas se nije uspio učitati',
      tryAgain: 'Pokušaj ponovno',
    ),
    'hu': (
      loadingAd: 'Hirdetés betöltése',
      welcomeBack: 'Üdv újra itt',
      continueLabel: 'Folytatás',
      next: 'Tovább',
      loadFailed: 'A hirdetést nem sikerült betölteni',
      tryAgain: 'Újrapróbálkozás',
    ),
    'id': (
      loadingAd: 'Memuat iklan',
      welcomeBack: 'Selamat datang kembali',
      continueLabel: 'Lanjutkan',
      next: 'Berikutnya',
      loadFailed: 'Gagal memuat iklan',
      tryAgain: 'Coba lagi',
    ),
    'ig': (
      loadingAd: 'Na-ebudata mgbasa ozi',
      welcomeBack: 'Nnọọ ọzọ',
      continueLabel: 'Gaa n\'ihu',
      next: 'Na-esote',
      loadFailed: 'Enweghị ike ibu mgbasa ozi',
      tryAgain: 'Nwaa ọzọ',
    ),
    'it': (
      loadingAd: 'Caricamento annuncio',
      welcomeBack: 'Bentornato',
      continueLabel: 'Continua',
      next: 'Avanti',
      loadFailed: 'Impossibile caricare l\'annuncio',
      tryAgain: 'Riprova',
    ),
    'ja': (
      loadingAd: '広告を読み込んでいます',
      welcomeBack: 'おかえりなさい',
      continueLabel: '続ける',
      next: '次へ',
      loadFailed: '広告を読み込めませんでした',
      tryAgain: '再試行',
    ),
    'jv': (
      loadingAd: 'Ngemot iklan',
      welcomeBack: 'Sugeng rawuh maneh',
      continueLabel: 'Terusake',
      next: 'Sabanjure',
      loadFailed: 'Iklan ora bisa dimuat',
      tryAgain: 'Coba maneh',
    ),
    'kk': (
      loadingAd: 'Жарнама жүктелуде',
      welcomeBack: 'Қайта қош келдіңіз',
      continueLabel: 'Жалғастыру',
      next: 'Келесі',
      loadFailed: 'Жарнама жүктелмеді',
      tryAgain: 'Қайталап көру',
    ),
    'km': (
      loadingAd: 'កំពុងផ្ទុកពាណិជ្ជកម្ម',
      welcomeBack: 'សូមស្វាគមន៍ការត្រឡប់មកវិញ',
      continueLabel: 'បន្ត',
      next: 'បន្ទាប់',
      loadFailed: 'មិនអាចផ្ទុកពាណិជ្ជកម្មបានទេ',
      tryAgain: 'ព្យាយាមម្តងទៀត',
    ),
    'kn': (
      loadingAd: 'ಜಾಹೀರಾತು ಲೋಡ್ ಆಗುತ್ತಿದೆ',
      welcomeBack: 'ಮರಳಿ ಸುಸ್ವಾಗತ',
      continueLabel: 'ಮುಂದುವರಿಸಿ',
      next: 'ಮುಂದೆ',
      loadFailed: 'ಜಾಹೀರಾತನ್ನು ಲೋಡ್ ಮಾಡಲು ಸಾಧ್ಯವಾಗಲಿಲ್ಲ',
      tryAgain: 'ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ',
    ),
    'ko': (
      loadingAd: '광고 로드 중',
      welcomeBack: '다시 오신 걸 환영해요',
      continueLabel: '계속',
      next: '다음',
      loadFailed: '광고를 불러오지 못했습니다',
      tryAgain: '다시 시도',
    ),
    'ml': (
      loadingAd: 'പരസ്യം ലോഡ് ചെയ്യുന്നു',
      welcomeBack: 'വീണ്ടും സ്വാഗതം',
      continueLabel: 'തുടരുക',
      next: 'അടുത്തത്',
      loadFailed: 'പരസ്യം ലോഡ് ചെയ്യാനായില്ല',
      tryAgain: 'വീണ്ടും ശ്രമിക്കുക',
    ),
    'mr': (
      loadingAd: 'जाहिरात लोड होत आहे',
      welcomeBack: 'पुन्हा स्वागत आहे',
      continueLabel: 'सुरू ठेवा',
      next: 'पुढे',
      loadFailed: 'जाहिरात लोड होऊ शकली नाही',
      tryAgain: 'पुन्हा प्रयत्न करा',
    ),
    'ms': (
      loadingAd: 'Memuatkan iklan',
      welcomeBack: 'Selamat kembali',
      continueLabel: 'Teruskan',
      next: 'Seterusnya',
      loadFailed: 'Gagal memuatkan iklan',
      tryAgain: 'Cuba lagi',
    ),
    'my': (
      loadingAd: 'ကြော်ငြာ ဖွင့်နေသည်',
      welcomeBack: 'ပြန်လည် ကြိုဆိုပါသည်',
      continueLabel: 'ဆက်လုပ်ရန်',
      next: 'ရှေ့သို့',
      loadFailed: 'ကြော်ငြာကို ဖွင့်၍မရပါ',
      tryAgain: 'ထပ်စမ်းကြည့်ပါ',
    ),
    'ne': (
      loadingAd: 'विज्ञापन लोड हुँदैछ',
      welcomeBack: 'फेरि स्वागत छ',
      continueLabel: 'जारी राख्नुहोस्',
      next: 'अर्को',
      loadFailed: 'विज्ञापन लोड गर्न सकिएन',
      tryAgain: 'फेरि प्रयास गर्नुहोस्',
    ),
    'nl': (
      loadingAd: 'Advertentie laden',
      welcomeBack: 'Welkom terug',
      continueLabel: 'Doorgaan',
      next: 'Volgende',
      loadFailed: 'Advertentie kon niet worden geladen',
      tryAgain: 'Opnieuw proberen',
    ),
    'no': (
      loadingAd: 'Laster inn annonse',
      welcomeBack: 'Velkommen tilbake',
      continueLabel: 'Fortsett',
      next: 'Neste',
      loadFailed: 'Kunne ikke laste inn annonsen',
      tryAgain: 'Prøv igjen',
    ),
    'pa': (
      loadingAd: 'ਵਿਗਿਆਪਨ ਲੋਡ ਹੋ ਰਿਹਾ ਹੈ',
      welcomeBack: 'ਮੁੜ ਜੀ ਆਇਆਂ ਨੂੰ',
      continueLabel: 'ਜਾਰੀ ਰੱਖੋ',
      next: 'ਅੱਗੇ',
      loadFailed: 'ਇਸ਼ਤਿਹਾਰ ਲੋਡ ਨਹੀਂ ਹੋ ਸਕਿਆ',
      tryAgain: 'ਦੁਬਾਰਾ ਕੋਸ਼ਿਸ਼ ਕਰੋ',
    ),
    'pl': (
      loadingAd: 'Ładowanie reklamy',
      welcomeBack: 'Witaj ponownie',
      continueLabel: 'Dalej',
      next: 'Dalej',
      loadFailed: 'Nie udało się wczytać reklamy',
      tryAgain: 'Spróbuj ponownie',
    ),
    'ps': (
      loadingAd: 'اعلان بارېږي',
      welcomeBack: 'بېرته ښه راغلاست',
      continueLabel: 'دوام ورکړئ',
      next: 'بل',
      loadFailed: 'اعلان لوډ نشو',
      tryAgain: 'بیا هڅه وکړئ',
    ),
    'pt': (
      loadingAd: 'Carregando anúncio',
      welcomeBack: 'Bem-vindo de volta',
      continueLabel: 'Continuar',
      next: 'Próximo',
      loadFailed: 'Não foi possível carregar o anúncio',
      tryAgain: 'Tentar novamente',
    ),
    'ro': (
      loadingAd: 'Se încarcă anunțul',
      welcomeBack: 'Bine ai revenit',
      continueLabel: 'Continuă',
      next: 'Înainte',
      loadFailed: 'Anunțul nu a putut fi încărcat',
      tryAgain: 'Încearcă din nou',
    ),
    'ru': (
      loadingAd: 'Загрузка рекламы',
      welcomeBack: 'С возвращением',
      continueLabel: 'Продолжить',
      next: 'Далее',
      loadFailed: 'Не удалось загрузить рекламу',
      tryAgain: 'Повторить',
    ),
    'sd': (
      loadingAd: 'اشتهار لوڊ ٿي رهيو آهي',
      welcomeBack: 'ڀلي ڪري آيا',
      continueLabel: 'جاري رکو',
      next: 'اڳيون',
      loadFailed: 'اشتهار لوڊ نه ٿي سگهيو',
      tryAgain: 'ٻيهر ڪوشش ڪريو',
    ),
    'si': (
      loadingAd: 'දැන්වීම පූරණය වෙමින්',
      welcomeBack: 'නැවත සාදරයෙන් පිළිගනිමු',
      continueLabel: 'ඉදිරියට යන්න',
      next: 'ඊළඟ',
      loadFailed: 'දැන්වීම පූරණය කළ නොහැකි විය',
      tryAgain: 'නැවත උත්සාහ කරන්න',
    ),
    'sk': (
      loadingAd: 'Načítava sa reklama',
      welcomeBack: 'Vitajte späť',
      continueLabel: 'Pokračovať',
      next: 'Ďalej',
      loadFailed: 'Reklamu sa nepodarilo načítať',
      tryAgain: 'Skúsiť znova',
    ),
    'sl': (
      loadingAd: 'Nalaganje oglasa',
      welcomeBack: 'Dobrodošli nazaj',
      continueLabel: 'Nadaljuj',
      next: 'Naprej',
      loadFailed: 'Oglasa ni bilo mogoče naložiti',
      tryAgain: 'Poskusi znova',
    ),
    'sr': (
      loadingAd: 'Учитавање огласа',
      welcomeBack: 'Добро дошли назад',
      continueLabel: 'Настави',
      next: 'Даље',
      loadFailed: 'Оглас није могуће учитати',
      tryAgain: 'Покушај поново',
    ),
    'su': (
      loadingAd: 'Ngamuat iklan',
      welcomeBack: 'Wilujeng sumping deui',
      continueLabel: 'Teraskeun',
      next: 'Salajengna',
      loadFailed: 'Iklan teu tiasa dimuat',
      tryAgain: 'Cobian deui',
    ),
    'sv': (
      loadingAd: 'Läser in annons',
      welcomeBack: 'Välkommen tillbaka',
      continueLabel: 'Fortsätt',
      next: 'Nästa',
      loadFailed: 'Det gick inte att läsa in annonsen',
      tryAgain: 'Försök igen',
    ),
    'ta': (
      loadingAd: 'விளம்பரம் ஏற்றப்படுகிறது',
      welcomeBack: 'மீண்டும் வருக',
      continueLabel: 'தொடர்க',
      next: 'அடுத்து',
      loadFailed: 'விளம்பரத்தை ஏற்ற முடியவில்லை',
      tryAgain: 'மீண்டும் முயற்சிக்கவும்',
    ),
    'te': (
      loadingAd: 'ప్రకటన లోడ్ అవుతోంది',
      welcomeBack: 'తిరిగి స్వాగతం',
      continueLabel: 'కొనసాగించండి',
      next: 'తర్వాత',
      loadFailed: 'ప్రకటనను లోడ్ చేయలేకపోయాము',
      tryAgain: 'మళ్లీ ప్రయత్నించండి',
    ),
    'tg': (
      loadingAd: 'Боргирии реклама',
      welcomeBack: 'Боз хуш омадед',
      continueLabel: 'Идома додан',
      next: 'Баъдӣ',
      loadFailed: 'Таблиғ бор нашуд',
      tryAgain: 'Дубора кӯшиш кунед',
    ),
    'th': (
      loadingAd: 'กำลังโหลดโฆษณา',
      welcomeBack: 'ยินดีต้อนรับกลับมา',
      continueLabel: 'ดำเนินการต่อ',
      next: 'ถัดไป',
      loadFailed: 'โหลดโฆษณาไม่สำเร็จ',
      tryAgain: 'ลองอีกครั้ง',
    ),
    'tr': (
      loadingAd: 'Reklam yükleniyor',
      welcomeBack: 'Tekrar hoş geldiniz',
      continueLabel: 'Devam et',
      next: 'İleri',
      loadFailed: 'Reklam yüklenemedi',
      tryAgain: 'Tekrar dene',
    ),
    'uk': (
      loadingAd: 'Завантаження реклами',
      welcomeBack: 'З поверненням',
      continueLabel: 'Продовжити',
      next: 'Далі',
      loadFailed: 'Не вдалося завантажити рекламу',
      tryAgain: 'Повторити',
    ),
    'ur': (
      loadingAd: 'اشتہار لوڈ ہو رہا ہے',
      welcomeBack: 'واپسی پر خوش آمدید',
      continueLabel: 'جاری رکھیں',
      next: 'اگلا',
      loadFailed: 'اشتہار لوڈ نہیں ہو سکا',
      tryAgain: 'دوبارہ کوشش کریں',
    ),
    'uz': (
      loadingAd: 'Reklama yuklanmoqda',
      welcomeBack: 'Yana xush kelibsiz',
      continueLabel: 'Davom etish',
      next: 'Keyingi',
      loadFailed: 'Reklama yuklanmadi',
      tryAgain: 'Qayta urinish',
    ),
    'vi': (
      loadingAd: 'Đang tải quảng cáo',
      welcomeBack: 'Chào mừng quay lại',
      continueLabel: 'Tiếp tục',
      next: 'Tiếp',
      loadFailed: 'Không tải được quảng cáo',
      tryAgain: 'Thử lại',
    ),
    'yo': (
      loadingAd: 'Ń gbé ìpolówó wọlé',
      welcomeBack: 'Ẹ kú àbọ̀ padà',
      continueLabel: 'Tẹ̀síwájú',
      next: 'Èyí tó kàn',
      loadFailed: 'Kò lè gbé ìpolówó náà wọlé',
      tryAgain: 'Gbìyànjú lẹ́ẹ̀kan sí i',
    ),
    'zh': (
      loadingAd: '正在加载广告',
      welcomeBack: '欢迎回来',
      continueLabel: '继续',
      next: '下一步',
      loadFailed: '无法加载广告',
      tryAgain: '重试',
    ),
    'zh_Hant': (
      loadingAd: '正在載入廣告',
      welcomeBack: '歡迎回來',
      continueLabel: '繼續',
      next: '下一步',
      loadFailed: '無法載入廣告',
      tryAgain: '重試',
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
  String loadFailed,
  String tryAgain,
});

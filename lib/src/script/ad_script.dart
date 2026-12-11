import 'dart:convert';

import '../ads/native/native_ad_style.dart';
import 'ad_config_enums.dart';
import 'ad_script_diagnostics.dart';

part 'ad_script_placement.dart';
part 'ad_script_reader.dart';
part 'ad_script_settings.dart';
part 'ad_script_templates.dart';

/// Phiên bản cấu trúc JSON (`version`) mà parser này đọc được.
const int adScriptFormatVersion = 1;

/// Bản chụp cấu hình quảng cáo sau khi đọc JSON từ Remote Config.
///
/// Cấu trúc file:
/// ```
/// { config_version, version, ads_profile, settings,
///   profiles: { full: {settings, placements}, basic: {settings, placements} },
///   templates }
/// ```
/// App tự fetch và activate Remote Config, chọn bộ quảng cáo cho user
/// ([selectScenario]) rồi đưa chuỗi JSON vào đây. Mỗi bộ trong `profiles` đã
/// gộp sẵn mặc định + ghi đè nên chỉ đọc đúng bộ được chọn.
final class AdScript {
  AdScript._({
    required this.configVersion,
    required this.formatVersion,
    required this.profile,
    required this.scenario,
    required this.settings,
    required this.profileSettings,
    required this.placements,
    required this.useTestIds,
    required this.source,
    this.builtInStyles = const {},
  });

  /// Không có cấu hình: chưa có JSON nào (app không truyền cấu hình ban đầu
  /// và Remote Config chưa về). Không có placement nào nên không có quảng
  /// cáo; mọi setting ở mặc định.
  factory AdScript.empty({bool useTestIds = false}) => AdScript._(
    configVersion: null,
    formatVersion: adScriptFormatVersion,
    profile: AdsProfile.fullAll,
    scenario: AdScriptScenario.off,
    settings: AdScriptSettings._parse(null),
    profileSettings: AdProfileSettings._parse(null, 'profiles.off.settings'),
    placements: const {},
    useTestIds: useTestIds,
    source: '',
  );

  /// `config_version`: tên version cấu hình trên web, chỉ để đối chiếu.
  final String? configVersion;

  /// `version`: phiên bản cấu trúc file.
  final int formatVersion;

  /// `ads_profile`: nhóm user nào dùng bộ FULL.
  final AdsProfile profile;

  /// Bộ quảng cáo đang đọc.
  final AdScriptScenario scenario;

  /// `settings` dùng chung cho cả 2 bộ.
  final AdScriptSettings settings;

  /// `profiles.<bộ>.settings` của bộ đang đọc.
  final AdProfileSettings profileSettings;

  /// `profiles.<bộ>.placements` của bộ đang đọc; rỗng khi [scenario] là off.
  final Map<String, AdScriptPlacement> placements;

  /// Bỏ qua ID trong JSON, lấy ID từ `resolveAdUnitIds` của app.
  final bool useTestIds;

  /// Chuỗi JSON đã đọc, để đọc lại với bộ quảng cáo khác giữa phiên; rỗng
  /// khi [isEmpty].
  final String source;

  /// Style đè lên template gốc (dòng `templates` ở gốc file trùng tên template
  /// gốc, vd `"Big2": {"cta_bg": "#FF0000"}`), theo factory ID. Áp ở mọi
  /// placement dùng template đó, kể cả khi nó là template mặc định.
  final Map<String, NativeAdStyle> builtInStyles;

  /// Chưa có cấu hình nào ([AdScript.empty]).
  bool get isEmpty => source.isEmpty;

  AdScriptPlacement? operator [](String key) => placements[key];

  /// Placement native ở chân màn Welcome Back mặc định. Tên duy nhất package
  /// tự đọc theo tên (app không gọi placement này), nên JSON phải đặt đúng tên
  /// này. Native sau inter của `on_resume` dùng ID của chính `on_resume`.
  static const welcomeBackNativeKey = 'native_welcome_back';

  /// Tên placement loại `resume` (mỗi phiên bản chỉ có 1), null nếu không có.
  String? get resumeKey {
    for (final placement in placements.values) {
      if (placement.configType == AdConfigType.resume) return placement.key;
    }
    return null;
  }

  /// Đọc riêng `ads_profile` ở gốc file.
  static AdsProfile readProfile(String source) =>
      AdsProfile.fromJson(_body(source)['ads_profile']);

  /// Chọn bộ quảng cáo theo `ads_profile` và thông tin user do app cung cấp.
  static AdScriptScenario selectScenario(
    String source, {
    required bool isPremium,
    required bool isMarketingUser,
    required bool isTestDevice,
  }) {
    if (isPremium) return AdScriptScenario.off;
    return readProfile(source).scenarioFor(
      isPremium: isPremium,
      isMarketingUser: isMarketingUser,
      isTestDevice: isTestDevice,
    );
  }

  /// Đọc JSON; placement hoặc setting sai sẽ được log và tắt / về mặc định
  /// riêng.
  ///
  /// Chỉ lỗi ở cấp toàn file (JSON hỏng, sai `version`, thiếu `profiles` hoặc
  /// bộ được chọn, `ads_profile` sai) mới báo [FormatException] để bên gọi giữ
  /// cấu hình hợp lệ trước đó.
  ///
  /// [useTestIds] bỏ qua ID trong JSON, dùng ID do `resolveAdUnitIds` của app
  /// trả về (thường là ID test của Google).
  factory AdScript.parse(
    String source, {
    AdScriptScenario scenario = AdScriptScenario.full,
    bool useTestIds = false,
  }) {
    final body = _body(source);
    final version = body['version'];
    final formatVersion = version == null
        ? adScriptFormatVersion
        : version is num && version == version.roundToDouble()
        ? version.toInt()
        : throw FormatException('version must be an integer, got $version');
    if (formatVersion != adScriptFormatVersion) {
      throw FormatException(
        'Unsupported ad config version $formatVersion; '
        'this SDK reads version $adScriptFormatVersion',
      );
    }
    if (!body.containsKey('profiles')) {
      throw const FormatException('Ad config requires profiles');
    }
    final profiles = _object(body['profiles'], 'profiles');
    final profile = AdsProfile.fromJson(body['ads_profile']);
    final settings = AdScriptSettings._parse(body['settings']);
    final templates = _TemplateCatalog(body[AdConfigTemplateKeys.templates]);

    final selected = scenario == AdScriptScenario.off
        ? const <String, Object?>{}
        : profiles.containsKey(scenario.name)
        ? _object(profiles[scenario.name], 'profiles.${scenario.name}')
        : throw FormatException('profiles.${scenario.name} is required');
    final profilePath = 'profiles.${scenario.name}';
    final profileSettings = AdProfileSettings._parse(
      selected['settings'],
      '$profilePath.settings',
    );

    var rawPlacements = const <String, Object?>{};
    if (selected['placements'] != null) {
      try {
        rawPlacements = _object(
          selected['placements'],
          '$profilePath.placements',
        );
      } on FormatException catch (error) {
        logAdScriptError(
          '$profilePath.placements',
          error.message,
          action: 'all placements disabled',
        );
      }
    }
    final placements = <String, AdScriptPlacement>{
      for (final entry in rawPlacements.entries)
        entry.key: AdScriptPlacement._parse(
          entry.key,
          entry.value,
          templates,
          path: '$profilePath.placements.${entry.key}',
          useTestIds: useTestIds,
        ),
    };

    return AdScript._(
      configVersion: body['config_version']?.toString(),
      formatVersion: formatVersion,
      profile: profile,
      scenario: scenario,
      settings: settings,
      profileSettings: profileSettings,
      placements: Map.unmodifiable(placements),
      useTestIds: useTestIds,
      source: source,
      builtInStyles: templates.builtInStyles,
    );
  }

  static Map<String, Object?> _body(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw FormatException('Invalid ad config JSON: ${error.message}');
    }
    final root = _object(decoded, 'ad config');
    // Chấp nhận cả JSON trực tiếp và JSON được bọc trong trường `response`.
    return root.containsKey('response')
        ? _object(root['response'], 'response')
        : root;
  }
}

/// Giữ script gần nhất khi toàn bộ JSON mới không thể phân tích.
///
/// Sau khi cập nhật thành công, bên gọi cần tạo coordinator mới từ [current].
/// Nếu danh sách ad unit ID đã đổi, app cần khởi tạo lại CoreAds tại thời điểm
/// an toàn vì quảng cáo đang hiển thị có thể bị giải phóng.
///
/// [current] null = chưa có cấu hình ([AdScript.empty]); lúc đó [tryUpdate]
/// không có bộ cũ để giữ nên bắt buộc truyền `scenario`.
final class AdScriptStore {
  AdScriptStore(AdScript? current, {this.useTestIds = false})
    : current = current ?? AdScript.empty(useTestIds: useTestIds);

  AdScript current;
  final bool useTestIds;
  FormatException? lastError;

  bool tryUpdate(String source, {AdScriptScenario? scenario}) {
    try {
      if (scenario == null && current.isEmpty) {
        throw const FormatException(
          'scenario is required for the first config',
        );
      }
      current = AdScript.parse(
        source,
        scenario: scenario ?? current.scenario,
        useTestIds: useTestIds,
      );
      lastError = null;
      return true;
    } on FormatException catch (error) {
      logAdScriptError('script', error.message, action: 'previous script kept');
      lastError = error;
      return false;
    }
  }
}

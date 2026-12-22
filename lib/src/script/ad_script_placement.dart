part of 'ad_script.dart';

/// 1 placement trong `profiles.<bộ>.placements`.
///
/// Placement sai cấu hình vẫn có mặt với [enable] = false để coordinator
/// không báo thiếu key; lỗi đã được log lúc parse.
final class AdScriptPlacement {
  AdScriptPlacement._({
    required this.key,
    required this.enable,
    required this.adIds,
    this.configType,
    this.configFormat,
    this.nativeTemplate,
    this.nativeStyle,
    this.templates = const [],
    this.waitTime = Duration.zero,
    this.stepCount = 1,
    this.pages = const {},
    this.refreshRate,
    this.collapsiblePosition = AdCollapsiblePosition.bottom,
    this.collapseOpenAd = CollapseOpenAdPolicy.off,
    this.fallback = AdFallbackMode.showAvailable,
    this.customUi = false,
    this.selectedBranches = const [],
    this.units = const {},
  });

  factory AdScriptPlacement._disabled(
    String key, {
    Map<AdUnitKind, List<String>> adIds = const {},
    AdConfigType? configType,
    AdConfigFormat? configFormat,
  }) => AdScriptPlacement._(
    key: key,
    enable: false,
    adIds: adIds,
    configType: configType,
    configFormat: configFormat,
  );

  final String key;

  /// `type`; null khi giá trị sai.
  final AdConfigType? configType;

  /// `ad_type`; null khi giá trị sai.
  final AdConfigFormat? configFormat;

  /// `enable` sau khi kiểm tra; false nếu placement sai cấu hình.
  final bool enable;

  /// `ad_ids` như trong JSON, giữ cả khi placement tắt (dùng cho bù Splash).
  final Map<AdUnitKind, List<String>> adIds;

  /// Factory ID của `template`; null thì coordinator chọn mặc định theo ad type.
  final String? nativeTemplate;

  /// Style của `template` (template riêng, hoặc style đè của template gốc)
  /// trong `templates` ở gốc file. Null + template mặc định thì coordinator
  /// lấy style đè của template mặc định.
  final NativeAdStyle? nativeStyle;

  /// `templates` của placement khi dùng từ 2 template; phần tử đầu là
  /// template chính.
  final List<AdScriptTemplateOption> templates;

  /// `wait_ms`: đếm ngược trước khi đóng được native toàn màn hình.
  final Duration waitTime;

  /// `step`: cứ n lần gọi mới hiện 1 lần (placement type inter).
  final int stepCount;

  /// `pages`: chèn native toàn màn hình sau các trang này (type onboarding).
  final Set<int> pages;

  /// `refresh_ms`; null = không tự tải lại (type banner).
  final Duration? refreshRate;

  /// `collapsible_position` (ad type banner_collapsible, native_as_banner_collap):
  /// phần thu gọn nằm ở mép trên hay mép dưới của khung lúc mở rộng.
  final AdCollapsiblePosition collapsiblePosition;

  /// Nút thu gọn mở quảng cáo (ad type native_as_banner_collap): `version` 1
  /// đọc `open_ad_on_clicks`, 2 đọc `open_ad_click_from` / `open_ad_percent` /
  /// `open_ad_percent_step` (đếm theo [key]).
  final CollapseOpenAdPolicy collapseOpenAd;

  /// `fallback` (ad type inter_then_native).
  final AdFallbackMode fallback;

  /// `custom_ui` (type resume): app dùng màn Welcome Back riêng.
  final bool customUi;

  /// Nhánh ad theo thứ tự hiển thị, ví dụ `inter` rồi `native_inter`.
  final List<String> selectedBranches;
  final Map<String, AdScriptUnit> units;

  AdScriptUnit? unit(String branch) => units[branch];

  static AdScriptPlacement _parse(
    String key,
    Object? raw,
    _TemplateCatalog templates, {
    required String path,
    required bool useTestIds,
    int formatVersion = adScriptFormatVersion,
  }) {
    if (raw is! Map) {
      logAdScriptError(path, 'Expected a placement object');
      return AdScriptPlacement._disabled(key);
    }
    final values = _object(raw, path);
    var adIds = const <AdUnitKind, List<String>>{};
    try {
      adIds = _adIds(values['ad_ids'], '$path.ad_ids');
    } on FormatException catch (error) {
      logAdScriptError('$path.ad_ids', error.message);
    }
    final type = AdConfigType.fromKey(values['type']);
    final format = AdConfigFormat.fromKey(values['ad_type']);
    try {
      if (type == null) {
        throw FormatException('type ${values['type']} is not supported');
      }
      if (format == null) {
        throw FormatException('ad_type ${values['ad_type']} is not supported');
      }
      if (!type.allows(format)) {
        throw FormatException(
          'ad_type ${format.key} is not allowed for type ${type.key}',
        );
      }
      final enable = values['enable'];
      if (enable is! bool) {
        throw const FormatException('enable must be true or false');
      }

      String? nativeTemplate;
      NativeAdStyle? nativeStyle;
      var templateOptions = const <AdScriptTemplateOption>[];
      if (format.usesNativeTemplate) {
        final allowed = AdTemplateGroup.allowedFor(type, format);
        if (values[AdConfigTemplateKeys.placementTemplate] case final name?) {
          // Như base Android: tên lạ, base lạ hay sai nhóm với ad_type đều
          // dùng template mặc định của ad_type, không tắt placement.
          final template = templates.resolve(name.toString(), allowed);
          nativeTemplate = template.factoryId;
          nativeStyle = template.style;
          if (template.problem case final problem?) {
            logAdScriptError(
              '$path.${AdConfigTemplateKeys.placementTemplate}',
              problem,
              action: 'default template of ${format.key} used',
            );
          }
        }
        templateOptions = _templateOptions(
          values[AdConfigTemplateKeys.placementTemplates],
          templates,
          allowed,
          path,
        );
      }

      final branches = <String>[];
      final units = <String, AdScriptUnit>{};
      if (enable) {
        for (final kind in format.unitKinds) {
          final branch = _branchFor(format, kind);
          final ids = adIds[kind] ?? const <String>[];
          if (useTestIds) {
            units[branch] = AdScriptUnit._(names: [key], ids: const []);
          } else if (ids.isEmpty) {
            throw FormatException('ad_ids.${kind.key} is empty');
          } else {
            units[branch] = AdScriptUnit._(names: const [], ids: ids);
          }
          branches.add(branch);
        }
      }

      final read = _Reader(values, path);
      final refreshMs = type == AdConfigType.banner
          ? read.refreshMilliseconds('refresh_ms')
          : 0;
      return AdScriptPlacement._(
        key: key,
        enable: enable,
        adIds: adIds,
        configType: type,
        configFormat: format,
        nativeTemplate: nativeTemplate,
        nativeStyle: nativeStyle,
        templates: templateOptions,
        waitTime: read.milliseconds('wait_ms', min: 0, max: 30000, fallback: 0),
        stepCount: type == AdConfigType.inter
            ? read.integer('step', min: 1, max: 100, fallback: 1)
            : 1,
        pages: type == AdConfigType.onboarding
            ? read.positiveIntSet('pages')
            : const {},
        refreshRate: refreshMs == 0 ? null : Duration(milliseconds: refreshMs),
        collapsiblePosition:
            format == AdConfigFormat.bannerCollapsible ||
                format == AdConfigFormat.nativeAsBannerCollap
            ? read.choice(
                'collapsible_position',
                AdCollapsiblePosition.values,
                (position) => position.key,
                AdCollapsiblePosition.bottom,
              )
            : AdCollapsiblePosition.bottom,
        collapseOpenAd: format == AdConfigFormat.nativeAsBannerCollap
            ? read.collapseOpenAd(key, formatVersion: formatVersion)
            : CollapseOpenAdPolicy.off,
        fallback: format == AdConfigFormat.interThenNative
            ? read.choice(
                'fallback',
                AdFallbackMode.values,
                (mode) => mode.key,
                AdFallbackMode.showAvailable,
              )
            : AdFallbackMode.showAvailable,
        customUi: type == AdConfigType.resume
            ? read.boolean('custom_ui', false)
            : false,
        selectedBranches: List.unmodifiable(branches),
        units: Map.unmodifiable(units),
      );
    } on FormatException catch (error) {
      logAdScriptError(path, error.message);
      return AdScriptPlacement._disabled(
        key,
        adIds: adIds,
        configType: type,
        configFormat: format,
      );
    }
  }

  /// Tên nhánh nội bộ; là hậu tố của key AdPlacement (`<placement>.<nhánh>`).
  static String _branchFor(AdConfigFormat format, AdUnitKind kind) =>
      switch (kind) {
        AdUnitKind.aoa => 'app_open',
        AdUnitKind.inter => 'inter',
        AdUnitKind.banner => 'banner',
        AdUnitKind.reward => 'reward',
        AdUnitKind.rewardInter => 'reward_inter',
        AdUnitKind.native => switch (format) {
          AdConfigFormat.nativeAsInter ||
          AdConfigFormat.interThenNative => 'native_inter',
          AdConfigFormat.nativeAsBannerCollap => 'native_collap',
          _ => 'native',
        },
      };

  static Map<AdUnitKind, List<String>> _adIds(Object? raw, String path) {
    if (raw == null) return const {};
    final values = _object(raw, path);
    final result = <AdUnitKind, List<String>>{};
    for (final entry in values.entries) {
      final kind = AdUnitKind.fromKey(entry.key);
      if (kind == null) {
        logAdScriptError(
          '$path.${entry.key}',
          'unknown ad unit type',
          action: 'ignored',
        );
        continue;
      }
      final list = entry.value;
      if (list is! List) {
        throw FormatException('${entry.key} must be a list of ad unit IDs');
      }
      final ids = list
          .whereType<String>()
          .map((id) => id.trim())
          .where((id) => id.isNotEmpty)
          .toList();
      if (ids.length > 3) {
        logAdScriptError(
          '$path.${entry.key}',
          'at most 3 IDs are allowed, got ${ids.length}',
          action: 'first 3 IDs used',
        );
      }
      result[kind] = List.unmodifiable(ids.take(3));
    }
    return Map.unmodifiable(result);
  }

  static List<AdScriptTemplateOption> _templateOptions(
    Object? raw,
    _TemplateCatalog templates,
    Set<AdTemplateGroup> allowed,
    String path,
  ) {
    if (raw == null) return const [];
    final listPath = '$path.${AdConfigTemplateKeys.placementTemplates}';
    if (raw is! List) {
      logAdScriptError(listPath, 'must be a list', action: 'ignored');
      return const [];
    }
    final options = <AdScriptTemplateOption>[];
    for (var i = 0; i < raw.length; i++) {
      final itemPath = '$listPath[$i]';
      try {
        final item = _object(raw[i], itemPath);
        final name = item['template']?.toString();
        if (name == null || name.isEmpty) {
          throw const FormatException('template is required');
        }
        final template = templates.resolve(name, allowed);
        if (template.problem case final problem?) {
          logAdScriptError(
            itemPath,
            problem,
            action: 'default template of the ad type used',
          );
        }
        options.add(
          AdScriptTemplateOption._(
            name: name,
            factoryId: template.factoryId,
            style: template.style,
            description: item['desc']?.toString(),
          ),
        );
      } on FormatException catch (error) {
        logAdScriptError(itemPath, error.message, action: 'template ignored');
      }
    }
    return List.unmodifiable(options);
  }
}

/// 1 phần tử trong `templates` của placement.
final class AdScriptTemplateOption {
  const AdScriptTemplateOption._({
    required this.name,
    required this.factoryId,
    this.style,
    this.description,
  });

  /// Tên template trong JSON (gốc hoặc riêng).
  final String name;

  /// Factory ID; null = template mặc định của ad type (tên lạ, base lạ hoặc
  /// sai nhóm).
  final String? factoryId;
  final NativeAdStyle? style;

  /// `desc`: template này dùng ở màn nào.
  final String? description;
}

/// Ad unit của một nhánh: ID thật từ `ad_ids`, hoặc tên để app đổi sang ID
/// test khi chạy với `useTestIds`.
final class AdScriptUnit {
  AdScriptUnit._({required this.names, required this.ids});

  /// Tên đưa vào `resolveAdUnitIds` của app (chế độ ID test).
  final List<String> names;

  /// Ad unit ID theo thứ tự ưu tiên (giá sàn cao trước).
  final List<String> ids;
}

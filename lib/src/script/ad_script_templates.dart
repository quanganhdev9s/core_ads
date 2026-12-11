part of 'ad_script.dart';

/// Template đã chọn cho 1 placement (hoặc 1 phần tử `templates` của nó).
///
/// [factoryId] null = dùng template mặc định của `ad_type` (coordinator chọn).
/// [style] null + template mặc định thì coordinator lấy style đè của template
/// gốc đó ([AdScript.builtInStyle]). [problem] là lý do phải về mặc định,
/// để bên gọi log kèm đường dẫn.
typedef _ResolvedTemplate = ({
  String? factoryId,
  NativeAdStyle? style,
  String? problem,
});

/// Đọc `templates` ở gốc file theo đúng quy tắc của base Android:
/// - tên mới (vd `cta_top_purple`) = template riêng: layout của `base` + style;
///   không thừa hưởng style đè của template gốc `base`;
/// - tên trùng template gốc (vd `Big2`) = chỉ đè style lên template đó ở mọi
///   placement dùng nó, kể cả khi nó là mặc định; `base` của dòng này bỏ qua;
/// - tên không phân biệt hoa thường.
final class _TemplateCatalog {
  _TemplateCatalog(Object? raw) {
    for (final entry in _safeObject(raw).entries) {
      final path = '${AdConfigTemplateKeys.templates}.${entry.key}';
      final Map<String, Object?> fields;
      try {
        fields = _object(entry.value, path);
      } on FormatException catch (error) {
        logAdScriptError(path, error.message, action: 'template ignored');
        continue;
      }
      final style = NativeAdStyle.fromJson({
        for (final field in fields.entries)
          if (field.key != AdConfigTemplateKeys.base) field.key: field.value,
      });
      if (AdConfigTemplate.fromKey(entry.key) case final builtIn?) {
        if (style != null) _builtInStyles[builtIn.factoryId] = style;
      } else {
        _custom[entry.key.trim().toLowerCase()] = (
          base: fields[AdConfigTemplateKeys.base]?.toString().trim() ?? '',
          style: style,
          path: path,
        );
      }
    }
  }

  final Map<String, ({String base, NativeAdStyle? style, String path})>
  _custom = {};
  final Map<String, NativeAdStyle> _builtInStyles = {};

  /// Style đè lên template gốc, theo factory ID (vd `Big2`, `Collap1Expanded`).
  Map<String, NativeAdStyle> get builtInStyles =>
      Map.unmodifiable(_builtInStyles);

  static Map<String, Object?> _safeObject(Object? raw) {
    if (raw == null) return const {};
    try {
      return _object(raw, AdConfigTemplateKeys.templates);
    } on FormatException catch (error) {
      logAdScriptError(
        AdConfigTemplateKeys.templates,
        error.message,
        action: 'custom templates ignored',
      );
      return const {};
    }
  }

  /// Chọn template cho tên [name] trong số nhóm [allowed] của `ad_type`.
  ///
  /// Không bao giờ tắt placement: tên lạ, `base` lạ, hay template sai nhóm
  /// đều về template mặc định của `ad_type` (như base Android), để web thêm
  /// template mới thì bản app cũ vẫn có quảng cáo. Template riêng về mặc định
  /// vẫn giữ style của nó.
  _ResolvedTemplate resolve(String name, Set<AdTemplateGroup> allowed) {
    final key = name.trim().toLowerCase();
    if (key.isEmpty) return (factoryId: null, style: null, problem: null);

    final String factoryId;
    final NativeAdStyle? style;
    final builtIn = AdConfigTemplate.fromKey(key);
    if (builtIn != null) {
      factoryId = builtIn.factoryId;
      style = _builtInStyles[factoryId];
    } else if (_custom[key] case final custom?) {
      final base = AdConfigTemplate.fromKey(custom.base);
      if (base == null) {
        return (
          factoryId: null,
          style: custom.style,
          problem:
              '${custom.path}.${AdConfigTemplateKeys.base} must be a built-in '
              'template, got "${custom.base}"',
        );
      }
      factoryId = base.factoryId;
      style = custom.style;
    } else {
      return (
        factoryId: null,
        style: null,
        problem: 'unknown native template "$name"',
      );
    }

    final group = AdTemplateGroup.ofFactory(factoryId);
    if (!allowed.contains(group)) {
      return (
        factoryId: null,
        // Style đè của template gốc sai nhóm không áp lên template mặc định.
        style: builtIn == null ? style : null,
        problem:
            'template $name (${group?.name}) does not fit this ad_type; '
            'allowed: ${allowed.map((group) => group.name).join(', ')}',
      );
    }
    return (factoryId: factoryId, style: style, problem: null);
  }
}

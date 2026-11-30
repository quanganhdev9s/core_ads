part of 'ad_script.dart';

/// Đọc và kiểm `templates` ở gốc file theo từng tên khi placement cần.
final class _TemplateCatalog {
  _TemplateCatalog(Object? raw) : _raw = _safeObject(raw);

  final Map<String, Object?> _raw;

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

  /// Template riêng (base + style) hoặc template gốc có sẵn trong SDK.
  ({String factoryId, NativeAdStyle? style}) resolve(
    String name,
    Set<AdTemplateGroup> allowed,
  ) {
    final ({String factoryId, NativeAdStyle? style}) result;
    if (_raw.containsKey(name)) {
      final path = '${AdConfigTemplateKeys.templates}.$name';
      final fields = _object(_raw[name], path);
      final base = fields[AdConfigTemplateKeys.base]?.toString().trim() ?? '';
      final builtIn = AdConfigTemplate.fromKey(base);
      if (builtIn == null) {
        throw FormatException(
          '$path.${AdConfigTemplateKeys.base} must be a built-in template, '
          'got "$base"',
        );
      }
      result = (
        factoryId: builtIn.factoryId,
        style: NativeAdStyle.fromJson({
          for (final entry in fields.entries)
            if (entry.key != AdConfigTemplateKeys.base) entry.key: entry.value,
        }),
      );
    } else if (AdConfigTemplate.fromKey(name) case final builtIn?) {
      result = (factoryId: builtIn.factoryId, style: null);
    } else {
      throw FormatException('Unknown native template: $name');
    }
    final group = AdTemplateGroup.ofFactory(result.factoryId);
    if (!allowed.contains(group)) {
      throw _TemplateGroupMismatch(
        'template $name (${group?.name}) does not fit this ad_type; '
        'allowed: ${allowed.map((group) => group.name).join(', ')}',
      );
    }
    return result;
  }
}

/// Template có thật nhưng không thuộc nhóm mà ad type cho phép.
final class _TemplateGroupMismatch extends FormatException {
  const _TemplateGroupMismatch(super.message);
}

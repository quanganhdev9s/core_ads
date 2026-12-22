part of 'ad_script.dart';

/// Đọc key tùy chọn; sai kiểu thì log và dùng mặc định, vượt giới hạn thì log
/// và kéo về biên.
final class _Reader {
  _Reader(this.values, this.path);

  final Map<String, Object?> values;
  final String path;

  int integer(
    String key, {
    required int min,
    required int max,
    required int fallback,
  }) {
    final value = values[key];
    if (value == null) return fallback;
    if (value is! num || value != value.roundToDouble()) {
      _warn(key, 'must be an integer, got $value', 'default $fallback used');
      return fallback;
    }
    final number = value.toInt();
    if (number < min || number > max) {
      final clamped = number.clamp(min, max);
      _warn(key, 'must be in $min..$max, got $number', 'clamped to $clamped');
      return clamped;
    }
    return number;
  }

  Duration milliseconds(
    String key, {
    required int min,
    required int max,
    required int fallback,
  }) => Duration(
    milliseconds: integer(key, min: min, max: max, fallback: fallback),
  );

  /// `refresh_ms`: 0 hoặc 30000–3600000 (AdMob yêu cầu tối thiểu 30 giây).
  int refreshMilliseconds(String key) {
    final value = integer(key, min: 0, max: 3600000, fallback: 0);
    if (value > 0 && value < 30000) {
      _warn(key, 'must be 0 or at least 30000, got $value', 'raised to 30000');
      return 30000;
    }
    return value;
  }

  bool boolean(String key, bool fallback) {
    final value = values[key];
    if (value == null) return fallback;
    if (value is bool) return value;
    _warn(key, 'must be true or false, got $value', 'default $fallback used');
    return fallback;
  }

  T choice<T>(
    String key,
    List<T> options,
    String Function(T option) keyOf,
    T fallback,
  ) {
    final value = values[key];
    if (value == null) return fallback;
    for (final option in options) {
      if (keyOf(option) == value) return option;
    }
    _warn(
      key,
      'must be one of ${options.map(keyOf).join(', ')}, got $value',
      'default ${keyOf(fallback)} used',
    );
    return fallback;
  }

  List<String> stringList(String key) {
    final value = values[key];
    if (value == null) return const [];
    if (value is! List) {
      _warn(key, 'must be a list of names', 'ignored');
      return const [];
    }
    return List.unmodifiable(
      value
          .whereType<String>()
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty),
    );
  }

  Set<int> positiveIntSet(String key) {
    final value = values[key];
    if (value == null) return const {};
    final result = <int>{};
    if (value is List) {
      for (final item in value) {
        if (item is num && item == item.roundToDouble() && item >= 1) {
          result.add(item.toInt());
        } else {
          result.clear();
          break;
        }
      }
      if (result.isNotEmpty || value.isEmpty) return Set.unmodifiable(result);
    }
    _warn(key, 'must be a list of numbers from 1, got $value', 'ignored');
    return const {};
  }

  /// Nút thu gọn mở quảng cáo của native thu gọn được, theo `version` của
  /// file: 1 = `open_ad_on_clicks`, 2 trở lên = `open_ad_click_from` /
  /// `open_ad_percent` / `open_ad_percent_step` (đếm theo vị trí
  /// [counterKey]). Key của định dạng kia còn trong file thì báo và bỏ qua.
  CollapseOpenAdPolicy collapseOpenAd(
    String counterKey, {
    required int formatVersion,
  }) {
    const listKey = 'open_ad_on_clicks';
    const percentKeys = [
      'open_ad_click_from',
      'open_ad_percent',
      'open_ad_percent_step',
    ];
    if (formatVersion < 2) {
      for (final key in percentKeys.where(values.containsKey)) {
        _warn(
          key,
          'needs version 2, file is version $formatVersion',
          'ignored',
        );
      }
      return CollapseOpenAdPolicy(openOnClicks: positiveIntSet(listKey));
    }
    if (values.containsKey(listKey)) {
      _warn(
        listKey,
        'version $formatVersion uses ${percentKeys.join(' / ')}',
        'ignored',
      );
    }
    return CollapseOpenAdPolicy(
      clickFrom: integer(percentKeys[0], min: 0, max: 1000000, fallback: 0),
      percent: integer(percentKeys[1], min: 0, max: 100, fallback: 0),
      percentStep: integer(percentKeys[2], min: 0, max: 100, fallback: 0),
      counterKey: counterKey,
    );
  }

  void _warn(String key, String reason, String action) =>
      logAdScriptError('$path.$key', reason, action: action);
}

Map<String, Object?> _object(Object? value, String path) {
  if (value is! Map) throw FormatException('$path must be a JSON object');
  final result = <String, Object?>{};
  for (final entry in value.entries) {
    if (entry.key is! String) {
      throw FormatException('$path contains a non-string key');
    }
    result[entry.key as String] = entry.value;
  }
  return result;
}

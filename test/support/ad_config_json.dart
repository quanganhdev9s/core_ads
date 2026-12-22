import 'dart:convert';

/// Dựng JSON cấu hình quảng cáo đúng cấu trúc tài liệu cho test; mặc định
/// định dạng [version] 2.
///
/// Placement thiếu `enable` được bật; thiếu `ad_ids` được điền ID giả
/// `<placement>.<loại>` theo `ad_type`.
String adConfigJson({
  Map<String, Map<String, Object?>> full = const {},
  Map<String, Map<String, Object?>> basic = const {},
  Map<String, Object?> settings = const {},
  Map<String, Object?> fullSettings = const {},
  Map<String, Object?> basicSettings = const {},
  Map<String, Object?> templates = const {},
  int adsProfile = 1,
  int version = 2,
}) => jsonEncode({
  'config_version': 'test',
  'version': version,
  'ads_profile': adsProfile,
  'settings': settings,
  'profiles': {
    'full': {'settings': fullSettings, 'placements': _placements(full)},
    'basic': {'settings': basicSettings, 'placements': _placements(basic)},
  },
  'templates': templates,
});

Map<String, Object?> _placements(Map<String, Map<String, Object?>> values) => {
  for (final entry in values.entries)
    entry.key: {
      'enable': true,
      ...entry.value,
      if (!entry.value.containsKey('ad_ids'))
        'ad_ids': {
          for (final kind in _unitKinds(entry.value['ad_type']))
            kind: ['${entry.key}.$kind'],
        },
    },
};

List<String> _unitKinds(Object? adType) => switch (adType) {
  'aoa' => const ['aoa'],
  'inter' => const ['inter'],
  'inter_then_native' => const ['inter', 'native'],
  'native' ||
  'native_as_inter' ||
  'native_as_banner' ||
  'native_as_banner_collap' => const ['native'],
  'banner' || 'banner_collapsible' => const ['banner'],
  'reward' => const ['reward'],
  'reward_inter' => const ['reward_inter'],
  _ => const [],
};

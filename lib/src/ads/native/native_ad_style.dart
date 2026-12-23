import 'dart:ui' show Color;

/// Tên các thuộc tính style trong JSON và key truyền qua native factory.
abstract final class NativeAdStyleKeys {
  static const ctaBackground = 'cta_bg';
  static const ctaText = 'cta_text';
  static const ctaCornerDp = 'cta_corner_dp';
  static const cardBackground = 'card_bg';
  static const cardCornerDp = 'card_corner_dp';
  static const cardStroke = 'card_stroke';
  static const cardStrokeDp = 'card_stroke_dp';
  static const titleColor = 'title_color';
  static const bodyColor = 'body_color';
  static const ctaHeightDp = 'cta_height_dp';
  static const ctaTextSp = 'cta_text_sp';
  static const titleTextSp = 'title_text_sp';
  static const bodyTextSp = 'body_text_sp';
  static const mediaHeightDp = 'media_height_dp';
  static const iconSizeDp = 'icon_size_dp';
  static const cardPaddingDp = 'card_padding_dp';

  static const factoryOption = 'nativeStyle';
}

/// Style ghi đè của 1 template riêng trong `templates` ở gốc file.
final class NativeAdStyle {
  NativeAdStyle._(this.values);

  final Map<String, Object> values;

  /// `media_height_dp` (đã kẹp 120–400); null khi style không đặt. Với mẫu có
  /// media co giãn đây là chiều cao tối đa của media (xem
  /// `NativeAdTemplate.slotHeight`).
  double? get mediaHeight =>
      (values[NativeAdStyleKeys.mediaHeightDp] as num?)?.toDouble();

  /// Màu của [key] (`#RRGGBB` hoặc `#AARRGGBB`); null khi style không đặt
  /// hoặc là gradient (`cta_bg`, xem [ctaGradient]).
  Color? color(String key) {
    final value = values[key];
    return value is String ? _parse(value) : null;
  }

  /// `cta_bg` dạng gradient: `{angle, stops: [{color, pos}]}` đã chuẩn hoá
  /// ([fromJson]); null khi `cta_bg` là 1 màu hoặc không đặt.
  ({int angle, List<Color> colors, List<double> positions})? get ctaGradient {
    final value = values[NativeAdStyleKeys.ctaBackground];
    if (value is! Map) return null;
    final stops = (value[_stops] as List).cast<Map<Object?, Object?>>();
    return (
      angle: value[_angle] as int,
      colors: [for (final stop in stops) _parse(stop[_color] as String)],
      positions: [for (final stop in stops) stop[_pos] as double],
    );
  }

  static Color _parse(String value) {
    final hex = value.substring(1);
    final color = int.parse(hex, radix: 16);
    return Color(hex.length == 6 ? 0xFF000000 | color : color);
  }

  static final _hexColor = RegExp(r'^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');
  static const _angle = 'angle';
  static const _stops = 'stops';
  static const _color = 'color';
  static const _pos = 'pos';
  static const _maxStops = 8;

  /// Gradient của `cta_bg` như base Android: `angle` độ (0 = trái → phải,
  /// 90 = dưới → lên, đưa về 0–359), `stops` gồm `{color, pos}` với `pos`
  /// 0–100 (đổi về 0–1, kéo về trong khoảng). Điểm sai bị bỏ, xếp theo `pos`,
  /// tối đa 8 điểm; còn ít hơn 2 điểm thì null (CTA giữ nền của template).
  static Map<String, Object>? _gradient(Map<Object?, Object?> raw) {
    final stops = <({String color, double pos})>[];
    if (raw[_stops] case final List<Object?> items) {
      for (final item in items) {
        if (item is! Map) continue;
        final color = item[_color];
        final pos = item[_pos];
        if (color is! String || !_hexColor.hasMatch(color)) continue;
        if (pos is! num || !pos.isFinite) continue;
        stops.add((color: color, pos: (pos / 100).clamp(0, 1).toDouble()));
      }
    }
    // Sắp ổn định: điểm trùng `pos` giữ thứ tự trong JSON.
    final sorted =
        [for (final (index, stop) in stops.indexed) (index: index, stop: stop)]
          ..sort((a, b) {
            final byPos = a.stop.pos.compareTo(b.stop.pos);
            return byPos != 0 ? byPos : a.index.compareTo(b.index);
          });
    final kept = sorted.take(_maxStops).map((entry) => entry.stop).toList();
    if (kept.length < 2) return null;
    final angle = raw[_angle];
    return Map.unmodifiable({
      _angle: angle is num && angle.isFinite ? angle.toInt() % 360 : 0,
      _stops: List<Map<String, Object>>.unmodifiable([
        for (final stop in kept)
          Map<String, Object>.unmodifiable({
            _color: stop.color,
            _pos: stop.pos,
          }),
      ]),
    });
  }

  static const _colors = {
    NativeAdStyleKeys.ctaBackground,
    NativeAdStyleKeys.ctaText,
    NativeAdStyleKeys.cardBackground,
    NativeAdStyleKeys.cardStroke,
    NativeAdStyleKeys.titleColor,
    NativeAdStyleKeys.bodyColor,
  };
  static const _numbers = <String, (num, num)>{
    NativeAdStyleKeys.ctaCornerDp: (0, 100),
    NativeAdStyleKeys.cardCornerDp: (0, 100),
    NativeAdStyleKeys.cardStrokeDp: (0, 10),
    NativeAdStyleKeys.ctaHeightDp: (28, 80),
    NativeAdStyleKeys.ctaTextSp: (10, 24),
    NativeAdStyleKeys.titleTextSp: (10, 28),
    NativeAdStyleKeys.bodyTextSp: (9, 22),
    NativeAdStyleKeys.mediaHeightDp: (120, 400),
    NativeAdStyleKeys.iconSizeDp: (24, 96),
    NativeAdStyleKeys.cardPaddingDp: (0, 32),
  };

  /// Giá trị số vượt giới hạn được kéo về biên gần nhất. Giá trị sai kiểu
  /// hoặc sai định dạng màu bị bỏ qua để giữ giá trị của template gốc.
  /// `cta_bg` nhận màu `#hex` hoặc gradient `{angle, stops}` (xem
  /// [ctaGradient]); gradient được chuẩn hoá trước khi gửi xuống factory.
  static NativeAdStyle? fromJson(Map<String, Object?> raw) {
    final parsed = <String, Object>{};
    for (final entry in raw.entries) {
      final key = entry.key;
      final value = entry.value;
      if (_colors.contains(key) &&
          value is String &&
          _hexColor.hasMatch(value)) {
        parsed[key] = value;
      } else if (key == NativeAdStyleKeys.ctaBackground && value is Map) {
        if (_gradient(value) case final gradient?) parsed[key] = gradient;
      } else if (_numbers[key] case final range?) {
        if (value is num && value.isFinite) {
          parsed[key] = value.clamp(range.$1, range.$2);
        }
      }
    }
    if (parsed.isEmpty) return null;
    return NativeAdStyle._(Map.unmodifiable(parsed));
  }
}

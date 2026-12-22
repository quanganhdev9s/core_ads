import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Nút X / thu gọn của native thu gọn được (`native_as_banner_collap`) mở
/// trang quảng cáo thay vì thu gọn. File cấu hình chọn một trong hai cách theo
/// `version` của file:
///
/// - `version` 1, `open_ad_on_clicks` = [openOnClicks]: lượt bấm nút thu gọn
///   thứ mấy (đếm từ 1) thì lượt đó đi xuống native bên dưới. Đếm mọi lượt
///   bấm nút thu gọn, trong vòng đời widget.
/// - `version` 2, `open_ad_click_from` = [clickFrom], `open_ad_percent` =
///   [percent], `open_ad_percent_step` = [percentStep] (như `CollapClickGate`
///   của base Android): trước lần bấm [clickFrom] nút chỉ thu gọn; từ lần đó
///   tỉ lệ mở là [percent] %, mỗi lần trượt cộng thêm [percentStep] điểm %
///   (tối đa 100). Trang quảng cáo mở bằng bất kỳ cách nào (nút X, thẻ, CTA)
///   thì đếm lại từ đầu. Bộ đếm riêng theo [counterKey] (null = key của native
///   placement), giữ trong phiên app: mọi ô của cùng vị trí dùng chung.
///
/// Có [openOnClicks] thì dùng cách 1; không thì cách 2, tắt khi [clickFrom]
/// hoặc [percent] nhỏ hơn 1.
@immutable
final class CollapseOpenAdPolicy {
  const CollapseOpenAdPolicy({
    this.openOnClicks = const {},
    this.clickFrom = 0,
    this.percent = 0,
    this.percentStep = 0,
    this.counterKey,
  });

  /// Không ép mở: nút X luôn chỉ thu gọn.
  static const off = CollapseOpenAdPolicy();

  /// `open_ad_on_clicks` (version 1): các lượt bấm (đếm từ 1) mở quảng cáo.
  final Set<int> openOnClicks;

  /// `open_ad_click_from` (version 2): từ lần bấm nào (đếm từ 1) nút được mở
  /// quảng cáo.
  final int clickFrom;

  /// `open_ad_percent` (version 2): tỉ lệ mở (%) từ lần bấm [clickFrom].
  final int percent;

  /// `open_ad_percent_step` (version 2): mỗi lần trượt cộng thêm chừng này
  /// điểm %.
  final int percentStep;

  /// Khoá bộ đếm của cách 2; kịch bản ads đặt là key vị trí trong cấu hình
  /// (`banner_home`…) để mọi template của vị trí đó đếm chung.
  final String? counterKey;

  /// Mở theo danh sách lượt bấm (version 1).
  bool get usesClickList => openOnClicks.isNotEmpty;

  /// Có ép mở quảng cáo không.
  bool get isEnabled => usesClickList || (clickFrom >= 1 && percent >= 1);

  @override
  bool operator ==(Object other) =>
      other is CollapseOpenAdPolicy &&
      setEquals(other.openOnClicks, openOnClicks) &&
      other.clickFrom == clickFrom &&
      other.percent == percent &&
      other.percentStep == percentStep &&
      other.counterKey == counterKey;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(openOnClicks),
    clickFrom,
    percent,
    percentStep,
    counterKey,
  );

  @override
  String toString() => usesClickList
      ? 'CollapseOpenAdPolicy(openOnClicks: $openOnClicks)'
      : 'CollapseOpenAdPolicy(clickFrom: $clickFrom, percent: $percent, '
            'percentStep: $percentStep, counterKey: $counterKey)';
}

/// Bộ đếm lượt bấm nút thu gọn của [CollapseOpenAdPolicy].
///
/// Cách 2 (tỉ lệ) dùng [of]: một bộ đếm mỗi vị trí trong phiên app (như
/// `CollapClickCount` của base Android), đếm số lần bấm và số lần trượt từ
/// lần gần nhất mở được trang quảng cáo. Cách 1 (danh sách) dùng bộ đếm riêng
/// của từng widget.
///
/// Base tung số ngay lúc bấm. Ở đây lượt bấm mở quảng cáo phải được biết
/// trước khi ngón tay chạm (nút bỏ qua pointer để lượt bấm xuống native bên
/// dưới), nên mỗi lượt bấm được tung một lần trước, giữ tới khi lượt đó được
/// dùng hoặc bộ đếm về 0. Tỉ lệ vẫn như base.
final class CollapseOpenAdCounter {
  /// Bộ đếm riêng (cách 1: của một widget).
  CollapseOpenAdCounter();

  static final Map<String, CollapseOpenAdCounter> _byKey = {};

  /// Bộ đếm dùng chung của vị trí [key] trong phiên app (cách 2).
  static CollapseOpenAdCounter of(String key) =>
      _byKey.putIfAbsent(key, CollapseOpenAdCounter.new);

  /// Số 0..99; lượt bấm mở quảng cáo khi số này nhỏ hơn tỉ lệ.
  @visibleForTesting
  static int Function() roll = _randomRoll;

  static final _random = math.Random();
  static int _randomRoll() => _random.nextInt(100);

  /// Xoá mọi bộ đếm dùng chung và trả [roll] về ngẫu nhiên.
  @visibleForTesting
  static void resetForTest() {
    _byKey.clear();
    roll = _randomRoll;
  }

  int _clicks = 0;
  int _misses = 0;
  bool? _next;
  CollapseOpenAdPolicy? _nextPolicy;

  /// Lượt bấm nút thu gọn kế tiếp có mở trang quảng cáo không.
  bool nextTapOpensAd(CollapseOpenAdPolicy policy) {
    if (!policy.isEnabled) return false;
    if (policy.usesClickList) return policy.openOnClicks.contains(_clicks + 1);
    if (_next case final next? when _nextPolicy == policy) return next;
    _nextPolicy = policy;
    final chance = math.min(100, policy.percent + policy.percentStep * _misses);
    return _next = _clicks + 1 >= policy.clickFrom && roll() < chance;
  }

  /// Một lượt bấm nút thu gọn vừa xong: [openedAd] = lượt đó đi xuống native
  /// (mở trang quảng cáo), false = thu gọn.
  void onCollapseTap(CollapseOpenAdPolicy policy, {required bool openedAd}) {
    if (!policy.isEnabled) return;
    if (policy.usesClickList) {
      _clicks++;
    } else if (openedAd) {
      _reset();
    } else {
      // Từ lần click_from trở đi, lượt thu gọn là một lần trượt.
      _clicks++;
      if (_clicks >= policy.clickFrom) _misses++;
      _next = null;
    }
  }

  /// Native được bấm (thẻ, CTA): cách 2 đếm lại từ đầu; cách 1 chỉ đếm lượt
  /// bấm nút thu gọn nên không đổi.
  void onAdClicked(CollapseOpenAdPolicy policy) {
    if (policy.isEnabled && !policy.usesClickList) _reset();
  }

  void _reset() {
    _clicks = 0;
    _misses = 0;
    _next = null;
  }
}

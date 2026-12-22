import 'package:core_ads/src/ads/native/collapse_open_ad.dart';
import 'package:flutter_test/flutter_test.dart';

/// Version 2: cùng các ca của `CollapClickGateTest` bên base Android.
void main() {
  tearDown(CollapseOpenAdCounter.resetForTest);

  /// Bấm nút thu gọn [upTo] lần; trả về các lần bấm mở quảng cáo. [roll] là
  /// số 0..99 của mọi lần bấm: bấm mở quảng cáo khi roll < tỉ lệ.
  List<int> opening({
    required int from,
    required int percent,
    int step = 0,
    int roll = 0,
    int upTo = 9,
  }) {
    CollapseOpenAdCounter.roll = () => roll;
    final policy = CollapseOpenAdPolicy(
      clickFrom: from,
      percent: percent,
      percentStep: step,
    );
    final counter = CollapseOpenAdCounter();
    final opened = <int>[];
    for (var tap = 1; tap <= upTo; tap++) {
      final opens = counter.nextTapOpensAd(policy);
      if (opens) opened.add(tap);
      counter.onCollapseTap(policy, openedAd: opens);
    }
    return opened;
  }

  test('lần bấm trước click_from không bao giờ mở', () {
    // Mở ở lần 3 rồi đếm lại: 3, 6, 9.
    expect(opening(from: 3, percent: 100), [3, 6, 9]);
  });

  test('roll nhỏ hơn tỉ lệ thì mở', () {
    expect(opening(from: 1, percent: 50, roll: 49, upTo: 3), [1, 2, 3]);
    expect(opening(from: 1, percent: 50, roll: 50), isEmpty);
  });

  test('mỗi lần trượt cộng step tới khi mở rồi đếm lại', () {
    // Từ lần 2: 50, 55, 60, 65 % với roll = 60 → trượt 3 lần, mở ở lần 5.
    expect(opening(from: 2, percent: 50, step: 5, roll: 60, upTo: 10), [5, 10]);
  });

  test('tỉ lệ dừng ở 100', () {
    expect(opening(from: 1, percent: 1, step: 100, roll: 99, upTo: 4), [2, 4]);
  });

  test('trang quảng cáo mở bằng cách khác thì đếm lại', () {
    CollapseOpenAdCounter.roll = () => 52;
    const policy = CollapseOpenAdPolicy(
      clickFrom: 2,
      percent: 50,
      percentStep: 5,
    );
    final counter = CollapseOpenAdCounter.of('banner_home');
    expect(counter.nextTapOpensAd(policy), isFalse); // lần 1: chưa tới
    counter.onCollapseTap(policy, openedAd: false);
    expect(counter.nextTapOpensAd(policy), isFalse); // lần 2: 50 %
    counter.onCollapseTap(policy, openedAd: false);
    counter.onAdClicked(policy); // bấm thẻ / CTA
    expect(counter.nextTapOpensAd(policy), isFalse); // lại là lần 1
    counter.onCollapseTap(policy, openedAd: false);
    expect(counter.nextTapOpensAd(policy), isFalse); // lại 50 %, không 55 %
    counter.onCollapseTap(policy, openedAd: false);
    expect(counter.nextTapOpensAd(policy), isTrue); // 55 %
  });

  test('thiếu click_from hoặc percent là tắt', () {
    expect(
      const CollapseOpenAdPolicy(percent: 50, percentStep: 5).isEnabled,
      isFalse,
    );
    expect(
      const CollapseOpenAdPolicy(clickFrom: 2, percentStep: 5).isEnabled,
      isFalse,
    );
    expect(
      const CollapseOpenAdPolicy(clickFrom: 1, percent: 1).isEnabled,
      isTrue,
    );
    expect(opening(from: 0, percent: 100), isEmpty);
    expect(opening(from: 2, percent: 0, step: 50), isEmpty);
  });

  test('version 1: lượt bấm trong danh sách mở, bấm thẻ không đếm lại', () {
    CollapseOpenAdCounter.roll = () => throw StateError('version 1 không tung');
    const policy = CollapseOpenAdPolicy(openOnClicks: {2, 4});
    final counter = CollapseOpenAdCounter();
    final opened = <int>[];
    for (var tap = 1; tap <= 6; tap++) {
      if (tap == 3) counter.onAdClicked(policy);
      final opens = counter.nextTapOpensAd(policy);
      if (opens) opened.add(tap);
      counter.onCollapseTap(policy, openedAd: opens);
    }
    expect(opened, [2, 4]);
    expect(policy.isEnabled, isTrue);
  });

  test('bộ đếm dùng chung theo vị trí', () {
    expect(
      CollapseOpenAdCounter.of('banner_home'),
      same(CollapseOpenAdCounter.of('banner_home')),
    );
    expect(
      CollapseOpenAdCounter.of('banner_home'),
      isNot(same(CollapseOpenAdCounter.of('banner_setting'))),
    );
  });

  test('lượt bấm chỉ tung số một lần, giữ tới khi dùng', () {
    var rolls = 0;
    CollapseOpenAdCounter.roll = () {
      rolls++;
      return 0;
    };
    const policy = CollapseOpenAdPolicy(clickFrom: 1, percent: 50);
    final counter = CollapseOpenAdCounter.of('banner_home');
    for (var build = 0; build < 3; build++) {
      expect(counter.nextTapOpensAd(policy), isTrue);
    }
    expect(rolls, 1);
    counter.onCollapseTap(policy, openedAd: true);
    counter.nextTapOpensAd(policy);
    expect(rolls, 2);
    // Cấu hình đổi (Remote Config mới) thì tung lại theo cấu hình mới.
    counter.nextTapOpensAd(
      const CollapseOpenAdPolicy(clickFrom: 1, percent: 9),
    );
    expect(rolls, 3);
  });
}

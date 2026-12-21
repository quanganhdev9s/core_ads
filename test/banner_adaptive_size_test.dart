import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/ads/banner/anchored_adaptive_size.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Banner adaptive phải là cỡ thường như base Android, không phải bản large:
// từ google_mobile_ads 9.2.0 bản large cao gấp đôi (UPDATE_1.0.1.md mục 4).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Kênh của plugin google_mobile_ads. Các lời gọi cỡ banner chỉ mang kiểu cơ
  // bản (String, int, num) nên codec chuẩn đọc được.
  const channel = MethodChannel('plugins.flutter.io/google_mobile_ads');
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'AdSize#getAnchoredAdaptiveBannerAdSize' => 62,
            'AdSize#getLargeAnchoredAdaptiveBannerAdSize' => 124,
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('cỡ banner adaptive dùng bản thường, không dùng bản large', () async {
    final size = await anchoredAdaptiveBannerAdSize(411.0);

    expect(calls.map((call) => call.method), [
      'AdSize#getAnchoredAdaptiveBannerAdSize',
    ]);
    expect(calls.single.arguments, {'width': 411});
    expect(size?.width, 411);
    expect(size?.height, 62);
  });

  test('chiều cao ô adaptive lấy từ cùng cỡ với banner được tải', () async {
    const config = BannerAdConfig.anchoredAdaptive();

    final height = await config.googleAnchoredAdaptiveHeightForWidth(411.4);

    expect(height, 62);
    expect(calls.map((call) => call.method), [
      'AdSize#getAnchoredAdaptiveBannerAdSize',
    ]);
    expect(calls.single.arguments, {'width': 411});
  });

  test('bề ngang làm tròn xuống, như base Android', () async {
    await anchoredAdaptiveBannerAdSize(411.9);

    expect(calls.single.arguments, {'width': 411});
  });

  test('ô hẹp hơn 320dp vẫn xin banner rộng 320dp, như base Android', () async {
    await anchoredAdaptiveBannerAdSize(300.0);

    expect(calls.single.arguments, {'width': 320});
  });

  test('ô có chiều cao cố định thì không hỏi SDK', () async {
    const config = BannerAdConfig.anchoredAdaptive(height: 90);

    expect(await config.googleAnchoredAdaptiveHeightForWidth(411), 90);
    expect(calls, isEmpty);
  });
}

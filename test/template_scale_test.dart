import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/ads/native/template_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Cùng ca với `TemplateScaleTest` của base Android và
/// `android/src/test/.../TemplateScaleTest.kt`: ba bản (Dart, Kotlin, Swift)
/// phải ra cùng số.
void main() {
  const e = 0.001;

  group('TemplateScale', () {
    test('thẻ co giãn theo chiều rộng ô', () {
      expect(TemplateScale.of(360), closeTo(1, e));
      expect(TemplateScale.of(328), closeTo(328 / 360, e));
      expect(TemplateScale.of(411), closeTo(411 / 360, e));
    });

    test('máy ngang giữ cỡ như máy dọc, tablet to hơn', () {
      expect(TemplateScale.of(640, screenShortestSide: 360), closeTo(1, e));
      expect(
        TemplateScale.of(900, screenShortestSide: 600),
        closeTo(TemplateScale.maxScale, e),
      );
    });

    test('kẹp ở hai đầu', () {
      expect(TemplateScale.of(192), closeTo(TemplateScale.minScale, e));
      expect(TemplateScale.of(800), closeTo(TemplateScale.maxScale, e));
    });

    test('ô cao cố định thu nhỏ mẫu tới khi vừa', () {
      expect(
        TemplateScale.of(360, height: 72, current: 1, contentHeight: 80),
        closeTo(0.9, e),
      );
      expect(
        TemplateScale.of(312, height: 96, current: 0.8, contentHeight: 60),
        closeTo(312 / 360, e),
      );
      expect(
        TemplateScale.of(312, height: 40, current: 1, contentHeight: 120),
        closeTo(TemplateScale.minScale, e),
      );
    });

    test('mẫu Full theo chiều nhỏ hơn', () {
      expect(TemplateScale.of(360, height: 720, full: true), closeTo(1, e));
      expect(
        TemplateScale.of(732, height: 360, full: true),
        closeTo(TemplateScale.minScale, e),
      );
      expect(
        TemplateScale.of(732, height: 500, full: true),
        closeTo(500 / 640, e),
      );
    });

    test('chữ không nhỏ hơn mức sàn', () {
      expect(TemplateScale.textSize(15, 0.7), closeTo(10.5, e));
      expect(
        TemplateScale.textSize(10, 0.7),
        closeTo(TemplateScale.minTextSize, e),
      );
      expect(TemplateScale.textSize(8, 0.7), closeTo(8, e));
      expect(TemplateScale.textSize(10, 1.5), closeTo(15, e));
    });

    test('padding viền theo cạnh ngắn của thẻ', () {
      expect(TemplateScale.spacing(1, 300), closeTo(1, e));
      expect(TemplateScale.spacing(1, 240), closeTo(240 / 300, e));
      expect(
        TemplateScale.spacing(1, 84),
        closeTo(TemplateScale.minSpacing, e),
      );
      expect(TemplateScale.spacing(0.7, 600), closeTo(0.7, e));
      expect(
        TemplateScale.spacing(1, 40),
        closeTo(TemplateScale.minSpacing, e),
      );
      expect(TemplateScale.spacing(0.9, 0), closeTo(0.9, e));
    });

    test('hai tỉ lệ gần bằng nhau coi như bằng', () {
      expect(TemplateScale.same(1, 1.01), isTrue);
      expect(TemplateScale.same(1, 1.1), isFalse);
    });

    test('phần không co (media ở mức sàn) không tính vào phần thu nhỏ', () {
      expect(
        TemplateScale.of(
          192,
          height: 204,
          current: 0.7,
          contentHeight: 238,
          fixed: 120,
          minScale: 0.45,
        ),
        closeTo(0.7 * 84 / 118, e),
      );
    });

    test('còn tràn một chút thì vẫn nhỏ đi một bước', () {
      expect(
        TemplateScale.of(
          360,
          height: 204,
          current: 0.6,
          contentHeight: 205,
          minScale: 0.45,
        ),
        closeTo(0.6 * 0.97, e),
      );
    });

    test('gần kín ô thì giữ tỉ lệ, còn trống nhiều mới to lại', () {
      expect(
        TemplateScale.of(
          360,
          height: 204,
          current: 0.6,
          contentHeight: 200,
          minScale: 0.45,
        ),
        closeTo(0.6, e),
      );
      expect(
        TemplateScale.of(
          192,
          height: 300,
          current: 0.45,
          contentHeight: 200,
          minScale: 0.45,
        ),
        closeTo(192 / 360, e),
      );
    });

    test('không nhỏ hơn minScale', () {
      expect(
        TemplateScale.of(
          192,
          height: 100,
          current: 0.6,
          contentHeight: 300,
          minScale: 0.45,
        ),
        closeTo(0.45, e),
      );
    });
  });

  group('chiều cao ô native', () {
    const phone = Size(360, 760);

    test('mẫu cao cố định nhân theo chiều rộng ô', () {
      final small = NativeAdTemplate.forFactory('Small1');
      // Không biết chiều rộng ô: giữ chiều cao thiết kế.
      expect(
        small.heightForScreen(
          phone.height,
          screenWidth: phone.width,
          platform: TargetPlatform.android,
        ),
        136,
      );
      // Ô 300 trên máy 360: 136 × 300 / 360, làm tròn lên.
      expect(
        small.heightForScreen(
          phone.height,
          screenWidth: phone.width,
          slotWidth: 300,
          platform: TargetPlatform.android,
        ),
        114,
      );
      // Tablet: kẹp 1,5.
      expect(
        small.heightForScreen(
          1280,
          screenWidth: 800,
          slotWidth: 768,
          platform: TargetPlatform.android,
        ),
        204,
      );
      // Máy ngang: dải rộng 760 nhưng cạnh ngắn 360 nên giữ cỡ.
      expect(
        small.heightForScreen(
          360,
          screenWidth: 760,
          slotWidth: 760,
          platform: TargetPlatform.android,
        ),
        136,
      );
    });

    test('iOS: ô hẹp vẫn đủ chỗ cho ảnh vuông 120 của Small2 / Small3 / '
        'Card1', () {
      const iphone = Size(402, 874);
      double? height(
        String factory,
        double slotWidth, {
        Size screen = iphone,
      }) => NativeAdTemplate.forFactory(factory).heightForScreen(
        screen.height,
        screenWidth: screen.width,
        slotWidth: slotWidth,
        platform: TargetPlatform.iOS,
      );
      // Ô 346 trên iPhone 17 Pro (tỉ lệ ~0,961): ảnh giữ 120, phần còn lại
      // nhân tỉ lệ. Small2: lề trên 16 chừa góc AdChoices cũng giữ nguyên
      // (16 + 120 + 10 × 0,961 = 145,6). Trước đây 146 × 0,961 → 141, ảnh
      // chỉ còn ~115 và AdMob báo "MediaView is too small for video".
      expect(height('Small2', 346), 146);
      expect(height('Small3', 346), 145);
      expect(height('Card1', 346), 236);
      // Ô 300 (tỉ lệ 0,833) và ô hẹp hết mức (tỉ lệ 0,7).
      expect(height('Small2', 300), 145);
      expect(height('Small3', 300), 142);
      expect(height('Small2', 252), 143);
      expect(height('Small3', 252), 139);
      expect(height('Card1', 252), 204);
      // Tỉ lệ ≥ 1: cả mẫu (kể cả ảnh) to theo tỉ lệ như trước.
      expect(height('Small2', 360), 146);
      const tablet = Size(800, 1280);
      expect(height('Small2', 768, screen: tablet), 219);
      expect(height('Card1', 768, screen: tablet), 360);
      // Android: Small không có media, giữ công thức cũ (136 × 300 / 360).
      expect(
        NativeAdTemplate.forFactory('Small1').heightForScreen(
          iphone.height,
          screenWidth: iphone.width,
          slotWidth: 300,
          platform: TargetPlatform.android,
        ),
        114,
      );
      // Mẫu iOS không có ảnh vuông: không đổi (138 × 300 / 360, làm tròn lên).
      expect(height('Small1', 300), 115);
    });

    test('mẫu có media co giãn giữ media 120 khi còn chỗ', () {
      final big = NativeAdTemplate.forFactory('Big1');
      // Không giới hạn: 36% màn (273,6), cao hơn phần cố định + 120.
      expect(
        big.slotHeight(
          screen: phone,
          slotWidth: 360,
          platform: TargetPlatform.android,
        ),
        closeTo(760 * 0.36, e),
      );
      // Máy ngang không giới hạn: 36% của 360 thấp hơn 144 + 120.
      expect(
        big.slotHeight(
          screen: const Size(760, 360),
          slotWidth: 760,
          platform: TargetPlatform.android,
        ),
        264,
      );
    });

    test('chỗ trống ít thì thấp xuống tới mức mẫu thu nhỏ hết cỡ', () {
      final big = NativeAdTemplate.forFactory('Big1');
      final floor = big.fitMinHeight(platform: TargetPlatform.android)!;
      // 144 × 0,7 + 8 + 40.
      expect(floor, 149);
      expect(
        big.slotHeight(
          screen: phone,
          slotWidth: 360,
          maxHeight: 200,
          platform: TargetPlatform.android,
        ),
        200,
      );
      expect(
        big.slotHeight(
          screen: phone,
          slotWidth: 360,
          maxHeight: 100,
          platform: TargetPlatform.android,
        ),
        floor,
      );
    });

    test('media_height_dp của style: ô thu lại vừa phần cố định + media', () {
      final big = NativeAdTemplate.forFactory('Big1');
      // 144 + 120 thấp hơn 36% màn (273,6): ô thu lại, không chừa khoảng trống.
      expect(
        big.slotHeight(
          screen: phone,
          slotWidth: 360,
          platform: TargetPlatform.android,
          mediaHeight: 120,
        ),
        264,
      );
      // Media 400 cao hơn chỗ: ô giữ 36% màn, media co (không vượt trần).
      expect(
        big.slotHeight(
          screen: phone,
          slotWidth: 360,
          platform: TargetPlatform.android,
          mediaHeight: 400,
        ),
        closeTo(760 * 0.36, e),
      );
      // iOS theo phần cố định của mẫu Swift (Big1: 138).
      expect(
        big.slotHeight(
          screen: phone,
          slotWidth: 360,
          platform: TargetPlatform.iOS,
          mediaHeight: 160,
        ),
        298,
      );
      // Big2 Android: phần cố định 104.
      expect(
        NativeAdTemplate.forFactory('Big2').slotHeight(
          screen: phone,
          slotWidth: 360,
          platform: TargetPlatform.android,
          mediaHeight: 140,
        ),
        244,
      );
    });

    test(
      'media_height_dp ở ô hẹp: phần cố định thu nhỏ, media không dưới 120',
      () {
        final big = NativeAdTemplate.forFactory('Big1');
        final scale = TemplateScale.of(300, screenShortestSide: phone.width);
        // Media 120 × tỉ lệ < 120: giữ 120 (AdMob không phân phát ad video vào
        // MediaView nhỏ hơn 120), chỉ phần cố định nhỏ đi.
        expect(
          big.slotHeight(
            screen: phone,
            slotWidth: 300,
            platform: TargetPlatform.android,
            mediaHeight: 120,
          ),
          (144 * scale + 120).ceilToDouble(),
        );
        // Media 160 × tỉ lệ (133) vẫn trên 120: nhân theo tỉ lệ.
        expect(
          big.slotHeight(
            screen: phone,
            slotWidth: 300,
            platform: TargetPlatform.android,
            mediaHeight: 160,
          ),
          ((144 + 160) * scale).ceilToDouble(),
        );
      },
    );

    test('media_height_dp không đổi chiều cao app tự đặt', () {
      expect(
        NativeAdTemplate.forFactory('Big1').slotHeight(
          screen: phone,
          slotWidth: 360,
          preferred: 320,
          platform: TargetPlatform.android,
          mediaHeight: 120,
        ),
        320,
      );
    });

    test('media_height_dp không áp cho mẫu không có media co giãn', () {
      expect(
        NativeAdTemplate.forFactory('Small1').slotHeight(
          screen: phone,
          slotWidth: 360,
          platform: TargetPlatform.android,
          mediaHeight: 120,
        ),
        136,
      );
    });

    test('mẫu cao cố định không bị bớt theo chỗ trống', () {
      expect(
        NativeAdTemplate.forFactory('Small1').slotHeight(
          screen: phone,
          slotWidth: 360,
          maxHeight: 80,
          platform: TargetPlatform.android,
        ),
        136,
      );
    });

    test('Full không có chiều cao ô', () {
      expect(
        NativeAdTemplate.forFactory(
          'Full1',
        ).slotHeight(screen: phone, slotWidth: 360),
        isNull,
      );
    });
  });
}

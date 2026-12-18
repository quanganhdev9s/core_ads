// ignore_for_file: deprecated_member_use_from_same_package, deprecated_member_use

import 'package:core_ads/core_ads.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

// Tuổi chỉ gửi qua `ageRestrictedTreatment`; 2 cờ cũ quy đổi theo bảng của
// Google (https://developers.google.com/admob/flutter/targeting): true là
// child, false là unspecified; đặt lệch nhau thì lấy mức chặt nhất.
void main() {
  group('AdsRequestConfig.resolvedAgeRestrictedTreatment', () {
    test('không đặt gì thì không gửi', () {
      expect(const AdsRequestConfig().resolvedAgeRestrictedTreatment, isNull);
    });

    test('giữ nguyên giá trị mới', () {
      for (final treatment in AdsAgeRestrictedTreatment.values) {
        expect(
          AdsRequestConfig(
            ageRestrictedTreatment: treatment,
          ).resolvedAgeRestrictedTreatment,
          treatment,
        );
      }
    });

    test('cờ child-directed cũ: true là child, false là unspecified', () {
      expect(
        const AdsRequestConfig(
          tagForChildDirectedTreatment: true,
        ).resolvedAgeRestrictedTreatment,
        AdsAgeRestrictedTreatment.child,
      );
      expect(
        const AdsRequestConfig(
          tagForChildDirectedTreatment: false,
        ).resolvedAgeRestrictedTreatment,
        AdsAgeRestrictedTreatment.unspecified,
      );
    });

    test('cờ under-age cũ: true là child (không phải teen)', () {
      expect(
        const AdsRequestConfig(
          tagForUnderAgeOfConsent: true,
        ).resolvedAgeRestrictedTreatment,
        AdsAgeRestrictedTreatment.child,
      );
      expect(
        const AdsRequestConfig(
          tagForUnderAgeOfConsent: false,
        ).resolvedAgeRestrictedTreatment,
        AdsAgeRestrictedTreatment.unspecified,
      );
    });

    test('đặt lệch nhau thì lấy mức chặt nhất', () {
      expect(
        const AdsRequestConfig(
          ageRestrictedTreatment: AdsAgeRestrictedTreatment.teen,
          tagForUnderAgeOfConsent: true,
        ).resolvedAgeRestrictedTreatment,
        AdsAgeRestrictedTreatment.child,
      );
      expect(
        const AdsRequestConfig(
          ageRestrictedTreatment: AdsAgeRestrictedTreatment.teen,
          tagForChildDirectedTreatment: false,
        ).resolvedAgeRestrictedTreatment,
        AdsAgeRestrictedTreatment.teen,
      );
      expect(
        const AdsRequestConfig(
          tagForChildDirectedTreatment: false,
          tagForUnderAgeOfConsent: true,
        ).resolvedAgeRestrictedTreatment,
        AdsAgeRestrictedTreatment.child,
      );
    });
  });

  group('GoogleAdsService.requestConfigurationFor', () {
    test('chỉ gửi ageRestrictedTreatment, không gửi 2 cờ cũ', () {
      final request = GoogleAdsService.requestConfigurationFor(
        const AdsRequestConfig(
          tagForChildDirectedTreatment: true,
          tagForUnderAgeOfConsent: false,
        ),
      );

      expect(request.ageRestrictedTreatment, AgeRestrictedTreatment.child);
      expect(request.tagForChildDirectedTreatment, isNull);
      expect(request.tagForUnderAgeOfConsent, isNull);
    });

    test('đổi đúng từng giá trị sang enum của plugin', () {
      const expected = {
        AdsAgeRestrictedTreatment.unspecified:
            AgeRestrictedTreatment.unspecified,
        AdsAgeRestrictedTreatment.teen: AgeRestrictedTreatment.teen,
        AdsAgeRestrictedTreatment.child: AgeRestrictedTreatment.child,
      };
      for (final MapEntry(:key, :value) in expected.entries) {
        expect(
          GoogleAdsService.requestConfigurationFor(
            AdsRequestConfig(ageRestrictedTreatment: key),
          ).ageRestrictedTreatment,
          value,
        );
      }
    });

    test('không đặt tuổi thì để trống; các mục khác giữ nguyên', () {
      final request = GoogleAdsService.requestConfigurationFor(
        const AdsRequestConfig(
          testDeviceIds: ['device-a'],
          maxAdContentRating: AdsMaxAdContentRating.pg,
        ),
      );

      expect(request.ageRestrictedTreatment, isNull);
      expect(request.testDeviceIds, ['device-a']);
      expect(request.maxAdContentRating, MaxAdContentRating.pg);
    });
  });
}

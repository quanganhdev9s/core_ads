import 'dart:async';

import 'package:core_ads/core_ads.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Đọc referrer giả: đếm số lần đọc, trả [result] (null = nền tảng không có).
class _Referrer {
  _Referrer(this.result);

  InstallReferrerResult? result;
  Completer<InstallReferrerResult?>? pending;
  int reads = 0;

  Future<InstallReferrerResult?> call() {
    reads++;
    return pending?.future ?? Future.value(result);
  }
}

InstallReferrerResult _ok(String referrer) =>
    (status: InstallReferrerStatus.ok, referrer: referrer);

const _organicReferrer = 'utm_source=google-play&utm_medium=organic';

void main() {
  group('InstallReferrerSource', () {
    test('Google Ads and Adjust tracker parameters mean a paid install', () {
      for (final referrer in [
        'gclid=Cj0KCQ&utm_source=google',
        'utm_source=google&gbraid=0AAAA',
        'wbraid=CkE',
        'adjust_reftag=cAbC123&utm_source=mintegral',
        'utm_source=unity&adjust_tracker=abc12',
        'GCLID=Cj0K',
        'gclid%3DCj0KCQ%26utm_source%3Dgoogle',
        '?gclid=Cj0K',
      ]) {
        expect(
          InstallReferrerSource.isPaid(referrer),
          isTrue,
          reason: referrer,
        );
      }
      expect(InstallReferrerSource.source('gclid=1'), 'google_ads');
      expect(InstallReferrerSource.source('adjust_reftag=1'), 'adjust_tracker');
    });

    test('organic, empty values and missing referrers are not paid', () {
      for (final referrer in [
        null,
        '',
        '   ',
        _organicReferrer,
        'gclid=&utm_source=google',
        'adjust_reftag=',
        'gclid',
        'utm_campaign=gclid',
      ]) {
        expect(
          InstallReferrerSource.isPaid(referrer),
          isFalse,
          reason: '$referrer',
        );
      }
      expect(InstallReferrerSource.source(_organicReferrer), 'none');
    });
  });

  group('AdAudience', () {
    test('Adjust attribution: organic and untrusted are not marketing', () {
      final audience = AdAudience(adjustEnabled: true);
      addTearDown(audience.dispose);
      expect(audience.isMarketingUser, isNull);

      audience.onAdjustAttribution('Organic');
      expect(audience.isMarketingUser, isFalse);
      audience.onAdjustAttribution('Google Organic Search');
      expect(audience.isMarketingUser, isFalse);
      audience.onAdjustAttribution('Untrusted Devices');
      expect(audience.isMarketingUser, isFalse);
      audience.onAdjustAttribution('Facebook Installs');
      expect(audience.isMarketingUser, isTrue);
      // Rỗng: bỏ qua, giữ kết quả cũ.
      audience.onAdjustAttribution('  ');
      audience.onAdjustAttribution(null);
      expect(audience.isMarketingUser, isTrue);
    });

    test('a paid referrer wins over an organic attribution', () async {
      final audience = AdAudience(
        adjustEnabled: true,
        readInstallReferrer: _Referrer(_ok('gclid=Cj0K')).call,
      );
      addTearDown(audience.dispose);
      await audience.start();
      audience.onAdjustAttribution('Organic');
      expect(audience.isMarketingUser, isTrue);
    });

    test('referrer results: ok and not supported are saved, errors are '
        'read again next launch', () async {
      final ok = _Referrer(_ok('adjust_reftag=abc'));
      final first = AdAudience(readInstallReferrer: ok.call);
      await first.start();
      first.dispose();
      expect(first.isMarketingUser, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AdAudience.paidReferrerKey), isTrue);

      // Lần mở sau: dùng kết quả đã lưu, không đọc lại.
      final next = _Referrer(_ok(_organicReferrer));
      final second = AdAudience(readInstallReferrer: next.call);
      await second.start();
      second.dispose();
      expect(next.reads, 0);
      expect(second.isMarketingUser, isTrue);

      SharedPreferences.setMockInitialValues({});
      final failing = _Referrer((
        status: InstallReferrerStatus.error,
        referrer: null,
      ));
      final third = AdAudience(readInstallReferrer: failing.call);
      await third.start();
      third.dispose();
      expect(third.isMarketingUser, isNull);
      expect(
        (await SharedPreferences.getInstance()).getBool(
          AdAudience.paidReferrerKey,
        ),
        isNull,
      );

      final unsupported = AdAudience(
        readInstallReferrer: _Referrer((
          status: InstallReferrerStatus.notSupported,
          referrer: null,
        )).call,
      );
      await unsupported.start();
      unsupported.dispose();
      expect(
        (await SharedPreferences.getInstance()).getBool(
          AdAudience.paidReferrerKey,
        ),
        isFalse,
      );
    });

    test('attribution and the test device result are saved for the next '
        'launch', () async {
      final first = AdAudience(adjustEnabled: true);
      await first.start();
      first
        ..onAdjustAttribution('Mintegral')
        ..onCheckNativeHeadline('Test Ad : Google Ads');
      await pumpEventQueue();
      first.dispose();

      final second = AdAudience(adjustEnabled: true);
      addTearDown(second.dispose);
      await second.start();
      expect(second.isMarketingUser, isTrue);
      expect(second.isTestAdDevice, isTrue);
      expect(second.isAttributionSettled, isTrue);
    });

    test('a result received before the saved values are read wins', () async {
      SharedPreferences.setMockInitialValues({
        AdAudience.marketingUserKey: false,
        AdAudience.testAdDeviceKey: true,
      });
      final audience = AdAudience(adjustEnabled: true);
      addTearDown(audience.dispose);
      audience
        ..onAdjustAttribution('Facebook Installs')
        ..onCheckNativeHeadline('Real ad headline');
      await audience.start();
      expect(audience.isMarketingUser, isTrue);
      expect(audience.isTestAdDevice, isFalse);
      await pumpEventQueue();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AdAudience.marketingUserKey), isTrue);
      expect(prefs.getBool(AdAudience.testAdDeviceKey), isFalse);
    });

    test('native_check headline: Test Ad means a test device', () {
      final audience = AdAudience();
      addTearDown(audience.dispose);
      audience.onCheckNativeHeadline('Test Ad : Google Ads');
      expect(audience.isTestAdDevice, isTrue);
      audience.onCheckNativeHeadline('Buy shoes today');
      expect(audience.isTestAdDevice, isFalse);
      audience.onCheckNativeHeadline('  test ad lower case');
      expect(audience.isTestAdDevice, isTrue);
      // Rỗng: giữ kết quả cũ.
      audience
        ..onCheckNativeHeadline('')
        ..onCheckNativeHeadline(null);
      expect(audience.isTestAdDevice, isTrue);
      expect(AdAudience.isTestAdHeadline('A Test Ad'), isFalse);
    });

    test('iOS sample ads say "Test mode": a test device on iOS only', () {
      const ios = TargetPlatform.iOS;
      const android = TargetPlatform.android;
      expect(
        AdAudience.isTestAdHeadline('Test mode: Flood–It!', platform: ios),
        isTrue,
      );
      expect(
        AdAudience.isTestAdHeadline('  test MODE: x', platform: ios),
        isTrue,
      );
      expect(
        AdAudience.isTestAdHeadline('Test Ad: Google Ads', platform: ios),
        isTrue,
      );
      expect(
        AdAudience.isTestAdHeadline('Test mode: Flood–It!', platform: android),
        isFalse,
      );
      expect(
        AdAudience.isTestAdHeadline('Testing modes', platform: ios),
        isFalse,
      );

      debugDefaultTargetPlatformOverride = ios;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final audience = AdAudience();
      addTearDown(audience.dispose);
      audience.onCheckNativeHeadline('Test mode: Flood–It!');
      expect(audience.isTestAdDevice, isTrue);
    });

    test('listeners hear only real changes', () async {
      final audience = AdAudience(adjustEnabled: true);
      addTearDown(audience.dispose);
      await audience.start();
      var calls = 0;
      audience.addListener(() => calls++);
      audience.onAdjustAttribution('Facebook Installs');
      audience.onAdjustAttribution('Google Ads ACI');
      expect(calls, 1);
      audience.onCheckNativeHeadline('Test Ad');
      audience.onCheckNativeHeadline('Test Ad again');
      expect(calls, 2);
    });

    group('awaitAudience', () {
      test('waits for the referrer, then for attribution when needed', () {
        fakeAsync((async) {
          final referrer = _Referrer(_ok(_organicReferrer))
            ..pending = Completer();
          final audience = AdAudience(
            adjustEnabled: true,
            readInstallReferrer: referrer.call,
            now: () => async.getClock(DateTime(2026)).now(),
          );
          Duration? waited;
          audience
              .awaitAudience(needsAttribution: true)
              .then((value) => waited = value);
          async.elapse(const Duration(milliseconds: 300));
          expect(waited, isNull);
          referrer.pending!.complete(_ok(_organicReferrer));
          async.elapse(const Duration(milliseconds: 200));
          // Referrer không cho thấy quảng cáo: chờ tiếp attribution.
          expect(waited, isNull);
          audience.onAdjustAttribution('Facebook Installs');
          async.flushMicrotasks();
          expect(waited, const Duration(milliseconds: 500));
          expect(audience.isMarketingUser, isTrue);
          audience.dispose();
        });
      });

      test('does not wait for attribution when the profile does not need '
          'it, the referrer is paid, or the app has no Adjust', () {
        fakeAsync((async) {
          Duration? run(AdAudience audience, {required bool needs}) {
            Duration? waited;
            audience
                .awaitAudience(needsAttribution: needs)
                .then((value) => waited = value);
            async.flushMicrotasks();
            audience.dispose();
            return waited;
          }

          DateTime now() => async.getClock(DateTime(2026)).now();
          final organic = _Referrer(_ok(_organicReferrer)).call;
          expect(
            run(
              AdAudience(
                adjustEnabled: true,
                readInstallReferrer: organic,
                now: now,
              ),
              needs: false,
            ),
            Duration.zero,
          );
          SharedPreferences.setMockInitialValues({});
          expect(
            run(
              AdAudience(
                adjustEnabled: true,
                readInstallReferrer: _Referrer(_ok('gclid=1')).call,
                now: now,
              ),
              needs: true,
            ),
            Duration.zero,
          );
          SharedPreferences.setMockInitialValues({});
          expect(
            run(
              AdAudience(readInstallReferrer: organic, now: now),
              needs: true,
            ),
            Duration.zero,
          );
        });
      });

      test('gives up after the timeout', () {
        fakeAsync((async) {
          final audience = AdAudience(
            adjustEnabled: true,
            readInstallReferrer: _Referrer(_ok(_organicReferrer)).call,
            now: () => async.getClock(DateTime(2026)).now(),
          );
          Duration? waited;
          audience
              .awaitAudience(needsAttribution: true)
              .then((value) => waited = value);
          async.elapse(const Duration(milliseconds: 1999));
          expect(waited, isNull);
          async.elapse(const Duration(milliseconds: 1));
          expect(waited, AdAudience.defaultWait);
          expect(audience.isMarketingUser, isNull);
          audience.dispose();
        });
      });

      test('saved results mean no wait on later launches', () {
        fakeAsync((async) {
          SharedPreferences.setMockInitialValues({
            AdAudience.paidReferrerKey: false,
            AdAudience.marketingUserKey: false,
          });
          final referrer = _Referrer(null)..pending = Completer();
          final audience = AdAudience(
            adjustEnabled: true,
            readInstallReferrer: referrer.call,
            now: () => async.getClock(DateTime(2026)).now(),
          );
          Duration? waited;
          audience
              .awaitAudience(needsAttribution: true)
              .then((value) => waited = value);
          async.flushMicrotasks();
          expect(waited, Duration.zero);
          expect(referrer.reads, 0);
          expect(audience.isMarketingUser, isFalse);
          audience.dispose();
        });
      });
    });
  });
}

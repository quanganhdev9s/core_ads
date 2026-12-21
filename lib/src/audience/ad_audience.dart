import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/logging/ads_logger.dart';
import 'install_referrer_source.dart';

/// Kết quả một lần đọc Play Install Referrer.
enum InstallReferrerStatus {
  /// Đọc được chuỗi referrer.
  ok,

  /// Máy không có Google Play (`FEATURE_NOT_SUPPORTED`): lưu như không phải
  /// quảng cáo, không đọc lại.
  notSupported,

  /// Lỗi / dịch vụ Play bận / mất kết nối: không lưu, lần mở sau đọc lại.
  error,
}

/// Kết quả đọc Install Referrer: [status] và chuỗi [referrer] khi `ok`.
typedef InstallReferrerResult = ({
  InstallReferrerStatus status,
  String? referrer,
});

/// Đọc Install Referrer một lần. Trả null khi nền tảng không có (iOS).
typedef InstallReferrerReader = Future<InstallReferrerResult?> Function();

/// Hai phép kiểm tra user mà `ads_profile` cần, như `AdAudience` của base
/// Android. Kết quả lưu bằng `shared_preferences` nên lần mở app sau dùng
/// luôn, không phải chờ kiểm tra lại:
///
/// - [isMarketingUser] (`ads_profile = 2`): user đến từ quảng cáo. Play Install
///   Referrer cho thấy click quảng cáo (xem [InstallReferrerSource]) **hoặc**
///   attribution của Adjust không phải organic. Lần mở đầu Splash chờ
///   referrer, rồi (nếu referrer không cho thấy quảng cáo) chờ attribution,
///   xem [awaitAudience].
/// - [isTestAdDevice] (`ads_profile = 3`): máy nhận quảng cáo mẫu của Google,
///   tức native của placement `native_check` (không bidding) có headline
///   "Test Ad", xem [onCheckNativeHeadline]. Native của placement khác có
///   bidding, bên khác thắng thầu thì headline không có "Test Ad", nên không
///   dùng để check.
///
/// Giá trị `null` = chưa có kết quả.
final class AdAudience extends ChangeNotifier {
  /// [adjustEnabled]: app có dùng Adjust và chuyển attribution vào
  /// [onAdjustAttribution]. `false` thì attribution không bao giờ về, nên coi
  /// như đã có để Splash không chờ tới hết giờ; nguồn user chỉ còn theo
  /// Install Referrer.
  AdAudience({
    this.adjustEnabled = false,
    InstallReferrerReader? readInstallReferrer,
    Future<SharedPreferences> Function()? preferences,
    DateTime Function()? now,
  }) : _readInstallReferrer = readInstallReferrer ?? readPlayInstallReferrer,
       _preferences = preferences ?? SharedPreferences.getInstance,
       _now = now ?? DateTime.now;

  /// Key lưu kết quả Install Referrer.
  static const paidReferrerKey = 'core_ads.is_paid_referrer';

  /// Key lưu kết quả attribution Adjust.
  static const marketingUserKey = 'core_ads.is_marketing_user';

  /// Key lưu kết quả `native_check`.
  static const testAdDeviceKey = 'core_ads.is_test_ad_device';

  /// Splash chờ nguồn user tối đa từng này ở lần mở đầu
  /// (`AUDIENCE_WAIT_MS` của base Android).
  static const defaultWait = Duration(seconds: 2);

  /// App có dùng Adjust hay không, xem [AdAudience.new].
  final bool adjustEnabled;

  /// In log quá trình kiểm tra (`[App Ads] audience: …`). Mặc định chỉ ở bản
  /// debug, như log `AdsInit` của base Android.
  static bool debugLogs = kDebugMode;

  /// Log quá trình kiểm tra, theo [debugLogs].
  AdsLogger get logger => AdsLogger(enabled: debugLogs);

  final InstallReferrerReader _readInstallReferrer;
  final Future<SharedPreferences> Function() _preferences;
  final DateTime Function() _now;

  SharedPreferences? _prefs;
  Future<void>? _starting;
  bool _disposed = false;

  bool? _paidReferrer;
  bool? _marketingUser;
  bool? _testAdDevice;

  // Kết quả đã nhận trong lần mở này (vd attribution về trước khi đọc xong
  // bản lưu) thắng giá trị đã lưu.
  bool _marketingReceived = false;
  bool _testReceived = false;

  final Completer<void> _storedReady = Completer<void>();
  final Completer<void> _referrerReady = Completer<void>();
  final Completer<void> _attributionReady = Completer<void>();

  /// Referrer cho thấy click quảng cáo thì `true`; còn lại theo Adjust
  /// (`true` / `false` / `null` = chưa có attribution).
  bool? get isMarketingUser => _paidReferrer == true ? true : _marketingUser;

  /// Máy nhận quảng cáo mẫu của Google; `null` = chưa check lần nào.
  bool? get isTestAdDevice => _testAdDevice;

  /// Đã đọc xong bản lưu và Install Referrer.
  bool get isReferrerReady => _referrerReady.isCompleted;

  /// Không còn chờ attribution (đã về, đã lưu, hoặc không có Adjust).
  bool get isAttributionSettled => _attributionReady.isCompleted;

  /// Đọc bản lưu rồi đọc Install Referrer (một lần cho mỗi đối tượng). Gọi
  /// nhiều lần trả cùng một Future.
  Future<void> start() => _starting ??= _start();

  /// Xong khi đã đọc kết quả lưu từ lần mở trước (chỉ SharedPreferences,
  /// không chờ Install Referrer). Gọi [start] nếu chưa gọi.
  Future<void> loadStored() {
    unawaited(start());
    return _storedReady.future;
  }

  Future<void> _start() async {
    try {
      _prefs = await _preferences();
    } catch (error) {
      logger.log('audience: cannot open shared_preferences: $error');
    }
    if (_disposed) {
      _complete(_storedReady);
      return;
    }
    final before = _snapshot();
    final prefs = _prefs;
    if (prefs != null) {
      _paidReferrer = _readBool(prefs, paidReferrerKey);
      if (_marketingReceived) {
        _write(marketingUserKey, _marketingUser);
      } else {
        _marketingUser = _readBool(prefs, marketingUserKey);
      }
      if (_testReceived) {
        _write(testAdDeviceKey, _testAdDevice);
      } else {
        _testAdDevice = _readBool(prefs, testAdDeviceKey);
      }
    }
    if (_marketingUser != null || !adjustEnabled) {
      _complete(_attributionReady);
    }
    _notifyIfChanged(before);
    _complete(_storedReady);
    await _readReferrerOnce();
  }

  /// Chờ biết nguồn user trước khi Splash chọn bộ quảng cáo, tối đa [timeout]
  /// cho cả hai bước; trả thời gian đã chờ (lần mở sau đã có kết quả lưu nên
  /// gần như 0):
  /// 1. Play Install Referrer (đọc trên máy, thường dưới 500 ms).
  /// 2. Nếu referrer không cho thấy quảng cáo và chưa có attribution: chờ
  ///    attribution, chỉ khi [needsAttribution] (`ads_profile = 2`, hoặc chưa
  ///    có cấu hình).
  Future<Duration> awaitAudience({
    Duration timeout = defaultWait,
    required bool needsAttribution,
  }) async {
    final start = _now();
    final starting = this.start();
    Future<void> wait() async {
      await starting;
      if (isMarketingUser == null && needsAttribution) {
        await _attributionReady.future;
      }
    }

    try {
      await wait().timeout(timeout);
    } on TimeoutException {
      // Hết giờ: chọn bộ theo những gì đã biết.
    }
    final waited = _now().difference(start);
    logger.log(
      'audience: waited ${waited.inMilliseconds}ms → marketing = '
      '$isMarketingUser (referrer $_paidReferrer, adjust $_marketingUser), '
      'test device = $_testAdDevice',
    );
    return waited;
  }

  /// Attribution từ Adjust (lần đầu về trễ vài giây sau khi cài). [network]
  /// rỗng thì bỏ qua; chứa "organic" (không phân biệt hoa thường) hoặc là
  /// "Untrusted Devices" thì không phải marketing; còn lại là marketing.
  void onAdjustAttribution(String? network) {
    final value = network?.trim() ?? '';
    if (value.isEmpty || _disposed) return;
    final lower = value.toLowerCase();
    final marketing =
        !lower.contains('organic') && lower != _untrustedNetwork.toLowerCase();
    final before = _snapshot();
    _marketingUser = marketing;
    _marketingReceived = true;
    _write(marketingUserKey, marketing);
    if (!_attributionReady.isCompleted) {
      logger.log(
        'audience: adjust attribution "$value" → marketing = $marketing',
      );
      _complete(_attributionReady);
    }
    _notifyIfChanged(before);
  }

  /// Native của `native_check` tải xong: Google trả quảng cáo mẫu thì headline
  /// bắt đầu bằng "Test Ad" (iOS: cả "Test mode", xem [isTestAdHeadline]).
  /// Headline rỗng thì giữ kết quả cũ.
  void onCheckNativeHeadline(String? headline) {
    if (headline == null || headline.trim().isEmpty || _disposed) return;
    final isTest = isTestAdHeadline(headline);
    logger.log('audience: native_check headline "$headline" → test = $isTest');
    final before = _snapshot();
    _testAdDevice = isTest;
    _testReceived = true;
    _write(testAdDeviceKey, isTest);
    _notifyIfChanged(before);
  }

  /// Headline của quảng cáo mẫu (bỏ khoảng trắng đầu, không phân biệt hoa
  /// thường): bắt đầu bằng "Test Ad" như base Android. Trên iOS SDK gắn nhãn
  /// quảng cáo mẫu là "Test mode: …" nên nhận thêm "Test mode". [platform]
  /// mặc định là nền tảng đang chạy.
  static bool isTestAdHeadline(String headline, {TargetPlatform? platform}) {
    final text = headline.trimLeft().toLowerCase();
    if (text.startsWith(_testAdPrefix.toLowerCase())) return true;
    return (platform ?? defaultTargetPlatform) == TargetPlatform.iOS &&
        text.startsWith(_iosTestAdPrefix.toLowerCase());
  }

  /// Đọc Play Install Referrer một lần (có kết quả thì lưu, không đọc lại).
  Future<void> _readReferrerOnce() async {
    if (_paidReferrer != null) {
      _complete(_referrerReady);
      return;
    }
    InstallReferrerResult? result;
    try {
      result = await _readInstallReferrer();
    } catch (error) {
      result = (status: InstallReferrerStatus.error, referrer: null);
      logger.log('audience: install referrer error $error');
    }
    if (_disposed) return;
    final before = _snapshot();
    switch (result?.status) {
      case null:
        // Nền tảng không có Install Referrer.
        break;
      case InstallReferrerStatus.ok:
        final referrer = result!.referrer;
        final paid = InstallReferrerSource.isPaid(referrer);
        logger.log(
          'audience: install referrer "$referrer" → '
          '${InstallReferrerSource.source(referrer)}',
        );
        _paidReferrer = paid;
        _write(paidReferrerKey, paid);
      case InstallReferrerStatus.notSupported:
        _paidReferrer = false;
        _write(paidReferrerKey, false);
      case InstallReferrerStatus.error:
        logger.log('audience: install referrer unavailable, read next launch');
    }
    _complete(_referrerReady);
    _notifyIfChanged(before);
  }

  (bool?, bool?) _snapshot() => (isMarketingUser, isTestAdDevice);

  void _notifyIfChanged((bool?, bool?) before) {
    if (!_disposed && before != _snapshot()) notifyListeners();
  }

  static bool? _readBool(SharedPreferences prefs, String key) {
    final value = prefs.get(key);
    return value is bool ? value : null;
  }

  void _write(String key, bool? value) {
    final prefs = _prefs;
    if (prefs == null) return;
    final Future<bool> writing = value == null
        ? prefs.remove(key)
        : prefs.setBool(key, value);
    unawaited(
      writing.then<void>(
        (_) {},
        onError: (Object error) =>
            logger.log('audience: cannot save $key: $error'),
      ),
    );
  }

  static void _complete(Completer<void> completer) {
    if (!completer.isCompleted) completer.complete();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  static const _untrustedNetwork = 'Untrusted Devices';
  static const _testAdPrefix = 'Test Ad';
  static const _iosTestAdPrefix = 'Test mode';
}

const _installReferrerChannel = MethodChannel('core_ads/install_referrer');

/// Đọc Play Install Referrer qua plugin Android của package. Nền tảng khác trả
/// null (không có Install Referrer).
Future<InstallReferrerResult?> readPlayInstallReferrer() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  final result = await _installReferrerChannel.invokeMapMethod<String, Object?>(
    'read',
  );
  final status = switch (result?['status']) {
    'ok' => InstallReferrerStatus.ok,
    'not_supported' => InstallReferrerStatus.notSupported,
    _ => InstallReferrerStatus.error,
  };
  final referrer = result?['referrer'];
  return (status: status, referrer: referrer is String ? referrer : null);
}

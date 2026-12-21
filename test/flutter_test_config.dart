import 'dart:async';

import 'package:core_ads/core_ads.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mỗi test bắt đầu với bộ nhớ trống (kết quả nhận diện user của test trước
/// không lọt sang), và không in log nhận diện user.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  AdAudience.debugLogs = false;
  setUp(() => SharedPreferences.setMockInitialValues({}));
  await testMain();
}

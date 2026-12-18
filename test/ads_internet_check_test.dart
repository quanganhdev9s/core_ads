import 'dart:async';
import 'dart:io';

import 'package:core_ads/src/core/network/ads_internet_check.dart';
import 'package:flutter_test/flutter_test.dart';

// Không gọi TestWidgetsFlutterBinding: binding test chặn mọi request HTTP thật,
// còn ở đây cần request thật tới server cục bộ.
void main() {
  const timeout = Duration(milliseconds: 500);
  late HttpServer server;
  late void Function(HttpRequest request) handle;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) => handle(request));
  });
  tearDown(() => server.close(force: true));

  Uri url() => Uri.parse('http://127.0.0.1:${server.port}/hotspot-detect.html');

  void respond(HttpRequest request, int status, String body) {
    request.response
      ..statusCode = status
      ..write(body);
    unawaited(request.response.close());
  }

  test('checks Apple captive address by default', () {
    expect(
      appleCaptiveCheckUrl.toString(),
      'http://captive.apple.com/hotspot-detect.html',
    );
  });

  test('the Success page means internet', () async {
    handle = (request) => respond(
      request,
      200,
      '<HTML><HEAD><TITLE>Success</TITLE></HEAD><BODY>Success</BODY></HTML>',
    );
    expect(
      await checkInternetReachable(timeout, url: url()),
      AdsInternetCheckResult.reachable,
    );
  });

  test('a Wi-Fi login page means no internet', () async {
    handle = (request) => respond(request, 200, '<html>Please log in</html>');
    expect(
      await checkInternetReachable(timeout, url: url()),
      AdsInternetCheckResult.unreachable,
    );
  });

  test('a redirect to a login page means no internet', () async {
    handle = (request) {
      request.response.headers.set('location', 'http://login.example/');
      respond(request, 302, 'Success');
    };
    expect(
      await checkInternetReachable(timeout, url: url()),
      AdsInternetCheckResult.unreachable,
    );
  });

  test('no answer within the timeout is a timeout', () async {
    handle = (_) {};
    final stopwatch = Stopwatch()..start();
    expect(
      await checkInternetReachable(timeout, url: url()),
      AdsInternetCheckResult.timedOut,
    );
    expect(stopwatch.elapsed, lessThan(timeout * 2));
  });

  test('nothing listening means no internet', () async {
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close();
    expect(
      await checkInternetReachable(
        timeout,
        url: Uri.parse('http://127.0.0.1:$port/'),
      ),
      AdsInternetCheckResult.unreachable,
    );
  });
}

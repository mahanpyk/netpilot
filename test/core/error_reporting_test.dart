import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:netpilot_desktop/core/error_reporting.dart';

void main() {
  test('reporting handlers are installed only for configured builds', () async {
    final previousFramework = FlutterError.onError;
    final previousPlatform = PlatformDispatcher.instance.onError;
    addTearDown(() {
      FlutterError.onError = previousFramework;
      PlatformDispatcher.instance.onError = previousPlatform;
    });

    ErrorReporting('').installHandlers();
    expect(FlutterError.onError, same(previousFramework));
    expect(PlatformDispatcher.instance.onError, same(previousPlatform));

    ErrorReporting('https://public@example.invalid/42').installHandlers();
    expect(FlutterError.onError, isNot(same(previousFramework)));
    expect(PlatformDispatcher.instance.onError, isNot(same(previousPlatform)));
  });

  test('an opted-in build sends only sanitized error data', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final requestIn = server.first;
    ErrorReporting('http://public@127.0.0.1:${server.port}/42').record(
      StateError('token=example hostname=private.local'),
      StackTrace.fromString(
        '#0      Route.apply (package:netpilot_desktop/route.dart:22:5)\n'
        '#1      Local.func (file:///Users/private/route.dart:50:7)',
      ),
      'route-reconcile',
    );

    final request = await requestIn.timeout(const Duration(seconds: 5));
    final bytes = await request.fold<List<int>>(
      [],
      (all, part) => all..addAll(part),
    );
    final payload = utf8.decode(
      request.headers.value('content-encoding') == 'gzip'
          ? gzip.decode(bytes)
          : bytes,
    );
    request.response.headers.contentType = ContentType.json;
    request.response.write('{}');
    await request.response.close();

    expect(request.uri.path, '/api/42/envelope/');
    expect(payload, contains('route-reconcile (StateError)'));
    expect(payload, contains('route.dart'));
    expect(payload, isNot(contains('private.local')));
    expect(payload, isNot(contains('/Users/private')));
  });

  test('report drops error details, paths, and non-NetPilot stack frames', () {
    final report = createErrorReport(
      StateError('secret@intranet.local'),
      StackTrace.fromString(
        '#0      Route.apply (package:netpilot_desktop/route.dart:22:5)\n'
        '#1      Other.func (file:///Users/private/route.dart:50:7)\n'
        '#2      Other.route (package:third_party/package.dart:15:1)\n',
      ),
      'routing-mode',
    );

    expect(report.message, 'routing-mode (StateError)');
    expect(
      report.stackTrace.toString(),
      contains('netpilot_desktop/route.dart'),
    );
    expect(report.stackTrace.toString(), isNot(contains('private')));
    expect(report.stackTrace.toString(), isNot(contains('third_party')));
    expect(report.message, isNot(contains('intranet')));
  });

  test('no application stack still yields a report without machine data', () {
    final report = createErrorReport(
      Exception('192.168.1.1'),
      StackTrace.fromString('#0      Worker (file:///Users/a/code.dart:1:1)'),
      'startup',
    );

    expect(report.message, startsWith('startup ('));
    expect(report.stackTrace, isNull);
  });
}

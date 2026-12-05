import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sentry/sentry.dart';

final _appFrame = RegExp(
  r'^#\d+\s+[a-zA-Z0-9_$.<> ]+ \(package:netpilot_desktop/[a-zA-Z0-9_/.-]+\.dart:\d+:\d+\)$',
);

({String message, StackTrace? stackTrace}) createErrorReport(
  Object error,
  StackTrace? stackTrace,
  String operation,
) {
  final frames = (stackTrace?.toString() ?? '')
      .split('\n')
      .where(_appFrame.hasMatch)
      .take(16)
      .join('\n');
  return (
    message: '$operation (${error.runtimeType})',
    stackTrace: frames.isEmpty ? null : StackTrace.fromString(frames),
  );
}

class ErrorReporting {
  ErrorReporting(String dsn) : _client = _initialize(dsn);

  final SentryClient? _client;

  static SentryClient? _initialize(String dsn) {
    if (dsn.isEmpty) return null;
    try {
      final options = SentryOptions(dsn: dsn)
        ..attachStacktrace = false
        ..sendDefaultPii = false
        ..environment = 'desktop-preview';
      return SentryClient(options);
    } catch (_) {
      debugPrint('[NetPilot] Error reporting DSN is invalid.');
      return null;
    }
  }

  void installHandlers() {
    if (_client == null) return;
    final frameworkHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      frameworkHandler?.call(details);
      record(details.exception, details.stack, 'flutter');
    };
    final platformHandler = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      record(error, stack, 'unhandled');
      return platformHandler?.call(error, stack) ?? false;
    };
  }

  void record(Object error, StackTrace? stackTrace, String operation) {
    final client = _client;
    if (client == null) return;
    final report = createErrorReport(error, stackTrace, operation);
    unawaited(_send(client, report));
  }

  Future<void> _send(
    SentryClient client,
    ({String message, StackTrace? stackTrace}) report,
  ) async {
    try {
      final stack = report.stackTrace;
      await client.captureEvent(
        SentryEvent(
          message: SentryMessage(report.message),
          level: SentryLevel.error,
          fingerprint: [
            report.message,
            if (stack != null) stack.toString().split('\n').first,
          ],
        ),
        stackTrace: stack,
      );
    } catch (_) {
      debugPrint('[NetPilot] Could not send an error report.');
    }
  }
}

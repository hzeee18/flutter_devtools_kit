import 'dart:async';
import 'dart:convert';
import 'dart:io' show InternetAddress, OSError, Platform, SocketException;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' show ClientException;

/// What a simulation did to one request. Stored on `NetworkEntry.simulation`
/// and shown as a pill, so a simulated result is never mistaken for a real one.
enum SimOutcome {
  /// Only latency was added (the request itself was real).
  none,

  /// Connectivity was cut: the request failed at once (`SocketException`).
  offline,
  connectionTimeout,
  receiveTimeout,
  connectionRefused,
  noRoute,

  /// A forced status code (the network was not used).
  status,

  /// A user-written response (the network was not used).
  mock,
}

/// Immutable record of the rule that applied to a request.
@immutable
class NetworkSimulation {
  const NetworkSimulation({
    this.delay,
    this.outcome = SimOutcome.none,
    this.statusCode,
    this.pattern,
  });

  /// Latency that was added, if any.
  final Duration? delay;
  final SimOutcome outcome;

  /// Status of a forced / mocked response.
  final int? statusCode;

  /// The endpoint pattern that claimed this request, or null when the global
  /// rules applied. With several rules in play, this is how a tester sees
  /// which one fired instead of guessing.
  final String? pattern;

  /// The request never reached the network.
  bool get skipsNetwork => outcome != SimOutcome.none;

  /// A failure of the transport itself (as opposed to an HTTP status).
  bool get isTransportFailure =>
      outcome == SimOutcome.offline ||
      outcome == SimOutcome.connectionTimeout ||
      outcome == SimOutcome.receiveTimeout ||
      outcome == SimOutcome.connectionRefused ||
      outcome == SimOutcome.noRoute;
}

/// The decision for one request: how long to wait, then what to do.
///
/// Built by `NetworkSimStore.plan`; consumed by the three capture paths (Dio,
/// `package:http`, `dart:io`), which turn it into their own native failure.
@immutable
class SimPlan {
  const SimPlan({
    required this.delay,
    required this.outcome,
    this.statusCode = 0,
    this.body = '',
    this.headers = const <String, String>{},
    this.pattern,
  });

  /// Latency to add before anything else happens.
  final Duration delay;
  final SimOutcome outcome;
  final int statusCode;
  final String body;
  final Map<String, String> headers;

  /// The endpoint pattern that produced this plan; null for the global rules.
  final String? pattern;

  bool get hasDelay => delay > Duration.zero;

  /// The request must not reach the network.
  bool get skipsNetwork => outcome != SimOutcome.none;

  /// The outcome is a transport failure that is thrown.
  bool get isTransportFailure => record.isTransportFailure;

  /// The outcome is a made-up response (forced status or mock).
  bool get isResponse => outcome == SimOutcome.status || outcome == SimOutcome.mock;

  NetworkSimulation get record => NetworkSimulation(
    delay: hasDelay ? delay : null,
    outcome: outcome,
    statusCode: isResponse ? statusCode : null,
    pattern: pattern,
  );

  /// Waits for [delay] (returns at once when there is none).
  Future<void> wait() => hasDelay ? Future<void>.delayed(delay) : Future<void>.value();

  /// Response body as bytes.
  List<int> get bodyBytes => utf8.encode(body);

  /// Reason phrase for [statusCode].
  String get reasonPhrase => SimErrors.reasonPhrase(statusCode);

  /// What this transport failure looks like at the `dart:io` level
  /// (`SocketException` / `TimeoutException`). Also what `package:http` and,
  /// through the adapter, Dio see when the failure happens below them.
  Object ioError(Uri uri) => SimErrors.ioError(outcome, uri);
}

/// Factories for failures that look like the real transport's.
class SimErrors {
  const SimErrors._();

  /// Marker appended to messages so logs never pass a simulated failure off as
  /// a real one. Matching on the exception type or `osError` still works.
  static const String tag = '[simulated]';

  static int _errno({required int apple, required int other}) {
    try {
      return Platform.isMacOS || Platform.isIOS ? apple : other;
    } catch (_) {
      return other; // web: no Platform
    }
  }

  static Duration _timeout(SimOutcome o) =>
      o == SimOutcome.connectionTimeout ? const Duration(seconds: 30) : const Duration(seconds: 60);

  /// `dart:io`-level exception for a transport failure.
  static Object ioError(SimOutcome outcome, Uri uri, {Duration? timeout}) {
    switch (outcome) {
      case SimOutcome.connectionTimeout:
        return TimeoutException('Connection timed out $tag', timeout ?? _timeout(outcome));
      case SimOutcome.receiveTimeout:
        return TimeoutException('Receiving data timed out $tag', timeout ?? _timeout(outcome));
      case SimOutcome.offline:
        return SocketException(
          "Failed host lookup: '${uri.host}' $tag",
          osError: OSError(
            _errno(apple: 8, other: 7) == 8
                ? 'nodename nor servname provided, or not known'
                : 'No address associated with hostname',
            _errno(apple: 8, other: 7),
          ),
        );
      case SimOutcome.connectionRefused:
        return SocketException(
          'Connection refused $tag',
          osError: OSError('Connection refused', _errno(apple: 61, other: 111)),
          port: uri.hasPort ? uri.port : (uri.scheme == 'https' ? 443 : 80),
        );
      case SimOutcome.noRoute:
        return SocketException(
          'Connection failed $tag',
          osError: OSError('No route to host', _errno(apple: 65, other: 113)),
          port: uri.hasPort ? uri.port : (uri.scheme == 'https' ? 443 : 80),
        );
      case SimOutcome.none:
      case SimOutcome.status:
      case SimOutcome.mock:
        throw ArgumentError.value(outcome, 'outcome', 'not a transport failure');
    }
  }

  /// What `package:http`'s `IOClient` throws for a socket failure: an object
  /// that is both a `ClientException` and a `SocketException`, so either
  /// `on ClientException` or `on SocketException` catches it. Timeouts stay
  /// `TimeoutException`.
  static Object httpError(SimOutcome outcome, Uri uri) {
    final e = ioError(outcome, uri);
    if (e is SocketException) return SimClientSocketException(e, uri);
    return e;
  }

  /// Reason phrase of a status code ('' when unknown).
  static String reasonPhrase(int code) => switch (code) {
    200 => 'OK',
    201 => 'Created',
    202 => 'Accepted',
    204 => 'No Content',
    301 => 'Moved Permanently',
    302 => 'Found',
    304 => 'Not Modified',
    400 => 'Bad Request',
    401 => 'Unauthorized',
    403 => 'Forbidden',
    404 => 'Not Found',
    405 => 'Method Not Allowed',
    408 => 'Request Timeout',
    409 => 'Conflict',
    422 => 'Unprocessable Entity',
    429 => 'Too Many Requests',
    500 => 'Internal Server Error',
    501 => 'Not Implemented',
    502 => 'Bad Gateway',
    503 => 'Service Unavailable',
    504 => 'Gateway Timeout',
    _ => '',
  };

  /// Default `content-type` for a made-up body: JSON when it parses.
  static String contentTypeFor(String body) {
    if (body.trim().isEmpty) return 'text/plain; charset=utf-8';
    try {
      jsonDecode(body);
      return 'application/json; charset=utf-8';
    } catch (_) {
      return 'text/plain; charset=utf-8';
    }
  }
}

/// Same shape as `package:http`'s private `_ClientSocketException`.
class SimClientSocketException implements ClientException, SocketException {
  SimClientSocketException(this.cause, this.uri);

  final SocketException cause;

  @override
  final Uri? uri;

  @override
  String get message => cause.message;
  @override
  OSError? get osError => cause.osError;
  @override
  InternetAddress? get address => cause.address;
  @override
  int? get port => cause.port;

  @override
  String toString() => 'ClientException with $cause, uri=$uri';
}

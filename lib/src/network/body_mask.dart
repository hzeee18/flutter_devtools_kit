import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Hides credentials inside a captured request or response body.
///
/// Header masking was never enough. A token endpoint carries its secret in the
/// **body** — `{"refresh_token": "..."}` or `refresh_token=...` — and the
/// inspector offers copy and cURL export, so an unmasked body travels further
/// than the screen it was shown on.
///
/// Applied where a body becomes text, so everything downstream (the detail
/// page, copy, cURL, the crash report) reads the masked value and no caller
/// can forget.
///
/// Only JSON and form-encoded bodies are understood. Anything else is returned
/// untouched: guessing at secrets inside free text would corrupt bodies without
/// reliably finding anything.
@immutable
class BodyMask {
  const BodyMask({this.enabled = true, this.keys = defaultKeys, this.maskValue = '***'});

  /// Keys whose values are credentials. Compared ignoring case, `-` and `_`,
  /// so `refresh_token`, `refreshToken` and `Refresh-Token` are one key.
  static const Set<String> defaultKeys = <String>{
    'token',
    'access_token',
    'refresh_token',
    'id_token',
    'auth_token',
    'authorization',
    'password',
    'passwd',
    'secret',
    'client_secret',
    'api_key',
    'apikey',
    'private_key',
    'session_id',
    'otp',
    'pin',
    'cvv',
    'card_number',
  };

  final bool enabled;
  final Set<String> keys;
  final String maskValue;

  static String _normalize(String key) => key.toLowerCase().replaceAll(RegExp(r'[-_\s]'), '');

  /// Compared one by one rather than through a cached set, so the whole class
  /// stays `const`. The key list is short and bodies are small.
  bool _isSensitive(String key) {
    final needle = _normalize(key);
    for (final k in keys) {
      if (_normalize(k) == needle) return true;
    }
    return false;
  }

  /// [body] with every credential value replaced, or [body] unchanged when it
  /// is not a shape this understands.
  String? apply(String? body) {
    if (!enabled || body == null || body.isEmpty) return body;
    final json = _tryJson(body);
    if (json != null) return json;
    return _tryForm(body);
  }

  String? _tryJson(String body) {
    final trimmed = body.trimLeft();
    if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) return null;
    try {
      return jsonEncode(_maskValue(jsonDecode(body)));
    } catch (_) {
      // Not valid JSON after all: leave it rather than rewrite it half way.
      return null;
    }
  }

  Object? _maskValue(Object? value) {
    if (value is Map) {
      return <String, Object?>{
        for (final e in value.entries)
          '${e.key}': _isSensitive('${e.key}') ? maskValue : _maskValue(e.value),
      };
    }
    if (value is List) return value.map(_maskValue).toList();
    return value;
  }

  /// `a=1&token=xyz` — the shape a token endpoint posts. A key is only a key
  /// before the first `=`, so `grant_type=refresh_token` keeps its value.
  String _tryForm(String body) {
    if (!body.contains('=') || body.contains('\n')) return body;
    final parts = body.split('&');
    var touched = false;
    final out = <String>[];
    for (final part in parts) {
      final i = part.indexOf('=');
      if (i <= 0) {
        out.add(part);
        continue;
      }
      final key = part.substring(0, i);
      if (_isSensitive(Uri.decodeQueryComponent(key))) {
        touched = true;
        out.add('$key=${Uri.encodeQueryComponent(maskValue)}');
      } else {
        out.add(part);
      }
    }
    return touched ? out.join('&') : body;
  }
}

import '../core/json_utils.dart';

/// Consistent text for state-management events (Bloc, Riverpod). Pure
/// functions; `Devtools.logBlocEvent` & friends use them with the `bloc` /
/// `riverpod` tags.
class DevtoolsEventFormatter {
  const DevtoolsEventFormatter._();

  static const String blocTag = 'bloc';
  static const String riverpodTag = 'riverpod';

  /// Longest payload text kept per value.
  static const int maxPayloadLength = 2000;

  /// Pretty text of [value]: JSON when it can be encoded (objects with
  /// `toJson` too), else `toString()`. Long values are truncated.
  static String payload(Object? value, {int maxLength = maxPayloadLength}) {
    var text = JsonUtils.prettyValue(value) ?? 'null';
    if (text.length > maxLength) {
      text = '${text.substring(0, maxLength)}... (${text.length - maxLength} more chars)';
    }
    return text;
  }

  /// Name of a Bloc / Cubit / provider (or any object): its runtime type.
  /// Label for a bloc / provider / event: its own text when it is already a
  /// name (`'AddItem'`), otherwise its type (`AddItemEvent`).
  static String nameOf(Object? source) => switch (source) {
    null => 'null',
    final String s when s.isNotEmpty => s,
    _ => source.runtimeType.toString(),
  };

  static String _block(String head, Map<String, Object?> parts) {
    final b = StringBuffer(head);
    for (final e in parts.entries) {
      final text = payload(e.value);
      b.write(text.contains('\n') ? '\n  ${e.key}:\n${_indent(text)}' : '\n  ${e.key}: $text');
    }
    return b.toString();
  }

  static String _indent(String text) => text.split('\n').map((l) => '    $l').join('\n');

  /// Name of a Riverpod provider: `provider.name`, else its runtime type.
  /// A [String] is used as is. Read dynamically, so no riverpod import.
  static String providerName(Object provider) {
    if (provider is String) return provider;
    try {
      // ignore: avoid_dynamic_calls
      final name = (provider as dynamic).name;
      if (name is String && name.isNotEmpty) return name;
    } catch (_) {}
    return nameOf(provider);
  }

  // --- Bloc -------------------------------------------------------------

  static String blocEvent(Object? bloc, Object? event) =>
      _block('${nameOf(bloc)} received ${nameOf(event)}', {'event': event});

  static String blocTransition(
    Object? bloc, {
    required Object? event,
    required Object? currentState,
    required Object? nextState,
  }) => _block('${nameOf(bloc)} transition on ${nameOf(event)}', {
    'from': currentState,
    'to': nextState,
  });

  static String blocChange(Object? bloc, {Object? currentState, Object? nextState}) =>
      _block('${nameOf(bloc)} changed', {'from': currentState, 'to': nextState});

  static String blocError(Object? bloc, Object error) => '${nameOf(bloc)} error: $error';

  // --- Riverpod ---------------------------------------------------------

  static String riverpodAdd(String provider, Object? value) =>
      _block('$provider initialized', {'value': value});

  static String riverpodUpdate(String provider, Object? previous, Object? next) =>
      _block('$provider updated', {'previous': previous, 'next': next});

  static String riverpodDispose(String provider) => '$provider disposed';

  static String riverpodFail(String provider, Object error) => '$provider failed: $error';
}

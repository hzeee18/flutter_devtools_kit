import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Where a widget was created in source.
@immutable
class XraySourceLocation {
  const XraySourceLocation(this.file, this.line, this.column);

  /// As reported by Flutter, usually `file:///abs/path/lib/x.dart`.
  final String file;
  final int line;
  final int column;

  @override
  String toString() => '$file:$line:$column';
}

/// Reads a widget's creation location from Flutter's widget inspector data.
///
/// Debug builds compiled with `--track-widget-creation` (the default of
/// `flutter run` / `flutter test` in debug) record the file, line and column of
/// every widget constructor call. Profile / release builds, and debug builds
/// started with `--no-track-widget-creation`, have none: [of] returns null.
class XraySourceLocator {
  const XraySourceLocator._();

  static bool? _tracked;

  /// Whether this build records creation locations at all.
  static bool get isAvailable {
    if (!kDebugMode) return false;
    try {
      return _tracked ??= WidgetInspectorService.instance.isWidgetCreationTracked();
    } catch (_) {
      return false;
    }
  }

  /// Creation location of [element]'s widget, or null when unknown or when it
  /// was created outside the app (the Flutter framework, a pub package).
  static XraySourceLocation? of(Element element) {
    if (!isAvailable) return null;
    try {
      final json = element.toDiagnosticsNode().toJsonMap(
        InspectorSerializationDelegate(
          service: WidgetInspectorService.instance,
          subtreeDepth: 0,
          includeProperties: false,
          expandPropertyValues: false,
        ),
      );
      if (json['createdByLocalProject'] != true) return null;
      final loc = json['creationLocation'];
      if (loc is! Map) return null;
      final file = loc['file'];
      final line = loc['line'];
      final column = loc['column'];
      if (file is! String || line is! int || column is! int) return null;
      if (_isThirdParty(file)) return null;
      return XraySourceLocation(file, line, column);
    } catch (_) {
      return null;
    }
  }

  static bool _isThirdParty(String file) {
    final f = file.replaceAll(r'\', '/');
    return f.contains('/.pub-cache/') ||
        f.contains('/pub.dev/') ||
        f.contains('/packages/flutter/') ||
        f.contains('/packages/flutter_test/');
  }
}

import 'xray_catalog.dart';

/// Deterministic snake_case identifier naming, shared by runtime and CLI.
class XrayNaming {
  const XrayNaming._();

  static const String defaultTemplate = '{screen}_{widget}_{label}';
  static const int maxLabelLength = 24;

  static final RegExp _acronym = RegExp(r'([A-Z]+)([A-Z][a-z])');
  static final RegExp _camel = RegExp(r'([a-z0-9])([A-Z])');
  static final RegExp _nonAlnum = RegExp(r'[^a-z0-9]+');
  static final RegExp _multiUnderscore = RegExp(r'_+');
  static final RegExp _edgeUnderscore = RegExp(r'^_+|_+$');

  /// `LoginPage` / `Hello World!` -> `login_page` / `hello_world`.
  static String toSnakeCase(String input) {
    if (input.isEmpty) return '';
    return input
        .replaceAllMapped(_acronym, (m) => '${m[1]}_${m[2]}')
        .replaceAllMapped(_camel, (m) => '${m[1]}_${m[2]}')
        .toLowerCase()
        .replaceAll(_nonAlnum, '_')
        .replaceAll(_multiUnderscore, '_')
        .replaceAll(_edgeUnderscore, '');
  }

  /// `_LoginPageState` / `lib/a/login_page.dart` -> `login_page`.
  static String screenName(String raw) {
    var v = raw.trim();
    if (v.isEmpty) return 'screen';
    final slash = [v.lastIndexOf('/'), v.lastIndexOf(r'\')].reduce((a, b) => a > b ? a : b);
    if (slash != -1) v = v.substring(slash + 1);
    if (v.endsWith('.dart')) v = v.substring(0, v.length - 5);
    final lt = v.indexOf('<');
    if (lt != -1) v = v.substring(0, lt);
    v = v.replaceFirst(RegExp(r'^_+'), '');
    if (v.length > 5 && v.endsWith('State')) v = v.substring(0, v.length - 5);
    final snake = toSnakeCase(v);
    return snake.isEmpty ? 'screen' : snake;
  }

  /// Sanitized, length-capped label segment.
  static String sanitizeLabel(String raw, {int maxLength = maxLabelLength}) {
    final snake = toSnakeCase(raw);
    if (snake.length <= maxLength) return snake;
    return snake.substring(0, maxLength).replaceAll(_edgeUnderscore, '');
  }

  /// `<screen>_<widget>_<label|index>` (or a custom [template]).
  static String buildId({
    required String screen,
    required String widgetType,
    String? label,
    int? index,
    String template = defaultTemplate,
  }) {
    final screenSeg = screenName(screen);
    final normalized = XrayCatalog.normalize(widgetType);
    final widgetSeg = toSnakeCase(normalized.isEmpty ? 'widget' : normalized);
    final labelClean = label != null ? sanitizeLabel(label) : '';
    final indexStr = (index != null && index > 0) ? '$index' : '1';
    final labelSeg = labelClean.isNotEmpty ? labelClean : indexStr;
    final tpl = template.trim().isEmpty ? defaultTemplate : template.trim();
    final raw = tpl
        .replaceAll('{screen}', screenSeg)
        .replaceAll('{file}', screenSeg)
        .replaceAll('{widget}', widgetSeg)
        .replaceAll('{label}', labelSeg)
        .replaceAll('{index}', indexStr);
    final clean = toSnakeCase(raw);
    return clean.isEmpty ? '${screenSeg}_${widgetSeg}_$indexStr' : clean;
  }

  /// Appends `_1`, `_2`... to duplicates; unique ids stay unchanged.
  static List<String> resolveCollisions(List<String> ids) {
    final freq = <String, int>{};
    for (final id in ids) {
      freq[id] = (freq[id] ?? 0) + 1;
    }
    final allocated = <String>{
      for (final id in ids)
        if (freq[id] == 1) id,
    };
    final seen = <String, int>{};
    final out = <String>[];
    for (final id in ids) {
      if (freq[id] == 1) {
        out.add(id);
        continue;
      }
      var next = (seen[id] ?? 0) + 1;
      var candidate = '${id}_$next';
      while (allocated.contains(candidate)) {
        next++;
        candidate = '${id}_$next';
      }
      seen[id] = next;
      allocated.add(candidate);
      out.add(candidate);
    }
    return out;
  }
}

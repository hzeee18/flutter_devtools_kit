/// Masks sensitive header values (Authorization, Cookie...).
class HeaderMasker {
  const HeaderMasker._();

  static Map<String, String> mask(
    Map<String, String> headers, {
    required bool enabled,
    required Set<String> sensitive,
    String maskValue = '***',
  }) {
    if (!enabled || headers.isEmpty) {
      return Map<String, String>.of(headers);
    }
    final lowered = sensitive.map((e) => e.toLowerCase()).toSet();
    return <String, String>{
      for (final e in headers.entries)
        e.key: lowered.contains(e.key.toLowerCase()) ? maskValue : e.value,
    };
  }
}

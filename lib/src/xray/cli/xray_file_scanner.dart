import 'dart:io';

/// Finds `.dart` files for the generator, skipping generated code and hidden
/// or build directories. Symlinks are never followed.
class XrayFileScanner {
  const XrayFileScanner._();

  static const List<String> excludedSuffixes = <String>[
    '.g.dart',
    '.freezed.dart',
    '.mocks.dart',
    '.gr.dart',
    '.config.dart',
  ];
  static const Set<String> excludedDirs = <String>{
    '.git',
    '.dart_tool',
    '.idea',
    '.vscode',
    '.fvm',
    'build',
    'generated',
  };

  static bool isExcluded(String path) {
    final normalized = path.replaceAll(r'\', '/');
    final lower = normalized.toLowerCase();
    if (!lower.endsWith('.dart')) return true;
    if (excludedSuffixes.any(lower.endsWith)) return true;
    return normalized.split('/').any(excludedDirs.contains);
  }

  /// Files under [target] (file or directory), sorted for determinism.
  static List<File> scan(String target) {
    final path = target.trim();
    if (path.isEmpty || path.contains('\x00')) {
      throw FileSystemException('Invalid target path', target);
    }
    final type = FileSystemEntity.typeSync(path, followLinks: false);
    switch (type) {
      case FileSystemEntityType.notFound:
        throw FileSystemException('Target path does not exist', path);
      case FileSystemEntityType.link:
        throw FileSystemException('Symbolic link targets are not allowed', path);
      case FileSystemEntityType.file:
        return isExcluded(path) ? const <File>[] : <File>[File(path)];
      case FileSystemEntityType.directory:
        final out = <File>[];
        _walk(Directory(path), out);
        out.sort((a, b) => a.path.compareTo(b.path));
        return out;
      default:
        throw FileSystemException('Unsupported entity', path);
    }
  }

  static void _walk(Directory dir, List<File> out) {
    List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } on FileSystemException {
      return;
    }
    for (final e in entries) {
      final type = FileSystemEntity.typeSync(e.path, followLinks: false);
      if (type == FileSystemEntityType.link) continue;
      final name = e.path.replaceAll(r'\', '/').split('/').last;
      if (name.startsWith('.') || excludedDirs.contains(name)) continue;
      if (type == FileSystemEntityType.directory) {
        _walk(Directory(e.path), out);
      } else if (type == FileSystemEntityType.file && !isExcluded(e.path)) {
        out.add(File(e.path));
      }
    }
  }
}

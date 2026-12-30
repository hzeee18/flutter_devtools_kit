import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter/material.dart';

import '../../core/devtools_config.dart';
import '../../core/devtools_strings.dart';
import '../../core/devtools_theme.dart';
import '../../core/ui/ui.dart';
import '../../core/ui_utils.dart';
import '../devtools_logger.dart';

/// Log files and saved reports on disk, newest first. Tap one to read it.
class LogFilesPage extends StatefulWidget {
  const LogFilesPage({super.key, required this.logger, this.onShare});

  final DevtoolsLogger logger;
  final DevtoolsShareHandler? onShare;

  @override
  State<LogFilesPage> createState() => _LogFilesPageState();
}

class _LogFilesPageState extends State<LogFilesPage> {
  late Future<List<LogFileInfo>> _files = _load();

  Future<List<LogFileInfo>> _load() async {
    final files = await widget.logger.listLogFiles();
    final out = <LogFileInfo>[];
    for (final f in files) {
      try {
        final stat = await f.stat();
        out.add(LogFileInfo(f, stat.size, stat.modified));
      } catch (_) {
        out.add(LogFileInfo(f, 0, DateTime.fromMillisecondsSinceEpoch(0)));
      }
    }
    return out;
  }

  Future<void> _delete() async {
    await widget.logger.deleteLogFiles();
    if (!mounted) return;
    setState(() => _files = _load());
  }

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    return DevtoolsScaffold(
      appBar: DevtoolsAppBar(
        title: s.logFiles,
        actions: [
          DevtoolsIconButton(
            tooltip: s.logFilesDelete,
            icon: Icons.delete_outline,
            onPressed: _delete,
          ),
        ],
      ),
      body: Column(
        children: [
          if (!widget.logger.config.enableFileLog)
            Padding(
              padding: EdgeInsets.all(t.spacing.md),
              child: Text(
                s.logFilesDisabled,
                key: const ValueKey<String>('devtools_logfiles_disabled'),
                style: t.label.copyWith(color: t.warning),
              ),
            ),
          Expanded(
            child: FutureBuilder<List<LogFileInfo>>(
              future: _files,
              builder: (context, snap) {
                final files = snap.data;
                if (files == null) return const SizedBox.shrink();
                if (files.isEmpty) {
                  return DevtoolsEmptyState(
                    message: s.logFilesEmpty,
                    icon: Icons.description_outlined,
                  );
                }
                return ListView.separated(
                  itemCount: files.length,
                  separatorBuilder: (_, _) => const DevtoolsDivider(),
                  itemBuilder: (context, i) {
                    final f = files[i];
                    return DevtoolsListRow(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => LogFileViewPage(info: f, onShare: widget.onShare),
                        ),
                      ),
                      trailing: Text(
                        UiUtils.formatBytes(f.size),
                        style: t.label.copyWith(color: t.textSecondary),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(f.name, style: t.code.copyWith(fontWeight: FontWeight.w600)),
                          Text(
                            f.modified.toIso8601String().split('.').first.replaceFirst('T', ' '),
                            style: t.label.copyWith(color: t.textMuted),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// A file on disk with its size and last-modified time.
class LogFileInfo {
  const LogFileInfo(this.file, this.size, this.modified);
  final File file;
  final int size;
  final DateTime modified;

  String get name => file.uri.pathSegments.last;
}

/// Reads a file (the last [_maxBytes]) and shows it as monospace text.
class LogFileViewPage extends StatefulWidget {
  const LogFileViewPage({super.key, required this.info, this.onShare});

  final LogFileInfo info;
  final DevtoolsShareHandler? onShare;

  @override
  State<LogFileViewPage> createState() => _LogFileViewPageState();
}

class _LogFileViewPageState extends State<LogFileViewPage> {
  static const int _maxBytes = 256 * 1024;

  /// Read once, not on every rebuild.
  late final Future<String?> _text = _read();

  Future<String?> _read() async {
    final file = widget.info.file;
    try {
      final length = await file.length();
      if (length <= _maxBytes) return await file.readAsString();
      final raf = await file.open();
      try {
        await raf.setPosition(length - _maxBytes);
        final bytes = await raf.read(_maxBytes);
        return '...\n${utf8.decode(bytes, allowMalformed: true)}';
      } finally {
        await raf.close();
      }
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final onShare = widget.onShare;
    return FutureBuilder<String?>(
      future: _text,
      builder: (context, snap) {
        final done = snap.connectionState == ConnectionState.done;
        final text = snap.data;
        return DevtoolsScaffold(
          appBar: DevtoolsAppBar(
            titleWidget: Text(
              widget.info.name,
              style: t.code.copyWith(fontWeight: FontWeight.w700, fontSize: t.typeScale.title.size),
            ),
            actions: [
              if (text != null)
                DevtoolsIconButton(
                  tooltip: s.copy,
                  icon: Icons.copy,
                  onPressed: () => UiUtils.copy(context, text, s.logFileCopied),
                ),
              if (text != null && onShare != null)
                DevtoolsIconButton(
                  tooltip: s.logFileShare,
                  icon: Icons.ios_share,
                  onPressed: () => onShare(text, subject: widget.info.name),
                ),
            ],
          ),
          body: !done
              ? const SizedBox.shrink()
              : text == null
              ? DevtoolsEmptyState(message: s.logFileReadFailed)
              : SingleChildScrollView(
                  padding: EdgeInsets.all(t.spacing.md),
                  child: SelectableText(text, style: t.code.copyWith(fontSize: 11)),
                ),
        );
      },
    );
  }
}

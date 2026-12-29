import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/widgets.dart';

import '../logs/log_entry.dart';

/// All user-visible text of the toolkit. English and Indonesian are built in.
///
/// Extend [DevtoolsStringsEn] and override what you need to customise:
///
/// ```dart
/// class MyStrings extends DevtoolsStringsEn {
///   const MyStrings();
///   @override
///   String get tabLogs => 'Console';
/// }
/// ```
abstract class DevtoolsStrings {
  const DevtoolsStrings();

  /// Resolution order: [custom] > [override] > [contextLocale] >
  /// [platformLocale] (defaults to the device locale) > English.
  static DevtoolsStrings resolve({
    DevtoolsStrings? custom,
    Locale? override,
    Locale? contextLocale,
    Locale? platformLocale,
  }) {
    if (custom != null) return custom;
    final locale = override ?? contextLocale ?? platformLocale ?? _platformLocale();
    return forLocale(locale);
  }

  static Locale? _platformLocale() {
    try {
      return PlatformDispatcher.instance.locale;
    } catch (_) {
      return null;
    }
  }

  /// Built-in strings for [locale]; unknown languages fall back to English.
  static DevtoolsStrings forLocale(Locale? locale) {
    switch (locale?.languageCode) {
      case 'id':
      case 'in': // legacy Android code for Indonesian
        return const DevtoolsStringsId();
      default:
        return const DevtoolsStringsEn();
    }
  }

  /// Strings provided by the nearest toolkit scope.
  static DevtoolsStrings of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<DevtoolsStringsScope>();
    return scope?.strings ?? resolve(contextLocale: Localizations.maybeLocaleOf(context));
  }

  // Tabs / tools
  String get tabNetwork;
  String get tabLogs;
  String get tabDb;
  String get tabXray;
  String get menuOpen;
  String get menuClose;

  // Common
  String get close;
  String get clear;
  String get copy;
  String get copied;
  String get share;
  String get search;
  String get all;
  String get none;

  // Network
  String get networkEmpty;
  String get networkSearchHint;
  String get filterErrors;
  String get overview;
  String get request;
  String get response;
  String get url;
  String get method;
  String get status;
  String get duration;
  String get size;
  String get started;
  String get finished;
  String get source;
  String get headers;
  String get body;
  String get noBody;
  String get noHeaders;
  String get copyCurl;
  String get curlCopied;
  String get copyUrl;
  String get urlCopied;
  String get pending;
  String get failed;
  String get bodyTruncated;
  String get headersMaskedNote;
  String get error;
  String get copyBody;
  String get bodyCopied;
  String requestCount(int count);

  // Logs
  String get logsEmpty;
  String get logsSearchHint;
  String get allTags;
  String get logsCaptureConsole;
  String get logsCaptureConsoleHint;
  String get logsFilters;
  String get logsMuteHint;
  String get sourceApp;
  String get sourceConsole;
  String get sourceFlutterErrors;
  String get stackTrace;
  String get copyAll;
  String get logsCopied;
  String get shareAll;
  String levelName(LogLevel level);
  String logCount(int count);

  // DB
  String get dbTitle;
  String get dbIntro;
  String get dbOpenInspector;
  String get dbOpenBrowser;
  String get dbHintRegister;

  // Xray
  String get xrayShowBadges;
  String get xrayShowBadgesHint;
  String get xrayRescan;
  String get xrayTotal;
  String get xrayHasId;
  String get xrayMissingId;
  String get xraySearchHint;
  String get xrayEmpty;
  String get xrayCopyId;
  String get xrayWidget;
  String get xrayScreen;
  String get xrayLabel;
  String get xrayIdType;
  String get xraySuggested;
  String get xrayBounds;
  String get xrayNoId;
  String xrayCopiedToast(String id);
  String get xrayQuickOn;
  String get xrayQuickOff;
  String get xrayItemHint;
}

/// Delivers the resolved [DevtoolsStrings] down the tree.
class DevtoolsStringsScope extends InheritedWidget {
  const DevtoolsStringsScope({super.key, required this.strings, required super.child});

  final DevtoolsStrings strings;

  @override
  bool updateShouldNotify(DevtoolsStringsScope oldWidget) => strings != oldWidget.strings;
}

/// English.
class DevtoolsStringsEn extends DevtoolsStrings {
  const DevtoolsStringsEn();

  @override
  String get tabNetwork => 'Network';
  @override
  String get tabLogs => 'Logs';
  @override
  String get tabDb => 'DB';
  @override
  String get tabXray => 'Xray';
  @override
  String get menuOpen => 'Open devtools menu';
  @override
  String get menuClose => 'Close devtools menu';

  @override
  String get close => 'Close';
  @override
  String get clear => 'Clear';
  @override
  String get copy => 'Copy';
  @override
  String get copied => 'Copied';
  @override
  String get share => 'Share';
  @override
  String get search => 'Search';
  @override
  String get all => 'All';
  @override
  String get none => 'None';

  @override
  String get networkEmpty => 'No requests captured yet.';
  @override
  String get networkSearchHint => 'Search URL, method or status';
  @override
  String get filterErrors => 'Errors only';
  @override
  String get overview => 'Overview';
  @override
  String get request => 'Request';
  @override
  String get response => 'Response';
  @override
  String get url => 'URL';
  @override
  String get method => 'Method';
  @override
  String get status => 'Status';
  @override
  String get duration => 'Duration';
  @override
  String get size => 'Size';
  @override
  String get started => 'Started';
  @override
  String get finished => 'Finished';
  @override
  String get source => 'Captured by';
  @override
  String get headers => 'Headers';
  @override
  String get body => 'Body';
  @override
  String get noBody => 'No body';
  @override
  String get noHeaders => 'No headers';
  @override
  String get copyCurl => 'Copy as cURL';
  @override
  String get curlCopied => 'cURL copied';
  @override
  String get copyUrl => 'Copy URL';
  @override
  String get urlCopied => 'URL copied';
  @override
  String get pending => 'Pending';
  @override
  String get failed => 'Failed';
  @override
  String get bodyTruncated => 'Body truncated';
  @override
  String get headersMaskedNote => 'Sensitive headers are masked';
  @override
  String get error => 'Error';
  @override
  String get copyBody => 'Copy body';
  @override
  String get bodyCopied => 'Body copied';
  @override
  String requestCount(int count) => count == 1 ? '1 request' : '$count requests';

  @override
  String get logsEmpty => 'No logs yet.';
  @override
  String get logsSearchHint => 'Search logs';
  @override
  String get allTags => 'All tags';
  @override
  String get logsCaptureConsole => 'Capture console output';
  @override
  String get logsCaptureConsoleHint =>
      'debugPrint, print and Flutter errors. Off by default, nothing is buffered when off.';
  @override
  String get logsFilters => 'Filters';
  @override
  String get logsMuteHint => 'Mute: text or /regex/ then Enter';
  @override
  String get sourceApp => 'App logs';
  @override
  String get sourceConsole => 'Console';
  @override
  String get sourceFlutterErrors => 'Flutter errors';
  @override
  String get stackTrace => 'Stack trace';
  @override
  String get copyAll => 'Copy all';
  @override
  String get logsCopied => 'Logs copied';
  @override
  String get shareAll => 'Share logs';
  @override
  String levelName(LogLevel level) => switch (level) {
    LogLevel.verbose => 'Verbose',
    LogLevel.debug => 'Debug',
    LogLevel.info => 'Info',
    LogLevel.warning => 'Warning',
    LogLevel.error => 'Error',
  };
  @override
  String logCount(int count) => count == 1 ? '1 entry' : '$count entries';

  @override
  String get dbTitle => 'Database inspector';
  @override
  String get dbIntro => 'Browse SQLite databases and SharedPreferences registered with db_lens.';
  @override
  String get dbOpenInspector => 'Open inspector';
  @override
  String get dbOpenBrowser => 'Open full browser';
  @override
  String get dbHintRegister => 'Nothing to show? Register sources with DbLens.register(...) first.';

  @override
  String get xrayShowBadges => 'Show ID badges on screen';
  @override
  String get xrayShowBadgesHint => 'Color-coded badges over every actionable widget.';
  @override
  String get xrayRescan => 'Rescan';
  @override
  String get xrayTotal => 'Total';
  @override
  String get xrayHasId => 'Has ID';
  @override
  String get xrayMissingId => 'Missing ID';
  @override
  String get xraySearchHint => 'Search id, widget or label';
  @override
  String get xrayEmpty => 'No widgets found. Turn on badges or rescan.';
  @override
  String get xrayCopyId => 'Copy ID';
  @override
  String get xrayWidget => 'Widget';
  @override
  String get xrayScreen => 'Screen';
  @override
  String get xrayLabel => 'Label';
  @override
  String get xrayIdType => 'Identifier';
  @override
  String get xraySuggested => 'Suggested ID';
  @override
  String get xrayBounds => 'Bounds';
  @override
  String get xrayNoId => 'No identifier. Add one with the suggested ID or run the generator.';
  @override
  String xrayCopiedToast(String id) => "Copied '$id'";
  @override
  String get xrayQuickOn => 'Xray badges on';
  @override
  String get xrayQuickOff => 'Xray badges off';
  @override
  String get xrayItemHint => 'Tap: toggle badges. Long-press: inventory.';
}

/// Indonesian.
class DevtoolsStringsId extends DevtoolsStrings {
  const DevtoolsStringsId();

  @override
  String get tabNetwork => 'Jaringan';
  @override
  String get tabLogs => 'Log';
  @override
  String get tabDb => 'DB';
  @override
  String get tabXray => 'Xray';
  @override
  String get menuOpen => 'Buka menu devtools';
  @override
  String get menuClose => 'Tutup menu devtools';

  @override
  String get close => 'Tutup';
  @override
  String get clear => 'Bersihkan';
  @override
  String get copy => 'Salin';
  @override
  String get copied => 'Tersalin';
  @override
  String get share => 'Bagikan';
  @override
  String get search => 'Cari';
  @override
  String get all => 'Semua';
  @override
  String get none => 'Tidak ada';

  @override
  String get networkEmpty => 'Belum ada request yang tertangkap.';
  @override
  String get networkSearchHint => 'Cari URL, method, atau status';
  @override
  String get filterErrors => 'Hanya error';
  @override
  String get overview => 'Ringkasan';
  @override
  String get request => 'Request';
  @override
  String get response => 'Response';
  @override
  String get url => 'URL';
  @override
  String get method => 'Method';
  @override
  String get status => 'Status';
  @override
  String get duration => 'Durasi';
  @override
  String get size => 'Ukuran';
  @override
  String get started => 'Mulai';
  @override
  String get finished => 'Selesai';
  @override
  String get source => 'Ditangkap oleh';
  @override
  String get headers => 'Header';
  @override
  String get body => 'Body';
  @override
  String get noBody => 'Tidak ada body';
  @override
  String get noHeaders => 'Tidak ada header';
  @override
  String get copyCurl => 'Salin sebagai cURL';
  @override
  String get curlCopied => 'cURL tersalin';
  @override
  String get copyUrl => 'Salin URL';
  @override
  String get urlCopied => 'URL tersalin';
  @override
  String get pending => 'Menunggu';
  @override
  String get failed => 'Gagal';
  @override
  String get bodyTruncated => 'Body dipotong';
  @override
  String get headersMaskedNote => 'Header sensitif disamarkan';
  @override
  String get error => 'Error';
  @override
  String get copyBody => 'Salin body';
  @override
  String get bodyCopied => 'Body tersalin';
  @override
  String requestCount(int count) => '$count request';

  @override
  String get logsEmpty => 'Belum ada log.';
  @override
  String get logsSearchHint => 'Cari log';
  @override
  String get allTags => 'Semua tag';
  @override
  String get logsCaptureConsole => 'Tangkap output console';
  @override
  String get logsCaptureConsoleHint =>
      'debugPrint, print, dan error Flutter. Mati secara default, saat mati tidak ada yang disimpan.';
  @override
  String get logsFilters => 'Filter';
  @override
  String get logsMuteHint => 'Sembunyikan: teks atau /regex/ lalu Enter';
  @override
  String get sourceApp => 'Log aplikasi';
  @override
  String get sourceConsole => 'Console';
  @override
  String get sourceFlutterErrors => 'Error Flutter';
  @override
  String get stackTrace => 'Stack trace';
  @override
  String get copyAll => 'Salin semua';
  @override
  String get logsCopied => 'Log tersalin';
  @override
  String get shareAll => 'Bagikan log';
  @override
  String levelName(LogLevel level) => switch (level) {
    LogLevel.verbose => 'Verbose',
    LogLevel.debug => 'Debug',
    LogLevel.info => 'Info',
    LogLevel.warning => 'Peringatan',
    LogLevel.error => 'Error',
  };
  @override
  String logCount(int count) => '$count entri';

  @override
  String get dbTitle => 'Inspektur database';
  @override
  String get dbIntro => 'Lihat database SQLite dan SharedPreferences yang didaftarkan ke db_lens.';
  @override
  String get dbOpenInspector => 'Buka inspektur';
  @override
  String get dbOpenBrowser => 'Buka browser penuh';
  @override
  String get dbHintRegister => 'Kosong? Daftarkan sumber data dulu dengan DbLens.register(...).';

  @override
  String get xrayShowBadges => 'Tampilkan badge ID di layar';
  @override
  String get xrayShowBadgesHint => 'Badge berwarna di setiap widget yang bisa diaksi.';
  @override
  String get xrayRescan => 'Pindai ulang';
  @override
  String get xrayTotal => 'Total';
  @override
  String get xrayHasId => 'Punya ID';
  @override
  String get xrayMissingId => 'Tanpa ID';
  @override
  String get xraySearchHint => 'Cari id, widget, atau label';
  @override
  String get xrayEmpty => 'Widget tidak ditemukan. Nyalakan badge atau pindai ulang.';
  @override
  String get xrayCopyId => 'Salin ID';
  @override
  String get xrayWidget => 'Widget';
  @override
  String get xrayScreen => 'Layar';
  @override
  String get xrayLabel => 'Label';
  @override
  String get xrayIdType => 'Identifier';
  @override
  String get xraySuggested => 'ID usulan';
  @override
  String get xrayBounds => 'Posisi';
  @override
  String get xrayNoId => 'Belum ada identifier. Pakai ID usulan atau jalankan generator.';
  @override
  String xrayCopiedToast(String id) => "'$id' tersalin";
  @override
  String get xrayQuickOn => 'Badge Xray aktif';
  @override
  String get xrayQuickOff => 'Badge Xray mati';
  @override
  String get xrayItemHint => 'Ketuk: nyala/mati badge. Tekan lama: inventaris.';
}

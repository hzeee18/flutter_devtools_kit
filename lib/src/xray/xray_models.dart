import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

/// How a widget is identified.
enum XrayIdType { semantics, valueKey, both, missing }

/// Inventory filter.
enum XrayFilter { all, hasId, missingId }

/// A widget found by a scan.
@immutable
class XrayNode {
  const XrayNode({
    required this.uid,
    required this.widgetType,
    required this.screenName,
    required this.suggestedId,
    required this.bounds,
    required this.depth,
    this.semanticsId,
    this.keyId,
    this.label,
  });

  final String uid;
  final String widgetType;
  final String screenName;

  /// `Semantics(identifier: ...)` value, if any.
  final String? semanticsId;

  /// `ValueKey<String>` value, if any.
  final String? keyId;

  /// Deterministic id proposed for widgets that have none.
  final String suggestedId;

  /// Human readable label (visible text, hint, tooltip, icon).
  final String? label;

  /// Position in the HUD coordinate space.
  final Rect bounds;
  final int depth;

  bool get hasSemantics => semanticsId != null && semanticsId!.trim().isNotEmpty;
  bool get hasKey => keyId != null && keyId!.trim().isNotEmpty;
  bool get hasId => hasSemantics || hasKey;

  XrayIdType get idType {
    if (hasSemantics && hasKey) return XrayIdType.both;
    if (hasSemantics) return XrayIdType.semantics;
    if (hasKey) return XrayIdType.valueKey;
    return XrayIdType.missing;
  }

  /// The id to copy: Semantics first, then key, then the suggestion.
  String get primaryId {
    if (hasSemantics) return semanticsId!.trim();
    if (hasKey) return keyId!.trim();
    return suggestedId;
  }

  String get badgePrefix => switch (idType) {
    XrayIdType.both => 'SEM+KEY',
    XrayIdType.semantics => 'SEM',
    XrayIdType.valueKey => 'KEY',
    XrayIdType.missing => 'MISSING',
  };
}

/// Immutable result of one scan.
@immutable
class XrayScanResult {
  XrayScanResult({required this.scannedAt, required List<XrayNode> nodes})
    : nodes = List<XrayNode>.unmodifiable(nodes);

  factory XrayScanResult.empty() =>
      XrayScanResult(scannedAt: DateTime.fromMillisecondsSinceEpoch(0), nodes: const <XrayNode>[]);

  final DateTime scannedAt;
  final List<XrayNode> nodes;

  int get total => nodes.length;
  int get hasIdCount => nodes.where((n) => n.hasId).length;
  int get missingCount => nodes.where((n) => !n.hasId).length;

  /// Nodes matching [filter] and [query] (id / type / label / screen).
  List<XrayNode> filtered(XrayFilter filter, String query) {
    final q = query.trim().toLowerCase();
    return nodes.where((n) {
      switch (filter) {
        case XrayFilter.all:
          break;
        case XrayFilter.hasId:
          if (!n.hasId) return false;
        case XrayFilter.missingId:
          if (n.hasId) return false;
      }
      if (q.isEmpty) return true;
      return n.primaryId.toLowerCase().contains(q) ||
          n.widgetType.toLowerCase().contains(q) ||
          n.screenName.toLowerCase().contains(q) ||
          (n.label?.toLowerCase().contains(q) ?? false);
    }).toList();
  }
}

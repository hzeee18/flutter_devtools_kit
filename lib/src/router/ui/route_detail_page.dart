import 'package:flutter/material.dart';

import '../../core/devtools_strings.dart';
import '../../core/devtools_theme.dart';
import '../../core/ui/ui.dart';
import '../../core/ui_utils.dart';
import '../../core/value_formatter.dart';
import '../route_entry.dart';

/// Detail of one route event: path / URI, parsed params, arguments / extra.
class RouteDetailPage extends StatelessWidget {
  const RouteDetailPage({super.key, required this.entry});

  final RouteEntry entry;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    return DevtoolsScaffold(
      appBar: DevtoolsAppBar(
        titleWidget: Text(
          entry.name,
          style: t.code.copyWith(fontWeight: FontWeight.w700, fontSize: t.typeScale.title.size),
        ),
        actions: [
          const DevtoolsTypesToggle(),
          DevtoolsIconButton(
            tooltip: s.routerCopyName,
            icon: Icons.label_outline,
            onPressed: () => UiUtils.copy(context, entry.name, s.routerNameCopied),
          ),
          DevtoolsIconButton(
            tooltip: s.routerCopyEntry,
            icon: Icons.copy,
            onPressed: () => UiUtils.copy(context, entry.toText(), s.routerEntryCopied),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.all(t.spacing.md),
        children: [
          // Paths, URIs and route names: monospace. Labels, times: UI font.
          DevtoolsKeyValueRow(label: s.routerRoute, value: entry.name, bold: true),
          DevtoolsKeyValueRow(label: s.routerLocation, value: entry.location ?? '-'),
          DevtoolsKeyValueRow(
            label: s.routerEvent,
            value: s.routerEventName(entry.type),
            mono: false,
          ),
          DevtoolsKeyValueRow(label: s.routerDepthLabel, value: '${entry.depth}', mono: false),
          DevtoolsKeyValueRow(
            label: s.routerTime,
            value: UiUtils.formatTime(entry.timestamp),
            mono: false,
          ),
          DevtoolsKeyValueRow(label: s.routerPrevious, value: entry.previousName ?? '-'),
          DevtoolsKeyValueRow(label: s.routerNavigator, value: entry.navigator),
          DevtoolsKeyValueRow(label: s.source, value: entry.source.name, mono: false),
          if (entry.routeType != null)
            DevtoolsKeyValueRow(label: s.routerRouteType, value: entry.routeType!),
          SizedBox(height: t.spacing.sm),
          const DevtoolsDivider(),
          if (!entry.hasValues)
            Padding(
              padding: EdgeInsets.symmetric(vertical: t.spacing.md),
              child: Text(s.routerNoValues, style: t.body.copyWith(color: t.textMuted)),
            ),
          if (entry.pathParams.isNotEmpty)
            _ParamsSection(
              key: const ValueKey<String>('devtools_router_path_params'),
              title: s.routerPathParams,
              params: entry.pathParams,
              types: entry.paramTypes,
            ),
          if (entry.queryParams.isNotEmpty)
            _ParamsSection(
              key: const ValueKey<String>('devtools_router_query_params'),
              title: s.routerQueryParams,
              params: entry.queryParams,
              types: entry.paramTypes,
            ),
          if (entry.argumentsValue != null)
            _JsonSection(
              key: const ValueKey<String>('devtools_router_arguments'),
              title: s.routerArguments,
              value: entry.argumentsValue!,
            ),
          if (entry.extraValue != null)
            _JsonSection(
              key: const ValueKey<String>('devtools_router_extra'),
              title: s.routerExtra,
              value: entry.extraValue!,
            ),
        ],
      ),
    );
  }
}

class _ParamsSection extends StatelessWidget {
  const _ParamsSection({super.key, required this.title, required this.params, required this.types});

  final String title;
  final Map<String, String> params;
  final Map<String, String> types;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DevtoolsSectionHeader(title: title),
        for (final e in params.entries)
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.spacing.xs / 2),
            child: DevtoolsTypedRow(
              keyText: e.key,
              valueText: e.value,
              type: types[e.key] ?? 'String',
            ),
          ),
        SizedBox(height: t.spacing.sm),
      ],
    );
  }
}

/// Collapsible pretty-JSON block (open by default, tap the title to fold).
class _JsonSection extends StatefulWidget {
  const _JsonSection({super.key, required this.title, required this.value});

  final String title;
  final FormattedValue value;

  @override
  State<_JsonSection> createState() => _JsonSectionState();
}

class _JsonSectionState extends State<_JsonSection> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _open = !_open),
          child: DevtoolsSectionHeader(
            title: widget.title,
            trailing: Icon(
              _open ? Icons.expand_less : Icons.expand_more,
              size: t.sizes.iconMd,
              color: t.textMuted,
            ),
          ),
        ),
        if (_open)
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(t.spacing.md),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(t.radius.md),
              border: Border.all(color: t.border),
            ),
            child: DevtoolsValueView(value: widget.value),
          ),
        SizedBox(height: t.spacing.sm),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../app_info.dart';
import '../models/usage_data.dart';
import 'widgets.dart';

class AppsPage extends StatefulWidget {
  const AppsPage({
    super.key,
    required this.data,
    required this.onCategoryChanged,
  });

  final UsageData data;
  final Future<void> Function(String app, String category) onCategoryChanged;

  @override
  State<AppsPage> createState() => _AppsPageState();
}

class _AppsPageState extends State<AppsPage> {
  final _search = TextEditingController();
  String _filter = 'All';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final data = widget.data;
    final q = _search.text.trim().toLowerCase();
    final items = data.apps.where((e) {
      final okCat = _filter == 'All' || data.catOf(e.key) == _filter;
      final okQuery = q.isEmpty ||
          displayName(e.key).toLowerCase().contains(q) ||
          e.key.toLowerCase().contains(q);
      return okCat && okQuery;
    }).toList();
    final max = data.apps.isEmpty ? 1.0 : data.apps.first.value.toDouble();

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 28),
      child: Column(
        children: [
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: cs.surfaceContainerLow,
              hintText: 'Search apps',
              prefixIcon: const Icon(Icons.search_rounded),
              contentPadding:
                  const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final c in ['All', ...categories])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c),
                      avatar: c == 'All'
                          ? null
                          : Icon(categoryIcon(c),
                              size: 16, color: categoryColor(c)),
                      selected: _filter == c,
                      onSelected: (_) => setState(() => _filter = c),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Panel(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: items.isEmpty
                  ? Center(
                      child: Text('No apps match.',
                          style: TextStyle(color: cs.onSurfaceVariant)),
                    )
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        indent: 20,
                        endIndent: 20,
                        color: cs.outlineVariant.withOpacity(0.4),
                      ),
                      itemBuilder: (context, i) {
                        final e = items[i];
                        final cat = data.catOf(e.key);
                        final color = categoryColor(cat);
                        final share = data.total == 0
                            ? 0
                            : (e.value * 100 / data.total).round();
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 10),
                          child: Row(
                            children: [
                              AppAvatar(app: e.key, color: color, size: 40),
                              const SizedBox(width: 14),
                              SizedBox(
                                width: 190,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(displayName(e.key),
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600)),
                                    Text(e.key,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: cs.onSurfaceVariant)),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    minHeight: 8,
                                    value: e.value / max,
                                    color: color,
                                    backgroundColor: color.withOpacity(0.15),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              SizedBox(
                                width: 76,
                                child: Text(fmtDuration(e.value),
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                              ),
                              SizedBox(
                                width: 48,
                                child: Text('$share%',
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                        color: cs.onSurfaceVariant)),
                              ),
                              const SizedBox(width: 12),
                              PopupMenuButton<String>(
                                tooltip: 'Change category',
                                onSelected: (c) =>
                                    widget.onCategoryChanged(e.key, c),
                                itemBuilder: (_) => [
                                  for (final c in categories)
                                    PopupMenuItem(
                                      value: c,
                                      child: Row(children: [
                                        Icon(categoryIcon(c),
                                            size: 18, color: categoryColor(c)),
                                        const SizedBox(width: 10),
                                        Text(c),
                                      ]),
                                    ),
                                ],
                                child: Chip(
                                  visualDensity: VisualDensity.compact,
                                  avatar: Icon(categoryIcon(cat),
                                      size: 16, color: color),
                                  label: Text(cat),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

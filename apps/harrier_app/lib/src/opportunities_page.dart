import 'package:harrier_store/harrier_store.dart';
import 'package:material_ui/material_ui.dart';

import 'open_link.dart';
import 'opportunity_details.dart';
import 'opportunity_filter.dart';
import 'widgets.dart';

/// The opportunities of one status, best score first, with the selected one beside the list.
class OpportunitiesPage extends StatefulWidget {
  const OpportunitiesPage({
    super.key,
    required this.store,
    required this.sourceNames,
    required this.cutoffScore,
    required this.openLink,
    required this.revision,
    required this.onReload,
  });

  final OpportunityStore store;
  final Map<String, String> sourceNames;
  final int cutoffScore;
  final OpenLink openLink;

  /// Reads the history again when it changes.
  final int revision;
  final VoidCallback onReload;

  /// Most opportunities read at once, the newest ones.
  static const limit = 500;

  @override
  State<OpportunitiesPage> createState() => _OpportunitiesPageState();
}

class _OpportunitiesPageState extends State<OpportunitiesPage> {
  OpportunityStatus _status = OpportunityStatus.newItem;
  ListFilter _filter = const ListFilter();
  String? _selected;

  List<StoredOpportunity> _items = const [];
  Map<OpportunityStatus, int> _totals = const {};

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(OpportunitiesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _read();
  }

  void _read() {
    _items = widget.store.latest(_status, limit: OpportunitiesPage.limit);
    final totals = <OpportunityStatus, int>{};
    for (final counts in widget.store.counts().values) {
      counts.forEach((status, count) => totals[status] = (totals[status] ?? 0) + count);
    }
    _totals = totals;
  }

  void _show(OpportunityStatus status) => setState(() {
    _status = status;
    _selected = null;
    _read();
  });

  /// Moves [item] to [status], selects the next one and offers to undo.
  void _mark(StoredOpportunity item, OpportunityStatus status) {
    final visible = filterAndSort(_items, _filter);
    final index = visible.indexWhere((other) => other.hash == item.hash);
    final next = visible.elementAtOrNull(index + 1) ?? (index > 0 ? visible[index - 1] : null);
    setState(() {
      widget.store.setStatus(item.hash, status);
      _selected = next?.hash;
      _read();
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          width: 420,
          behavior: SnackBarBehavior.floating,
          content: Text('Moved to ${status.label}.'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              if (!mounted) return;
              setState(() {
                widget.store.setStatus(item.hash, item.status);
                _status = item.status;
                _selected = item.hash;
                _read();
              });
            },
          ),
        ),
      );
  }

  Future<void> _open(Uri url) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await widget.openLink(url)) {
      messenger.showSnackBar(SnackBar(content: Text('Could not open $url')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = filterAndSort(_items, _filter);
    final selected = visible.where((item) => item.hash == _selected).firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Opportunities'),
        actions: [
          IconButton(tooltip: 'Reload', icon: const Icon(Icons.refresh), onPressed: widget.onReload),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: _filters()),
          const Divider(height: 1),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final list = _list(visible);
                final details = selected == null
                    ? const Message('Select an opportunity to read it.')
                    : OpportunityDetails(
                        key: ValueKey(selected.hash),
                        item: selected,
                        sourceName: _sourceName(selected.opportunity.source),
                        cutoffScore: widget.cutoffScore,
                        onOpen: () => _open(selected.opportunity.url),
                        onMark: (status) => _mark(selected, status),
                      );
                if (constraints.maxWidth >= 900) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 5, child: list),
                      const VerticalDivider(width: 1),
                      Expanded(flex: 6, child: details),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: list),
                    const Divider(height: 1),
                    Expanded(child: details),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _sourceName(String id) => widget.sourceNames[id] ?? id;

  Widget _filters() {
    final sources = {for (final item in _items) item.opportunity.source}.toList()
      ..sort((a, b) => _sourceName(a).compareTo(_sourceName(b)));
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final status in OpportunityStatus.values)
          ChoiceChip(
            key: Key('status-${status.key}'),
            label: Text('${status.label} ${_totals[status] ?? 0}'),
            showCheckmark: false,
            selected: _status == status,
            onSelected: (_) => _show(status),
          ),
        FilterChip(
          key: const Key('cutoff-filter'),
          label: Text('${widget.cutoffScore} or more'),
          tooltip: 'Only scores that reach the cutoff',
          selected: _filter.minScore != null,
          onSelected: (on) =>
              setState(() => _filter = _filter.copyWith(minScore: () => on ? widget.cutoffScore : null)),
        ),
        DropdownButton<String?>(
          key: const Key('source-filter'),
          value: sources.contains(_filter.source) ? _filter.source : null,
          items: [
            const DropdownMenuItem(child: Text('All sources')),
            for (final id in sources) DropdownMenuItem(value: id, child: Text(_sourceName(id))),
          ],
          onChanged: (id) => setState(() => _filter = _filter.copyWith(source: () => id)),
        ),
        SizedBox(
          width: 240,
          child: TextField(
            key: const Key('search'),
            decoration: const InputDecoration(
              isDense: true,
              prefixIcon: Icon(Icons.search),
              hintText: 'Search title, company or skill',
              border: OutlineInputBorder(),
            ),
            onChanged: (text) => setState(() => _filter = _filter.copyWith(query: text)),
          ),
        ),
      ],
    );
  }

  Widget _list(List<StoredOpportunity> visible) {
    if (visible.isEmpty) {
      return Message(
        _items.isEmpty
            ? 'Nothing here. "harrier run" collects new opportunities every day.'
            : 'Nothing matches these filters.',
      );
    }
    final more = (_totals[_status] ?? 0) > _items.length;
    return ListView.builder(
      itemCount: visible.length + (more ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == visible.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Only the newest ${OpportunitiesPage.limit} are shown.', textAlign: TextAlign.center),
          );
        }
        final item = visible[index];
        final opportunity = item.opportunity;
        return ListTile(
          key: ValueKey(item.hash),
          selected: item.hash == _selected,
          selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
          selectedColor: Theme.of(context).colorScheme.onSecondaryContainer,
          leading: ScoreBadge(score: item.score, cutoff: widget.cutoffScore),
          title: Text(opportunity.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            [
              ?opportunity.organization,
              _sourceName(opportunity.source),
              if (opportunity.pay case final pay?) '$pay',
            ].join('  ·  '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Text(day(publishedOrSeen(item)), style: Theme.of(context).textTheme.bodySmall),
          onTap: () => setState(() => _selected = item.hash),
        );
      },
    );
  }
}

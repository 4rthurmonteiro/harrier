import 'package:harrier_store/harrier_store.dart';
import 'package:material_ui/material_ui.dart';

import 'opportunity_filter.dart';
import 'score_chart.dart';

/// The history at a glance: how many in each status, the scores waiting and how each source is doing.
class OverviewPage extends StatefulWidget {
  const OverviewPage({
    super.key,
    required this.store,
    required this.sourceNames,
    required this.cutoffScore,
    required this.revision,
    required this.onReload,
  });

  final OpportunityStore store;
  final Map<String, String> sourceNames;
  final int cutoffScore;

  /// Reads the history again when it changes.
  final int revision;
  final VoidCallback onReload;

  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  Map<String, Map<OpportunityStatus, int>> _counts = const {};
  Map<String, SourceRun> _runs = const {};
  List<int> _scores = const [];

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(OverviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _read();
  }

  void _read() {
    _counts = widget.store.counts();
    _runs = widget.store.sourceRuns();
    _scores = widget.store.scores(OpportunityStatus.newItem);
  }

  int _total(OpportunityStatus status) => _counts.values.fold(0, (sum, counts) => sum + (counts[status] ?? 0));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reaching = _scores.where((score) => score >= widget.cutoffScore).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Overview'),
        actions: [
          IconButton(tooltip: 'Reload', icon: const Icon(Icons.refresh), onPressed: widget.onReload),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _Figure('Waiting', _total(OpportunityStatus.newItem)),
              _Figure('Waiting, ${widget.cutoffScore} or more', reaching),
              _Figure('Emailed', _total(OpportunityStatus.sent)),
              _Figure('Applied', _total(OpportunityStatus.applied)),
              _Figure('Dismissed', _total(OpportunityStatus.dismissed)),
            ],
          ),
          const SizedBox(height: 32),
          Text('Scores of the opportunities waiting', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          if (_scores.isEmpty)
            const Text('Nothing scored is waiting. See docs/SCORING.md to turn scoring on.')
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ScoreChart(scores: _scores, cutoff: widget.cutoffScore),
            ),
          const SizedBox(height: 32),
          Text('Sources', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          for (final MapEntry(key: id, value: name) in widget.sourceNames.entries)
            _SourceRow(name: name, run: _runs[id], counts: _counts[id] ?? const {}),
        ],
      ),
    );
  }
}

/// A number with its label.
class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value);

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 168,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(12)),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text('$value', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

/// How the last fetch of a source went, and how much of what it brings passes the filter.
class _SourceRow extends StatelessWidget {
  const _SourceRow({required this.name, required this.run, required this.counts});

  final String name;
  final SourceRun? run;
  final Map<OpportunityStatus, int> counts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final total = counts.values.fold(0, (sum, count) => sum + count);
    final passed = total - (counts[OpportunityStatus.filtered] ?? 0);
    final (icon, color, last) = switch (run) {
      null => (Icons.schedule, colors.onSurfaceVariant, 'Never run'),
      final run when run.ok => (
        Icons.check_circle_outline,
        colors.primary,
        'Worked on ${_when(run.ranAt)}: ${run.fetched} fetched, ${run.added} new',
      ),
      final run => (Icons.error_outline, colors.error, 'Failed on ${_when(run.ranAt)}: ${run.error}'),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: theme.textTheme.bodyLarge),
                Text(last, style: theme.textTheme.bodySmall, maxLines: 3, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: 24),
          SizedBox(
            width: 200,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$passed of $total passed the filter', style: theme.textTheme.bodySmall),
                const SizedBox(height: 6),
                ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: total == 0 ? 0 : passed / total,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                    backgroundColor: colors.primaryContainer,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _when(DateTime time) {
    final local = time.toLocal();
    return '${day(local)} at ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}

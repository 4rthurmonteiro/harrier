import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_store/harrier_store.dart';
import 'package:material_ui/material_ui.dart';

import 'opportunity_filter.dart';
import 'widgets.dart';

/// One opportunity in full: why it scored so, its facts, the text and what to do with it.
class OpportunityDetails extends StatelessWidget {
  const OpportunityDetails({
    super.key,
    required this.item,
    required this.sourceName,
    required this.cutoffScore,
    required this.onOpen,
    required this.onMark,
  });

  final StoredOpportunity item;
  final String sourceName;
  final int cutoffScore;
  final VoidCallback onOpen;
  final ValueChanged<OpportunityStatus> onMark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final opportunity = item.opportunity;
    final description = opportunity.description?.trim() ?? '';
    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ScoreBadge(score: item.score, cutoff: cutoffScore, size: 56),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(opportunity.title, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text([?opportunity.organization, 'via $sourceName'].join(', '), style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
          if (item.scoreReason case final reason?) ...[
            const SizedBox(height: 16),
            Text(reason.replaceAll('`', ''), style: theme.textTheme.bodyLarge),
          ],
          const SizedBox(height: 16),
          _actions(),
          const SizedBox(height: 20),
          Wrap(
            spacing: 32,
            runSpacing: 12,
            children: [
              for (final (label, value) in _facts(opportunity))
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    Text(value, style: theme.textTheme.bodyMedium),
                  ],
                ),
            ],
          ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Divider(height: 1)),
          Text(
            description.isEmpty ? 'The source gives no description. Open the posting to read it.' : description,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _actions() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      FilledButton.icon(onPressed: onOpen, icon: const Icon(Icons.open_in_new), label: const Text('Open posting')),
      if (item.status != OpportunityStatus.applied)
        OutlinedButton.icon(
          onPressed: () => onMark(OpportunityStatus.applied),
          icon: const Icon(Icons.check),
          label: const Text('I applied'),
        ),
      if (item.status != OpportunityStatus.dismissed)
        OutlinedButton.icon(
          onPressed: () => onMark(OpportunityStatus.dismissed),
          icon: const Icon(Icons.close),
          label: const Text('Dismiss'),
        ),
      if (item.status != OpportunityStatus.newItem)
        TextButton.icon(
          onPressed: () => onMark(OpportunityStatus.newItem),
          icon: const Icon(Icons.undo),
          label: const Text('Back to waiting'),
        ),
    ],
  );

  List<(String, String)> _facts(Opportunity opportunity) => [
    if (opportunity.location case final location?) ('Location', location),
    if (opportunity.workModel != WorkModel.unknown) ('Work model', _capital(opportunity.workModel.name)),
    if (opportunity.contractType != ContractType.unknown)
      (
        'Contract',
        switch (opportunity.contractType) {
          ContractType.clt || ContractType.pj => opportunity.contractType.name.toUpperCase(),
          final type => _capital(type.name),
        },
      ),
    if (opportunity.pay case final pay?) ('Pay', '$pay'),
    if (opportunity.deadline case final deadline?)
      (opportunity.isClosedAt(DateTime.now()) ? 'Closed on' : 'Apply by', day(deadline)),
    if (opportunity.publishedAt case final published?) ('Published', day(published)),
    ('First seen', day(item.firstSeen.toLocal())),
  ];

  static String _capital(String text) => '${text[0].toUpperCase()}${text.substring(1)}';
}

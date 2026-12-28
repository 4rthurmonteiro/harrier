import 'package:harrier_store/harrier_store.dart';
import 'package:material_ui/material_ui.dart';

/// How a status is called on screen.
extension StatusLabel on OpportunityStatus {
  String get label => switch (this) {
    OpportunityStatus.newItem => 'Waiting',
    OpportunityStatus.sent => 'Emailed',
    OpportunityStatus.applied => 'Applied',
    OpportunityStatus.dismissed => 'Dismissed',
    OpportunityStatus.filtered => 'Filtered out',
  };
}

/// A score in a rounded square, filled when it reaches the cutoff.
class ScoreBadge extends StatelessWidget {
  const ScoreBadge({super.key, required this.score, required this.cutoff, this.size = 44});

  final int? score;
  final int cutoff;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final value = score;
    final reaches = value != null && value >= cutoff;
    return Tooltip(
      message: switch (value) {
        null => 'Not scored',
        _ when reaches => 'Reaches the cutoff of $cutoff',
        _ => 'Below the cutoff of $cutoff',
      },
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: reaches ? colors.primary : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(size / 4),
        ),
        child: Text(
          value == null ? '?' : '$value',
          style: TextStyle(
            color: reaches ? colors.onPrimary : colors.onSurfaceVariant,
            fontSize: size * 0.4,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// A centered message, for empty pages.
class Message extends StatelessWidget {
  const Message(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
    ),
  );
}

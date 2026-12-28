import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// How many scores fall in each band of ten, from `0 to 9` up to `90 to 100`.
List<int> scoreBands(Iterable<int> scores) {
  final bands = List.filled(10, 0);
  for (final score in scores) {
    bands[min(9, score ~/ 10)]++;
  }
  return bands;
}

/// Columns with how many opportunities got each score, in bands of ten.
///
/// Bands that reach the cutoff are in the accent color, the others are gray,
/// and a dashed line marks the cutoff itself.
class ScoreChart extends StatelessWidget {
  const ScoreChart({super.key, required this.scores, required this.cutoff});

  final List<int> scores;
  final int cutoff;

  static const _axisHeight = 24.0;
  static const _labelHeight = 40.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bands = scoreBands(scores);
    final highest = bands.reduce(max);
    final small = theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant);
    return SizedBox(
      height: 220,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final plotHeight = constraints.maxHeight - _axisHeight - _labelHeight;
          final cutoffX = constraints.maxWidth * cutoff / 100;
          final labelOnLeft = cutoff > 70;
          return Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, count) in bands.indexed)
                    Expanded(
                      child: Tooltip(
                        message: '${_band(index)}: $count',
                        excludeFromSemantics: true,
                        child: Semantics(
                          container: true,
                          label: 'Score ${_band(index)}: $count',
                          excludeSemantics: true,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (count > 0) Text('$count', style: theme.textTheme.labelMedium),
                              const SizedBox(height: 2),
                              Container(
                                width: 24,
                                height: highest == 0 ? 0 : plotHeight * count / highest,
                                decoration: BoxDecoration(
                                  // A band counts as reaching when all of it does.
                                  color: index * 10 >= cutoff ? colors.primary : colors.outlineVariant,
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                ),
                              ),
                              Container(height: 1, color: colors.outlineVariant),
                              SizedBox(
                                height: _axisHeight - 1,
                                child: Center(child: Text(_band(index), style: small)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Positioned(
                left: cutoffX - 1,
                top: 0,
                bottom: _axisHeight,
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _DashedLine(colors.onSurfaceVariant),
                    size: const Size(1.5, double.infinity),
                  ),
                ),
              ),
              Positioned(
                left: labelOnLeft ? null : cutoffX + 6,
                right: labelOnLeft ? constraints.maxWidth - cutoffX + 6 : null,
                top: 0,
                child: IgnorePointer(child: Text('Cutoff $cutoff', style: small)),
              ),
            ],
          );
        },
      ),
    );
  }

  static String _band(int index) => index == 9 ? '90 to 100' : '${index * 10} to ${index * 10 + 9}';
}

class _DashedLine extends CustomPainter {
  const _DashedLine(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    for (var y = 0.0; y < size.height; y += 10) {
      canvas.drawLine(Offset(0, y), Offset(0, min(y + 6, size.height)), paint);
    }
  }

  @override
  bool shouldRepaint(_DashedLine oldDelegate) => oldDelegate.color != color;
}

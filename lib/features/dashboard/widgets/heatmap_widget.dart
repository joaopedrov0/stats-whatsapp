import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

class WeekdayHourHeatmap extends StatelessWidget {
  const WeekdayHourHeatmap({
    super.key,
    required this.matrix,
    required this.maxValue,
  });

  /// Matriz 7x24: `[weekdayIndex (0=Seg..6=Dom)][hour (0..23)]`.
  final List<List<int>> matrix;
  final int maxValue;

  static const _weekdayLabels = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final emptyColor = colorScheme.surfaceContainerHighest.withValues(alpha: 0.45);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cabeçalho de horas
              Row(
                children: [
                  const SizedBox(width: 40),
                  for (var h = 0; h < 24; h++)
                    SizedBox(
                      width: 24,
                      child: Center(
                        child: Text(
                          h % 2 == 0 ? '${h}h' : '',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                color: colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              // Linhas de dias da semana
              for (var d = 0; d < 7; d++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 40,
                        child: Text(
                          _weekdayLabels[d],
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                      for (var h = 0; h < 24; h++)
                        _buildCell(
                          context,
                          dayLabel: _weekdayLabels[d],
                          hour: h,
                          count: matrix[d][h],
                          emptyColor: emptyColor,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Text(
              'Menos',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(width: 8),
            for (final level in [0.0, 0.25, 0.5, 0.75, 1.0])
              Container(
                width: 16,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: level == 0
                      ? emptyColor
                      : AppTheme.whatsappTeal.withValues(alpha: 0.2 + level * 0.8),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            const SizedBox(width: 8),
            Text(
              'Mais ($maxValue msgs)',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCell(
    BuildContext context, {
    required String dayLabel,
    required int hour,
    required int count,
    required Color emptyColor,
  }) {
    final intensity = maxValue == 0 ? 0.0 : (count / maxValue).clamp(0.0, 1.0);
    final cellColor = count == 0
        ? emptyColor
        : AppTheme.whatsappTeal.withValues(alpha: 0.18 + intensity * 0.82);

    return Tooltip(
      message: '$dayLabel, ${hour.toString().padLeft(2, '0')}h: $count mensagens',
      child: Container(
        width: 20,
        height: 20,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: cellColor,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }
}

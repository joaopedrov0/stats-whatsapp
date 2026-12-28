import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../analytics/models/chat_statistics.dart';
import 'heatmap_widget.dart';
import 'section_card.dart';

class PatternsTab extends StatelessWidget {
  const PatternsTab({
    super.key,
    required this.stats,
  });

  final ChatStatistics stats;

  static const _weekdayShort = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

  @override
  Widget build(BuildContext context) {
    if (stats.totalMessages == 0) {
      return const EmptyStatsPlaceholder();
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        SectionCard(
          title: 'Mapa de Calor: Dia da Semana × Hora do Dia',
          subtitle: 'Passe o mouse ou toque em cada bloco para ver o volume exato de mensagens',
          child: WeekdayHourHeatmap(
            matrix: stats.weekdayHourHeatmap,
            maxValue: stats.heatmapMaxValue,
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final hourlyCard = SectionCard(
              title: 'Atividade por Hora do Dia (0h – 23h)',
              subtitle:
                  'Pico às ${stats.mostActiveHour.toString().padLeft(2, '0')}h '
                  '(${stats.mostActiveHourCount} msgs)',
              child: SizedBox(
                height: 260,
                child: _buildHourlyChart(context),
              ),
            );

            final weekdayCard = SectionCard(
              title: 'Atividade por Dia da Semana',
              subtitle:
                  'Mais ativo: ${_weekdayShort[stats.mostActiveWeekday - 1]} '
                  '(${stats.mostActiveWeekdayCount} msgs)',
              child: SizedBox(
                height: 260,
                child: _buildWeekdayChart(context),
              ),
            );

            if (constraints.maxWidth >= 920) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: hourlyCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 4, child: weekdayCard),
                ],
              );
            }
            return Column(
              children: [
                hourlyCard,
                const SizedBox(height: 16),
                weekdayCard,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildHourlyChart(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final maxVal = stats.messagesByHour.fold<int>(0, math.max);
    final maxY = math.max(4.0, (maxVal * 1.18).ceilToDouble());

    return BarChart(
      BarChartData(
        maxY: maxY,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              getTitlesWidget: (v, _) => Text(
                v.toInt().toString(),
                style: TextStyle(fontSize: 10, color: colorScheme.onSurfaceVariant),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final h = value.toInt();
                if (h % 3 != 0) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    '${h}h',
                    style: TextStyle(
                      fontSize: 10,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, _, rod, _) => BarTooltipItem(
              '${group.x.toString().padLeft(2, '0')}h: ${rod.toY.toInt()} msgs',
              const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        ),
        barGroups: [
          for (var h = 0; h < 24; h++)
            BarChartGroupData(
              x: h,
              barRods: [
                BarChartRodData(
                  toY: stats.messagesByHour[h].toDouble(),
                  width: 9,
                  color: h == stats.mostActiveHour
                      ? const Color(0xFFF59E0B)
                      : AppTheme.whatsappTeal,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildWeekdayChart(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final maxVal = stats.messagesByWeekday.fold<int>(0, math.max);
    final maxY = math.max(4.0, (maxVal * 1.18).ceilToDouble());

    return BarChart(
      BarChartData(
        maxY: maxY,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              getTitlesWidget: (v, _) => Text(
                v.toInt().toString(),
                style: TextStyle(fontSize: 10, color: colorScheme.onSurfaceVariant),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= 7) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    _weekdayShort[idx],
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, _, rod, _) => BarTooltipItem(
              '${_weekdayShort[group.x]}: ${rod.toY.toInt()} msgs',
              const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        ),
        barGroups: [
          for (var d = 0; d < 7; d++)
            BarChartGroupData(
              x: d,
              barRods: [
                BarChartRodData(
                  toY: stats.messagesByWeekday[d].toDouble(),
                  width: 22,
                  color: (d + 1) == stats.mostActiveWeekday
                      ? const Color(0xFF3B82F6)
                      : AppTheme.whatsappTeal,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

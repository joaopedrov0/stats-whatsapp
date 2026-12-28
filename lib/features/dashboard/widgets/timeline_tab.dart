import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../analytics/models/analytics_filter.dart';
import '../../analytics/models/chat_statistics.dart';
import 'section_card.dart';

class TimelineTab extends StatefulWidget {
  const TimelineTab({
    super.key,
    required this.stats,
    required this.granularity,
    required this.onGranularityChanged,
  });

  final ChatStatistics stats;
  final TimeGranularity granularity;
  final ValueChanged<TimeGranularity> onGranularityChanged;

  @override
  State<TimelineTab> createState() => _TimelineTabState();
}

class _TimelineTabState extends State<TimelineTab> {
  final Set<String> _visibleParticipants = <String>{};
  bool _initializedParticipants = false;
  bool _curvedLines = false;

  @override
  void initState() {
    super.initState();
    _syncDefaultParticipants();
  }

  @override
  void didUpdateWidget(covariant TimelineTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final available = widget.stats.participants.map((p) => p.name).toSet();
    _visibleParticipants.removeWhere((p) => !available.contains(p));
    if (_visibleParticipants.isEmpty && available.isNotEmpty) {
      _initializedParticipants = false;
      _syncDefaultParticipants();
    }
  }

  void _syncDefaultParticipants() {
    if (_initializedParticipants) return;
    _visibleParticipants
      ..clear()
      ..addAll(widget.stats.participants.take(5).map((p) => p.name));
    _initializedParticipants = true;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.stats.totalMessages == 0) {
      return const EmptyStatsPlaceholder();
    }

    final series = widget.stats.seriesFor(widget.granularity);
    final participants = widget.stats.participants;
    final granularityLabel = switch (widget.granularity) {
      TimeGranularity.day => 'por dia',
      TimeGranularity.week => 'por semana',
      TimeGranularity.month => 'por mês',
    };

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Controles de granularidade e estilo de curva
        Wrap(
          spacing: 12,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<TimeGranularity>(
              segments: const [
                ButtonSegment(
                  value: TimeGranularity.day,
                  label: Text('Por Dia'),
                  icon: Icon(Icons.today_rounded, size: 18),
                ),
                ButtonSegment(
                  value: TimeGranularity.week,
                  label: Text('Por Semana'),
                  icon: Icon(Icons.view_week_rounded, size: 18),
                ),
                ButtonSegment(
                  value: TimeGranularity.month,
                  label: Text('Por Mês'),
                  icon: Icon(Icons.calendar_month_rounded, size: 18),
                ),
              ],
              selected: {widget.granularity},
              onSelectionChanged: (s) => widget.onGranularityChanged(s.first),
            ),
            FilterChip(
              label: const Text('Linhas suavizadas'),
              selected: _curvedLines,
              onSelected: (v) => setState(() => _curvedLines = v),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Gráfico 1: Frequência total do grupo
        SectionCard(
          title: 'Frequência de Mensagens no Grupo ($granularityLabel)',
          subtitle: '${series.length} ${_periodUnit(series.length)} no intervalo analisado',
          child: SizedBox(
            height: 290,
            child: series.length <= 1
                ? _buildSingleBucketBarChart(context, series)
                : _buildTotalLineChart(context, series),
          ),
        ),
        const SizedBox(height: 16),

        // Gráfico 2: Frequência por pessoa (múltiplas linhas)
        SectionCard(
          title: 'Frequência de Mensagens por Pessoa ($granularityLabel)',
          subtitle:
              'Uma linha por participante. Toque nos chips abaixo para mostrar ou ocultar pessoas.',
          trailing: Wrap(
            spacing: 6,
            children: [
              OutlinedButton(
                onPressed: () {
                  setState(() {
                    _visibleParticipants
                      ..clear()
                      ..addAll(participants.take(5).map((p) => p.name));
                  });
                },
                child: const Text('Top 5'),
              ),
              if (participants.length > 5)
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _visibleParticipants
                        ..clear()
                        ..addAll(participants.take(10).map((p) => p.name));
                    });
                  },
                  child: const Text('Top 10'),
                ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < participants.length; i++)
                    _buildParticipantChip(
                      participants[i],
                      AppTheme.participantColor(i),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              if (_visibleParticipants.isEmpty)
                const SizedBox(
                  height: 160,
                  child: Center(
                    child: Text('Selecione ao menos um participante acima.'),
                  ),
                )
              else
                SizedBox(
                  height: 320,
                  child: series.length <= 1
                      ? _buildSingleBucketPerUserBarChart(context, series, participants)
                      : _buildPerUserLineChart(context, series, participants),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildParticipantChip(ParticipantStats p, Color color) {
    final selected = _visibleParticipants.contains(p.name);
    return FilterChip(
      selected: selected,
      showCheckmark: false,
      avatar: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.35),
          shape: BoxShape.circle,
        ),
      ),
      label: Text('${p.name} (${p.messageCount})'),
      onSelected: (isSelected) {
        setState(() {
          if (isSelected) {
            _visibleParticipants.add(p.name);
          } else {
            _visibleParticipants.remove(p.name);
          }
        });
      },
    );
  }

  Widget _buildTotalLineChart(BuildContext context, List<TimeBucketStat> series) {
    final colorScheme = Theme.of(context).colorScheme;
    final maxVal = series.fold<int>(0, (m, e) => math.max(m, e.total));
    final maxY = math.max(4.0, (maxVal * 1.15).ceilToDouble());
    final yInterval = _niceInterval(maxY);
    final xInterval = _xLabelInterval(series.length);

    final spots = [
      for (var i = 0; i < series.length; i++)
        FlSpot(i.toDouble(), series[i].total.toDouble()),
    ];

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (series.length - 1).toDouble(),
        minY: 0,
        maxY: maxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: yInterval,
          getDrawingHorizontalLine: (_) => FlLine(
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              interval: yInterval,
              getTitlesWidget: (value, meta) {
                if (value == meta.max && value % yInterval != 0) {
                  return const SizedBox.shrink();
                }
                return Text(
                  value.toInt().toString(),
                  style: TextStyle(
                    fontSize: 11,
                    color: colorScheme.onSurfaceVariant,
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: xInterval,
              getTitlesWidget: (value, meta) {
                final idx = value.round();
                if (idx < 0 || idx >= series.length) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  space: 8,
                  child: Text(
                    _formatBucketShort(series[idx].bucketStart),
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
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final idx = spot.x.round().clamp(0, series.length - 1);
                final bucket = series[idx];
                return LineTooltipItem(
                  '${_formatBucketFull(bucket.bucketStart)}\n${bucket.total} mensagens',
                  const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                );
              }).toList();
            },
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: _curvedLines,
            preventCurveOverShooting: true,
            color: AppTheme.whatsappTeal,
            barWidth: 2.5,
            dotData: FlDotData(show: series.length <= 25),
            belowBarData: BarAreaData(
              show: true,
              color: AppTheme.whatsappTeal.withValues(alpha: 0.16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPerUserLineChart(
    BuildContext context,
    List<TimeBucketStat> series,
    List<ParticipantStats> participants,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final selectedIndices = <int>[
      for (var i = 0; i < participants.length; i++)
        if (_visibleParticipants.contains(participants[i].name)) i,
    ];

    var maxVal = 0;
    for (final bucket in series) {
      for (final idx in selectedIndices) {
        final c = bucket.countFor(participants[idx].name);
        if (c > maxVal) maxVal = c;
      }
    }

    final maxY = math.max(4.0, (maxVal * 1.15).ceilToDouble());
    final yInterval = _niceInterval(maxY);
    final xInterval = _xLabelInterval(series.length);

    final lines = <LineChartBarData>[];
    for (final pIdx in selectedIndices) {
      final name = participants[pIdx].name;
      final color = AppTheme.participantColor(pIdx);
      lines.add(
        LineChartBarData(
          spots: [
            for (var i = 0; i < series.length; i++)
              FlSpot(i.toDouble(), series[i].countFor(name).toDouble()),
          ],
          isCurved: _curvedLines,
          preventCurveOverShooting: true,
          color: color,
          barWidth: 2.3,
          dotData: FlDotData(show: series.length <= 20),
        ),
      );
    }

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (series.length - 1).toDouble(),
        minY: 0,
        maxY: maxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: yInterval,
          getDrawingHorizontalLine: (_) => FlLine(
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              interval: yInterval,
              getTitlesWidget: (value, meta) {
                if (value == meta.max && value % yInterval != 0) {
                  return const SizedBox.shrink();
                }
                return Text(
                  value.toInt().toString(),
                  style: TextStyle(
                    fontSize: 11,
                    color: colorScheme.onSurfaceVariant,
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: xInterval,
              getTitlesWidget: (value, meta) {
                final idx = value.round();
                if (idx < 0 || idx >= series.length) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  space: 8,
                  child: Text(
                    _formatBucketShort(series[idx].bucketStart),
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
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            fitInsideHorizontally: true,
            maxContentWidth: 240,
            getTooltipItems: (touchedSpots) {
              if (touchedSpots.isEmpty) return [];
              final bucketIdx =
                  touchedSpots.first.x.round().clamp(0, series.length - 1);
              final header = _formatBucketFull(series[bucketIdx].bucketStart);

              return List.generate(touchedSpots.length, (i) {
                final spot = touchedSpots[i];
                final pIdx = selectedIndices[spot.barIndex];
                final name = participants[pIdx].name;
                final color = AppTheme.participantColor(pIdx);
                final prefix = i == 0 ? '$header\n' : '';
                return LineTooltipItem(
                  '$prefix$name: ${spot.y.toInt()}',
                  TextStyle(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                );
              });
            },
          ),
        ),
        lineBarsData: lines,
      ),
    );
  }

  /// Fallback limpo quando a conversa inteira ocorre em um único dia/período.
  Widget _buildSingleBucketBarChart(
    BuildContext context,
    List<TimeBucketStat> series,
  ) {
    final bucket = series.first;
    final colorScheme = Theme.of(context).colorScheme;
    final maxY = math.max(4.0, (bucket.total * 1.25).ceilToDouble());

    return Column(
      children: [
        Text(
          'A conversa analisada ocorreu em um único período (${_formatBucketFull(bucket.bucketStart)}).',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: BarChart(
            BarChartData(
              maxY: maxY,
              borderData: FlBorderData(show: false),
              gridData: const FlGridData(show: true, drawVerticalLine: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (_, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(_formatBucketFull(bucket.bucketStart)),
                    ),
                  ),
                ),
              ),
              barGroups: [
                BarChartGroupData(
                  x: 0,
                  barRods: [
                    BarChartRodData(
                      toY: bucket.total.toDouble(),
                      width: 48,
                      color: AppTheme.whatsappTeal,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSingleBucketPerUserBarChart(
    BuildContext context,
    List<TimeBucketStat> series,
    List<ParticipantStats> participants,
  ) {
    final bucket = series.first;
    final selected = <int>[
      for (var i = 0; i < participants.length; i++)
        if (_visibleParticipants.contains(participants[i].name)) i,
    ];
    final maxVal = selected.fold<int>(
      0,
      (m, idx) => math.max(m, bucket.countFor(participants[idx].name)),
    );
    final maxY = math.max(4.0, (maxVal * 1.25).ceilToDouble());

    return BarChart(
      BarChartData(
        maxY: maxY,
        borderData: FlBorderData(show: false),
        gridData: const FlGridData(show: true, drawVerticalLine: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= selected.length) {
                  return const SizedBox.shrink();
                }
                final name = participants[selected[idx]].name;
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    name.length > 10 ? '${name.substring(0, 10)}…' : name,
                    style: const TextStyle(fontSize: 11),
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < selected.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: bucket.countFor(participants[selected[i]].name).toDouble(),
                  width: 30,
                  color: AppTheme.participantColor(selected[i]),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                ),
              ],
            ),
        ],
      ),
    );
  }

  String _formatBucketShort(DateTime date) {
    switch (widget.granularity) {
      case TimeGranularity.day:
      case TimeGranularity.week:
        return DateFormat('dd/MM').format(date);
      case TimeGranularity.month:
        return DateFormat('MM/yy').format(date);
    }
  }

  String _formatBucketFull(DateTime date) {
    switch (widget.granularity) {
      case TimeGranularity.day:
        return DateFormat('dd/MM/yyyy').format(date);
      case TimeGranularity.week:
        final end = date.add(const Duration(days: 6));
        return 'Sem. ${DateFormat('dd/MM').format(date)} – ${DateFormat('dd/MM/yy').format(end)}';
      case TimeGranularity.month:
        return DateFormat('MM/yyyy').format(date);
    }
  }

  String _periodUnit(int count) {
    switch (widget.granularity) {
      case TimeGranularity.day:
        return count == 1 ? 'dia' : 'dias';
      case TimeGranularity.week:
        return count == 1 ? 'semana' : 'semanas';
      case TimeGranularity.month:
        return count == 1 ? 'mês' : 'meses';
    }
  }

  double _niceInterval(double maxY) {
    if (maxY <= 5) return 1;
    final raw = maxY / 5;
    final magnitude = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final residual = raw / magnitude;
    if (residual <= 1) return magnitude;
    if (residual <= 2) return 2 * magnitude;
    if (residual <= 5) return 5 * magnitude;
    return 10 * magnitude;
  }

  double _xLabelInterval(int length) {
    if (length <= 7) return 1;
    return math.max(1.0, (length / 6).ceilToDouble());
  }
}

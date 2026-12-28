import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../analytics/models/chat_statistics.dart';
import 'section_card.dart';

enum _LengthMetric { characters, words }

class ParticipantsTab extends StatefulWidget {
  const ParticipantsTab({
    super.key,
    required this.stats,
  });

  final ChatStatistics stats;

  @override
  State<ParticipantsTab> createState() => _ParticipantsTabState();
}

class _ParticipantsTabState extends State<ParticipantsTab> {
  _LengthMetric _lengthMetric = _LengthMetric.characters;

  @override
  Widget build(BuildContext context) {
    if (widget.stats.totalMessages == 0) {
      return const EmptyStatsPlaceholder();
    }

    final participants = widget.stats.participants;
    final topForChart = participants.take(12).toList();
    final intFmt = NumberFormat.decimalPattern('pt_BR');
    final decFmt = NumberFormat('#,##0.0', 'pt_BR');

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Gráfico: Tamanho médio das mensagens por pessoa
        SectionCard(
          title: 'Tamanho Médio das Mensagens por Pessoa',
          subtitle: _lengthMetric == _LengthMetric.characters
              ? 'Média de caracteres por mensagem (Top ${topForChart.length} participantes)'
              : 'Média de palavras por mensagem (Top ${topForChart.length} participantes)',
          trailing: SegmentedButton<_LengthMetric>(
            segments: const [
              ButtonSegment(
                value: _LengthMetric.characters,
                label: Text('Caracteres'),
              ),
              ButtonSegment(
                value: _LengthMetric.words,
                label: Text('Palavras'),
              ),
            ],
            selected: {_lengthMetric},
            onSelectionChanged: (s) => setState(() => _lengthMetric = s.first),
          ),
          child: SizedBox(
            height: 290,
            child: _buildAvgLengthBarChart(context, topForChart, decFmt),
          ),
        ),
        const SizedBox(height: 16),

        // Dinâmica: Quem puxa assunto & Tempo médio de resposta
        LayoutBuilder(
          builder: (context, constraints) {
            final startersCard = SectionCard(
              title: 'Quem Mais Inicia Conversas',
              subtitle: 'Primeira mensagem após 4h+ de silêncio no grupo',
              child: _buildStartersList(context, participants, intFmt),
            );
            final replyCard = SectionCard(
              title: 'Tempo Médio de Resposta',
              subtitle: 'Intervalo médio ao responder outro participante (em até 4h)',
              child: _buildReplyTimeList(context, participants),
            );

            if (constraints.maxWidth >= 820) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: startersCard),
                  const SizedBox(width: 16),
                  Expanded(child: replyCard),
                ],
              );
            }
            return Column(
              children: [
                startersCard,
                const SizedBox(height: 16),
                replyCard,
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // Tabela detalhada completa por participante
        SectionCard(
          title: 'Tabela Detalhada por Participante',
          subtitle: '${participants.length} participantes ordenados por volume de mensagens',
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 20,
              headingRowHeight: 42,
              columns: const [
                DataColumn(label: Text('Participante')),
                DataColumn(label: Text('Msgs'), numeric: true),
                DataColumn(label: Text('%'), numeric: true),
                DataColumn(label: Text('Média chars'), numeric: true),
                DataColumn(label: Text('Média palavras'), numeric: true),
                DataColumn(label: Text('Mediana chars'), numeric: true),
                DataColumn(label: Text('Maior msg'), numeric: true),
                DataColumn(label: Text('Dias ativos'), numeric: true),
                DataColumn(label: Text('Mídias'), numeric: true),
                DataColumn(label: Text('Editadas'), numeric: true),
                DataColumn(label: Text('Apagadas'), numeric: true),
                DataColumn(label: Text('Links'), numeric: true),
                DataColumn(label: Text('Emojis'), numeric: true),
              ],
              rows: [
                for (var i = 0; i < participants.length; i++)
                  DataRow(
                    cells: [
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: AppTheme.participantColor(i),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 180),
                              child: Text(
                                participants[i].name,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                      DataCell(Text(intFmt.format(participants[i].messageCount))),
                      DataCell(Text('${decFmt.format(participants[i].sharePercentage)}%')),
                      DataCell(Text(decFmt.format(participants[i].avgCharacters))),
                      DataCell(Text(decFmt.format(participants[i].avgWords))),
                      DataCell(Text(decFmt.format(participants[i].medianCharacters))),
                      DataCell(Text(intFmt.format(participants[i].maxCharacters))),
                      DataCell(Text(intFmt.format(participants[i].activeDays))),
                      DataCell(Text(intFmt.format(participants[i].mediaCount))),
                      DataCell(Text(intFmt.format(participants[i].editedCount))),
                      DataCell(Text(intFmt.format(participants[i].deletedCount))),
                      DataCell(Text(intFmt.format(participants[i].linkCount))),
                      DataCell(Text(intFmt.format(participants[i].emojiCount))),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAvgLengthBarChart(
    BuildContext context,
    List<ParticipantStats> items,
    NumberFormat decFmt,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final values = items
        .map((p) => _lengthMetric == _LengthMetric.characters
            ? p.avgCharacters
            : p.avgWords)
        .toList();
    final maxVal = values.fold<double>(0, math.max);
    final maxY = math.max(5.0, (maxVal * 1.2).ceilToDouble());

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
              reservedSize: 42,
              getTitlesWidget: (v, _) => Text(
                v.toInt().toString(),
                style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= items.length) {
                  return const SizedBox.shrink();
                }
                final name = items[idx].name;
                final short = name.length > 10 ? '${name.substring(0, 10)}…' : name;
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: Text(
                    short,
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
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final p = items[group.x];
              final unit = _lengthMetric == _LengthMetric.characters
                  ? 'caracteres/msg'
                  : 'palavras/msg';
              return BarTooltipItem(
                '${p.name}\n${decFmt.format(rod.toY)} $unit',
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < items.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: values[i],
                  width: items.length > 8 ? 18 : 28,
                  color: AppTheme.participantColor(i),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(6),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildStartersList(
    BuildContext context,
    List<ParticipantStats> participants,
    NumberFormat intFmt,
  ) {
    final sorted = List<ParticipantStats>.from(participants)
      ..sort((a, b) => b.conversationStarters.compareTo(a.conversationStarters));
    final maxStarters = sorted.isEmpty ? 1 : math.max(1, sorted.first.conversationStarters);

    return Column(
      children: [
        for (var i = 0; i < sorted.length && i < 6; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        sorted[i].name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      '${intFmt.format(sorted[i].conversationStarters)}x',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: sorted[i].conversationStarters / maxStarters,
                    minHeight: 6,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      AppTheme.participantColor(i),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildReplyTimeList(
    BuildContext context,
    List<ParticipantStats> participants,
  ) {
    final withReplies = participants
        .where((p) => p.avgReplyTimeMinutes != null)
        .toList()
      ..sort((a, b) => a.avgReplyTimeMinutes!.compareTo(b.avgReplyTimeMinutes!));

    if (withReplies.isEmpty) {
      return const Text(
        'Sem interações suficientes entre múltiplos participantes para estimar tempo de resposta.',
      );
    }

    return Column(
      children: [
        for (var i = 0; i < withReplies.length && i < 6; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    withReplies[i].name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .primaryContainer
                        .withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _formatDurationMinutes(withReplies[i].avgReplyTimeMinutes!),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  String _formatDurationMinutes(double minutes) {
    if (minutes < 1) {
      return '${(minutes * 60).round()}s';
    }
    if (minutes < 60) {
      return '${minutes.toStringAsFixed(1)} min';
    }
    final hours = minutes ~/ 60;
    final remMin = (minutes % 60).round();
    return '${hours}h ${remMin}min';
  }
}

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
              subtitle: 'Mais rápidos e mais demorados ao responder outro participante (em até 4h)',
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

        // 1a Duplas Inseparáveis & 1b Monólogos / 1c Risômetro
        LayoutBuilder(
          builder: (context, constraints) {
            final pairsCard = SectionCard(
              title: 'Duplas Inseparáveis (Interações)',
              subtitle: 'Pares que mais trocam respostas diretas entre si (janela de 2h)',
              child: _buildInteractionPairs(context, widget.stats.topInteractionPairs, intFmt),
            );

            final laughsAndMonologues = Column(
              children: [
                SectionCard(
                  title: 'Risômetro do Grupo',
                  subtitle: widget.stats.totalLaughs > 0
                      ? '${intFmt.format(widget.stats.totalLaughs)} risadas no total'
                          '${widget.stats.mostLaughsDay != null ? ' • Dia mais engraçado: ${DateFormat('dd/MM/yyyy').format(widget.stats.mostLaughsDay!)} (${widget.stats.mostLaughsDayCount}x)' : ''}'
                      : 'Nenhuma risada detectada (kkk, haha, rsrs, 😂, 🤣)',
                  child: _buildLaughRanking(context, participants, intFmt),
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Detector de Monólogos & Vácuo',
                  subtitle: 'Maior rajada de mensagens seguidas da mesma pessoa sem interrupção',
                  child: _buildMonologuesList(context, participants, intFmt),
                ),
              ],
            );

            if (constraints.maxWidth >= 860) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: pairsCard),
                  const SizedBox(width: 16),
                  Expanded(child: laughsAndMonologues),
                ],
              );
            }
            return Column(
              children: [
                pairsCard,
                const SizedBox(height: 16),
                laughsAndMonologues,
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // Top 5 Falas Mais Frequentes por Usuário
        SectionCard(
          title: 'Top 5 Falas Mais Frequentes por Usuário',
          subtitle: 'Mensagens e expressões que cada participante mais repete na conversa',
          child: _buildTopPhrasesGrid(context, participants),
        ),
        const SizedBox(height: 16),

        // 1d Top 5 Palavras-Assinatura (TF-IDF) de cada usuário
        SectionCard(
          title: 'Top 5 Palavras-Assinatura por Participante (TF-IDF)',
          subtitle:
              'Termos que cada pessoa usa proporcionalmente muito mais do que o restante do grupo',
          child: _buildSignatureWordsGrid(context, participants),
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
                DataColumn(label: Text('Risadas'), numeric: true),
                DataColumn(label: Text('Maior monólogo'), numeric: true),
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
                      DataCell(Text(intFmt.format(participants[i].laughCount))),
                      DataCell(Text('${participants[i].maxMonologueLength}x')),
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

  Widget _buildInteractionPairs(
    BuildContext context,
    List<InteractionPairStat> pairs,
    NumberFormat intFmt,
  ) {
    if (pairs.isEmpty) {
      return const Text(
        'Sem trocas diretas suficientes entre pares de participantes no período filtrado.',
      );
    }

    final maxTotal = math.max(1, pairs.first.totalInteractions);
    return Column(
      children: [
        for (var i = 0; i < pairs.length && i < 8; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (i == 0) ...[
                      Icon(
                        Icons.handshake_rounded,
                        size: 16,
                        color: AppTheme.participantColor(0),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        '${i == 0 ? '' : '${i + 1}. '}'
                        '${pairs[i].userA} ↔ ${pairs[i].userB}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      '${intFmt.format(pairs[i].totalInteractions)} trocas',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: pairs[i].totalInteractions / maxTotal,
                    minHeight: 7,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      AppTheme.participantColor(i),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${pairs[i].userA} respondeu ${pairs[i].aToBCount}x • '
                  '${pairs[i].userB} respondeu ${pairs[i].bToACount}x',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildLaughRanking(
    BuildContext context,
    List<ParticipantStats> participants,
    NumberFormat intFmt,
  ) {
    final sorted = participants.where((p) => p.laughCount > 0).toList()
      ..sort((a, b) => b.laughCount.compareTo(a.laughCount));
    if (sorted.isEmpty) {
      return const Text('Nenhuma risada encontrada nas mensagens filtradas.');
    }

    final maxVal = math.max(1, sorted.first.laughCount);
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
                    if (i == 0) ...[
                      const Icon(
                        Icons.sentiment_very_satisfied_rounded,
                        size: 16,
                        color: Color(0xFFF59E0B),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        sorted[i].name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      '${intFmt.format(sorted[i].laughCount)} risadas',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: sorted[i].laughCount / maxVal,
                    minHeight: 6,
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFF59E0B)),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildMonologuesList(
    BuildContext context,
    List<ParticipantStats> participants,
    NumberFormat intFmt,
  ) {
    final sorted = List<ParticipantStats>.from(participants)
      ..sort((a, b) {
        final cmp = b.maxMonologueLength.compareTo(a.maxMonologueLength);
        return cmp != 0 ? cmp : b.monologueCount.compareTo(a.monologueCount);
      });
    final maxBurst = sorted.isEmpty ? 1 : math.max(1, sorted.first.maxMonologueLength);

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
                    if (i == 0) ...[
                      const Icon(
                        Icons.record_voice_over_rounded,
                        size: 16,
                        color: Color(0xFF8B5CF6),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        sorted[i].name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      '${sorted[i].maxMonologueLength} seguidas'
                      '${sorted[i].monologueCount > 0 ? ' (${intFmt.format(sorted[i].monologueCount)} monólogos 4+)' : ''}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: sorted[i].maxMonologueLength / maxBurst,
                    minHeight: 6,
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF8B5CF6)),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildTopPhrasesGrid(
    BuildContext context,
    List<ParticipantStats> participants,
  ) {
    final withPhrases = participants
        .where((p) => p.topPhrases.isNotEmpty)
        .take(16)
        .toList();
    if (withPhrases.isEmpty) {
      return const Text(
        'Sem falas suficientes para exibir o ranking por usuário.',
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 960
            ? 3
            : constraints.maxWidth >= 600
                ? 2
                : 1;
        const spacing = 12.0;
        final itemW = (constraints.maxWidth - spacing * (cols - 1)) / cols;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (var i = 0; i < withPhrases.length; i++)
              Container(
                width: itemW,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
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
                        Expanded(
                          child: Text(
                            withPhrases[i].name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (var pIdx = 0; pIdx < withPhrases[i].topPhrases.length; pIdx++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${pIdx + 1}. ',
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            Expanded(
                              child: Text(
                                '"${withPhrases[i].topPhrases[pIdx].label}"',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: pIdx == 0 ? FontWeight.w700 : FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${withPhrases[i].topPhrases[pIdx].count}x',
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: AppTheme.participantColor(i),
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildSignatureWordsGrid(
    BuildContext context,
    List<ParticipantStats> participants,
  ) {
    final withWords = participants
        .where((p) => p.signatureWords.isNotEmpty)
        .take(16)
        .toList();
    if (withWords.isEmpty) {
      return const Text(
        'Sem vocabulário suficiente para calcular palavras-assinatura.',
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 960
            ? 3
            : constraints.maxWidth >= 600
                ? 2
                : 1;
        const spacing = 12.0;
        final itemW = (constraints.maxWidth - spacing * (cols - 1)) / cols;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (var i = 0; i < withWords.length; i++)
              Container(
                width: itemW,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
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
                        Expanded(
                          child: Text(
                            withWords[i].name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var w = 0; w < withWords[i].signatureWords.length; w++)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: w == 0
                                ? AppTheme.participantColor(i).withValues(alpha: 0.18)
                                : null,
                            label: Text(
                              '${withWords[i].signatureWords[w].word} '
                              '(${withWords[i].signatureWords[w].count}x)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: w == 0 ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        );
      },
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

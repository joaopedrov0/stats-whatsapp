import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../analytics/models/chat_statistics.dart';
import '../../parser/models/chat_message.dart';
import 'section_card.dart';

class ContentTab extends StatelessWidget {
  const ContentTab({
    super.key,
    required this.stats,
  });

  final ChatStatistics stats;

  @override
  Widget build(BuildContext context) {
    if (stats.totalMessages == 0) {
      return const EmptyStatsPlaceholder();
    }

    final intFmt = NumberFormat.decimalPattern('pt_BR');

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Distribuição de tamanho das mensagens
        SectionCard(
          title: 'Distribuição de Tamanho das Mensagens (Caracteres)',
          subtitle:
              'Média: ${stats.avgCharactersPerMessage.toStringAsFixed(1)} chars • '
              'Mediana: ${stats.medianCharactersPerMessage.toStringAsFixed(1)} chars',
          child: SizedBox(
            height: 250,
            child: _buildLengthDistributionChart(context),
          ),
        ),
        const SizedBox(height: 16),

        LayoutBuilder(
          builder: (context, constraints) {
            final wordsCard = SectionCard(
              title: 'Palavras Mais Frequentes',
              subtitle: 'Exclui palavras comuns (stopwords PT/EN) e palavras com menos de 3 letras',
              child: stats.topWords.isEmpty
                  ? const Text('Sem palavras suficientes para exibir o ranking.')
                  : _buildHorizontalRanking(
                      context,
                      entries: stats.topWords.take(15).toList(),
                      intFmt: intFmt,
                      barColor: AppTheme.whatsappTeal,
                    ),
            );

            final rightColumn = Column(
              children: [
                SectionCard(
                  title: 'Emojis Mais Usados',
                  subtitle: '${intFmt.format(stats.emojisCount)} emojis encontrados',
                  child: stats.topEmojis.isEmpty
                      ? const Text('Nenhum emoji encontrado nas mensagens filtradas.')
                      : Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final e in stats.topEmojis)
                              Chip(
                                label: Text(
                                  '${e.label}  ${intFmt.format(e.count)}',
                                  style: const TextStyle(fontSize: 15),
                                ),
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Domínios / Links Mais Compartilhados',
                  subtitle: '${intFmt.format(stats.linksCount)} links no total',
                  child: stats.topDomains.isEmpty
                      ? const Text('Nenhum link compartilhado no período filtrado.')
                      : _buildHorizontalRanking(
                          context,
                          entries: stats.topDomains.take(10).toList(),
                          intFmt: intFmt,
                          barColor: const Color(0xFF3B82F6),
                        ),
                ),
                if (stats.mediaBreakdown.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  SectionCard(
                    title: 'Mídias Enviadas',
                    subtitle: '${intFmt.format(stats.mediaMessagesCount)} arquivos/mídias',
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entry in stats.mediaBreakdown.entries)
                          Chip(
                            avatar: Icon(_mediaIcon(entry.key), size: 16),
                            label: Text(
                              '${_mediaLabel(entry.key)}: ${intFmt.format(entry.value)}',
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            );

            if (constraints.maxWidth >= 860) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: wordsCard),
                  const SizedBox(width: 16),
                  Expanded(child: rightColumn),
                ],
              );
            }
            return Column(
              children: [
                wordsCard,
                const SizedBox(height: 16),
                rightColumn,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildLengthDistributionChart(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final buckets = stats.lengthBuckets;
    final maxVal = buckets.fold<int>(0, (m, b) => math.max(m, b.count));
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
              reservedSize: 40,
              getTitlesWidget: (v, _) => Text(
                v.toInt().toString(),
                style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= buckets.length) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    buckets[idx].label,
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
            getTooltipItem: (group, _, rod, _) {
              final b = buckets[group.x];
              return BarTooltipItem(
                '${b.label} chars\n${rod.toY.toInt()} mensagens',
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
          for (var i = 0; i < buckets.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: buckets[i].count.toDouble(),
                  width: 30,
                  color: const Color(0xFF8B5CF6),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildHorizontalRanking(
    BuildContext context, {
    required List<CountEntry> entries,
    required NumberFormat intFmt,
    required Color barColor,
  }) {
    final maxCount = entries.isEmpty ? 1 : math.max(1, entries.first.count);
    return Column(
      children: [
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.label,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      intFmt.format(entry.count),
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
                    value: entry.count / maxCount,
                    minHeight: 6,
                    valueColor: AlwaysStoppedAnimation<Color>(barColor),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  IconData _mediaIcon(MessageMediaType type) {
    switch (type) {
      case MessageMediaType.image:
        return Icons.image_outlined;
      case MessageMediaType.video:
        return Icons.videocam_outlined;
      case MessageMediaType.audio:
        return Icons.mic_none_rounded;
      case MessageMediaType.sticker:
        return Icons.sticky_note_2_outlined;
      case MessageMediaType.gif:
        return Icons.gif_box_outlined;
      case MessageMediaType.document:
        return Icons.description_outlined;
      case MessageMediaType.contact:
        return Icons.contact_page_outlined;
      case MessageMediaType.location:
        return Icons.location_on_outlined;
      case MessageMediaType.generic:
      case MessageMediaType.none:
        return Icons.perm_media_outlined;
    }
  }

  String _mediaLabel(MessageMediaType type) {
    switch (type) {
      case MessageMediaType.image:
        return 'Imagens';
      case MessageMediaType.video:
        return 'Vídeos';
      case MessageMediaType.audio:
        return 'Áudios';
      case MessageMediaType.sticker:
        return 'Figurinhas';
      case MessageMediaType.gif:
        return 'GIFs';
      case MessageMediaType.document:
        return 'Documentos';
      case MessageMediaType.contact:
        return 'Contatos';
      case MessageMediaType.location:
        return 'Localizações';
      case MessageMediaType.generic:
      case MessageMediaType.none:
        return 'Mídia oculta';
    }
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../analytics/models/chat_statistics.dart';
import '../../parser/models/chat_message.dart';
import '../../parser/models/parsed_chat.dart';
import 'section_card.dart';

class OverviewTab extends StatelessWidget {
  const OverviewTab({
    super.key,
    required this.chat,
    required this.stats,
    this.onOpenWrapped,
  });

  final ParsedChat chat;
  final ChatStatistics stats;
  final VoidCallback? onOpenWrapped;

  static const _weekdayNames = [
    'Segunda-feira',
    'Terça-feira',
    'Quarta-feira',
    'Quinta-feira',
    'Sexta-feira',
    'Sábado',
    'Domingo',
  ];

  @override
  Widget build(BuildContext context) {
    if (stats.totalMessages == 0) {
      return const EmptyStatsPlaceholder();
    }

    final intFmt = NumberFormat.decimalPattern('pt_BR');
    final decFmt = NumberFormat('#,##0.0', 'pt_BR');
    final dateFmt = DateFormat('dd/MM/yyyy');

    final kpis = [
      KpiCard(
        label: 'Total de Mensagens',
        value: intFmt.format(stats.totalMessages),
        icon: Icons.chat_bubble_outline_rounded,
        helper: '${intFmt.format(stats.textMessagesCount)} texto • '
            '${intFmt.format(stats.mediaMessagesCount)} mídia',
      ),
      KpiCard(
        label: 'Participantes Ativos',
        value: intFmt.format(stats.participants.length),
        icon: Icons.groups_rounded,
        accentColor: const Color(0xFF3B82F6),
        helper: stats.participants.isNotEmpty
            ? 'Top: ${stats.participants.first.name}'
            : null,
      ),
      KpiCard(
        label: 'Média por Dia Ativo',
        value: decFmt.format(stats.avgMessagesPerActiveDay),
        icon: Icons.trending_up_rounded,
        accentColor: const Color(0xFFF59E0B),
        helper: '${stats.activeDaysCount} de ${stats.totalSpanDays} dias com msgs',
      ),
      KpiCard(
        label: 'Tamanho Médio',
        value: '${decFmt.format(stats.avgCharactersPerMessage)} chars',
        icon: Icons.short_text_rounded,
        accentColor: const Color(0xFF8B5CF6),
        helper: '${decFmt.format(stats.avgWordsPerMessage)} palavras/msg • '
            'mediana ${decFmt.format(stats.medianCharactersPerMessage)}',
      ),
      KpiCard(
        label: 'Total de Palavras',
        value: intFmt.format(stats.totalWords),
        icon: Icons.notes_rounded,
        accentColor: const Color(0xFF06B6D4),
        helper: '${intFmt.format(stats.totalCharacters)} caracteres',
      ),
      KpiCard(
        label: 'Maior Sequência',
        value: '${stats.longestDailyStreak} ${stats.longestDailyStreak == 1 ? 'dia' : 'dias'}',
        icon: Icons.local_fire_department_rounded,
        accentColor: const Color(0xFFEF4444),
        helper: 'Dias seguidos com mensagens',
      ),
      KpiCard(
        label: 'Editadas / Apagadas',
        value: '${intFmt.format(stats.editedMessagesCount)} / ${intFmt.format(stats.deletedMessagesCount)}',
        icon: Icons.edit_note_rounded,
        accentColor: const Color(0xFFEC4899),
        helper: 'Detectadas automaticamente',
      ),
      KpiCard(
        label: 'Links e Emojis',
        value: '${intFmt.format(stats.linksCount)} / ${intFmt.format(stats.emojisCount)}',
        icon: Icons.emoji_emotions_outlined,
        accentColor: const Color(0xFF84CC16),
        helper: 'URLs e emojis enviados',
      ),
    ];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (onOpenWrapped != null) ...[
          _WrappedPromoBanner(
            groupName: chat.chatName,
            onTap: onOpenWrapped!,
          ),
          const SizedBox(height: 16),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final columns = width >= 1100
                ? 4
                : width >= 720
                    ? 3
                    : width >= 440
                        ? 2
                        : 1;
            const spacing = 12.0;
            final itemWidth = (width - spacing * (columns - 1)) / columns;

            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final card in kpis)
                  SizedBox(width: itemWidth, child: card),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 820;
            final highlightsCard = SectionCard(
              title: 'Destaques da Conversa',
              subtitle: stats.firstMessageAt != null && stats.lastMessageAt != null
                  ? 'Período analisado: ${dateFmt.format(stats.firstMessageAt!)} até ${dateFmt.format(stats.lastMessageAt!)}'
                  : null,
              child: Column(
                children: [
                  _HighlightTile(
                    icon: Icons.calendar_today_rounded,
                    label: 'Dia mais ativo',
                    value: stats.mostActiveDay != null
                        ? '${dateFmt.format(stats.mostActiveDay!)} (${intFmt.format(stats.mostActiveDayCount)} msgs)'
                        : '-',
                  ),
                  _HighlightTile(
                    icon: Icons.schedule_rounded,
                    label: 'Horário de pico',
                    value: '${stats.mostActiveHour.toString().padLeft(2, '0')}h – '
                        '${((stats.mostActiveHour + 1) % 24).toString().padLeft(2, '0')}h '
                        '(${intFmt.format(stats.mostActiveHourCount)} msgs)',
                  ),
                  _HighlightTile(
                    icon: Icons.event_repeat_rounded,
                    label: 'Dia da semana mais movimentado',
                    value: '${_weekdayNames[stats.mostActiveWeekday - 1]} '
                        '(${intFmt.format(stats.mostActiveWeekdayCount)} msgs)',
                  ),
                  _HighlightTile(
                    icon: Icons.format_size_rounded,
                    label: 'Maior mensagem enviada',
                    value: '${intFmt.format(stats.longestMessageLength)} caracteres'
                        '${stats.longestMessageSender != null ? ' (${stats.longestMessageSender})' : ''}',
                  ),
                  if (stats.topInteractionPairs.isNotEmpty)
                    _HighlightTile(
                      icon: Icons.handshake_outlined,
                      label: 'Dupla inseparável',
                      value: '${stats.topInteractionPairs.first.userA} ↔ '
                          '${stats.topInteractionPairs.first.userB} '
                          '(${intFmt.format(stats.topInteractionPairs.first.totalInteractions)} interações)',
                    ),
                  if (stats.totalLaughs > 0)
                    _HighlightTile(
                      icon: Icons.sentiment_very_satisfied_rounded,
                      label: 'Risômetro do grupo',
                      value: '${intFmt.format(stats.totalLaughs)} risadas'
                          '${stats.mostLaughsDay != null ? ' • Pico em ${dateFmt.format(stats.mostLaughsDay!)} (${stats.mostLaughsDayCount}x)' : ''}',
                    ),
                  _HighlightTile(
                    icon: Icons.info_outline_rounded,
                    label: 'Metadados da exportação',
                    value: '${_platformLabel(chat.platformFormat)} • '
                        'Data: ${_dateOrderLabel(chat.detectedDateOrder)} • '
                        '${intFmt.format(stats.systemMessagesCount)} avisos do sistema',
                  ),
                ],
              ),
            );

            final topParticipantsCard = SectionCard(
              title: 'Top Participantes',
              subtitle: 'Participação por volume de mensagens',
              child: Column(
                children: [
                  for (var i = 0; i < stats.participants.length && i < 6; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ParticipantMiniRow(
                        rank: i + 1,
                        participant: stats.participants[i],
                        color: AppTheme.participantColor(i),
                        intFmt: intFmt,
                        decFmt: decFmt,
                      ),
                    ),
                ],
              ),
            );

            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: highlightsCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 5, child: topParticipantsCard),
                ],
              );
            }
            return Column(
              children: [
                highlightsCard,
                const SizedBox(height: 16),
                topParticipantsCard,
              ],
            );
          },
        ),
      ],
    );
  }

  static String _platformLabel(ChatPlatformFormat format) {
    switch (format) {
      case ChatPlatformFormat.android:
        return 'Android';
      case ChatPlatformFormat.ios:
        return 'iOS';
      case ChatPlatformFormat.mixed:
        return 'Misto';
      case ChatPlatformFormat.unknown:
        return 'Desconhecido';
    }
  }

  static String _dateOrderLabel(DateOrder order) {
    switch (order) {
      case DateOrder.dmy:
        return 'DD/MM/AA';
      case DateOrder.mdy:
        return 'MM/DD/AA';
      case DateOrder.ymd:
        return 'AA-MM-DD';
    }
  }
}

class _WrappedPromoBanner extends StatelessWidget {
  const _WrappedPromoBanner({
    required this.groupName,
    required this.onTap,
  });

  final String groupName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF064E3B),
            Color(0xFF0F172A),
            Color(0xFF312E81),
          ],
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.whatsappTeal.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: Color(0xFF5EEAD4),
                    size: 26,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'WhatsApp Wrapped (Modo Stories + MP4)',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Assista à retrospectiva animada de "$groupName" com trilha sonora e exporte em PNG ou vídeo MP4 100% offline.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: onTap,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.whatsappTeal,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Assistir'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HighlightTile extends StatelessWidget {
  const _HighlightTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ParticipantMiniRow extends StatelessWidget {
  const _ParticipantMiniRow({
    required this.rank,
    required this.participant,
    required this.color,
    required this.intFmt,
    required this.decFmt,
  });

  final int rank;
  final ParticipantStats participant;
  final Color color;
  final NumberFormat intFmt;
  final NumberFormat decFmt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$rank. ${participant.name}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '${intFmt.format(participant.messageCount)} '
              '(${decFmt.format(participant.sharePercentage)}%)',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: (participant.sharePercentage / 100.0).clamp(0.0, 1.0),
            minHeight: 7,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

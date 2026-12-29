import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../analytics/models/chat_statistics.dart';
import '../../parser/models/parsed_chat.dart';
import 'wrapped_config.dart';

class WrappedParticipantEntry {
  const WrappedParticipantEntry({
    required this.name,
    required this.messages,
    required this.sharePercentage,
    required this.avgCharacters,
    required this.color,
  });

  final String name;
  final int messages;
  final double sharePercentage;
  final double avgCharacters;
  final Color color;

  WrappedParticipantEntry copyWith({String? name}) => WrappedParticipantEntry(
        name: name ?? this.name,
        messages: messages,
        sharePercentage: sharePercentage,
        avgCharacters: avgCharacters,
        color: color,
      );
}

class WrappedAward {
  const WrappedAward({
    required this.icon,
    required this.title,
    required this.winner,
    required this.detail,
    required this.accentColor,
  });

  final IconData icon;
  final String title;
  final String winner;
  final String detail;
  final Color accentColor;

  WrappedAward copyWith({String? winner}) => WrappedAward(
        icon: icon,
        title: title,
        winner: winner ?? this.winner,
        detail: detail,
        accentColor: accentColor,
      );
}

class WrappedTimelinePoint {
  const WrappedTimelinePoint({
    required this.label,
    required this.count,
  });

  final String label;
  final int count;
}

class WrappedCatchphrase {
  const WrappedCatchphrase({
    required this.participant,
    required this.word,
    required this.count,
  });

  final String participant;
  final String word;
  final int count;

  WrappedCatchphrase copyWith({String? participant}) => WrappedCatchphrase(
        participant: participant ?? this.participant,
        word: word,
        count: count,
      );
}

class WrappedUserTopPhrases {
  const WrappedUserTopPhrases({
    required this.participant,
    required this.color,
    required this.phrases,
  });

  final String participant;
  final Color color;
  final List<CountEntry> phrases;

  WrappedUserTopPhrases copyWith({String? participant}) => WrappedUserTopPhrases(
        participant: participant ?? this.participant,
        color: color,
        phrases: phrases,
      );
}

class WrappedStoryData {
  const WrappedStoryData({
    required this.groupName,
    required this.periodLabel,
    required this.yearLabel,
    required this.totalMessages,
    required this.totalWords,
    required this.totalCharacters,
    required this.activeDays,
    required this.totalSpanDays,
    required this.longestStreak,
    required this.avgCharsPerMessage,
    required this.avgMessagesPerActiveDay,
    required this.peakHour,
    required this.peakHourCount,
    required this.peakWeekdayName,
    required this.peakDayLabel,
    required this.peakDayCount,
    required this.groupChronotypeTitle,
    required this.groupChronotypeIcon,
    required this.groupChronotypeSubtitle,
    required this.hourlyActivity,
    required this.timelinePoints,
    required this.peakTimelineIndex,
    required this.topParticipants,
    required this.awards,
    required this.topEmojis,
    required this.topWords,
    required this.mediaCount,
    required this.editedCount,
    required this.totalLaughs,
    required this.topLaugherName,
    required this.topLaugherCount,
    required this.mostLaughsDayLabel,
    required this.mostLaughsDayCount,
    required this.topPairUserA,
    required this.topPairUserB,
    required this.topPairInteractions,
    required this.monologueKingName,
    required this.monologueKingBurst,
    required this.topCatchphrases,
    required this.topUserPhrases,
  });

  static const int slideCount = 9;

  final String groupName;
  final String periodLabel;
  final String yearLabel;
  final int totalMessages;
  final int totalWords;
  final int totalCharacters;
  final int activeDays;
  final int totalSpanDays;
  final int longestStreak;
  final double avgCharsPerMessage;
  final double avgMessagesPerActiveDay;
  final int peakHour;
  final int peakHourCount;
  final String peakWeekdayName;
  final String peakDayLabel;
  final int peakDayCount;
  final String groupChronotypeTitle;
  final IconData groupChronotypeIcon;
  final String groupChronotypeSubtitle;
  final List<int> hourlyActivity;
  final List<WrappedTimelinePoint> timelinePoints;
  final int peakTimelineIndex;
  final List<WrappedParticipantEntry> topParticipants;
  final List<WrappedAward> awards;
  final List<CountEntry> topEmojis;
  final List<CountEntry> topWords;
  final int mediaCount;
  final int editedCount;

  // Química, humor, monólogos, bordões e Top 5 falas por usuário
  final int totalLaughs;
  final String? topLaugherName;
  final int topLaugherCount;
  final String? mostLaughsDayLabel;
  final int mostLaughsDayCount;
  final String? topPairUserA;
  final String? topPairUserB;
  final int topPairInteractions;
  final String? monologueKingName;
  final int monologueKingBurst;
  final List<WrappedCatchphrase> topCatchphrases;
  final List<WrappedUserTopPhrases> topUserPhrases;

  static const _weekdayNames = [
    'Segunda-feira',
    'Terça-feira',
    'Quarta-feira',
    'Quinta-feira',
    'Sexta-feira',
    'Sábado',
    'Domingo',
  ];

  /// 2b: Gera uma cópia com todos os nomes anonimizados consistentemente em 1 clique.
  WrappedStoryData anonymized(WrappedAnonymizeMode mode) {
    if (mode == WrappedAnonymizeMode.none) return this;

    final aliasMap = <String, String>{};
    var counter = 1;

    String mapName(String original) {
      return aliasMap.putIfAbsent(original, () {
        if (mode == WrappedAnonymizeMode.numbered) {
          return 'Pessoa ${counter++}';
        }
        return _toInitials(original, counter++);
      });
    }

    for (final p in topParticipants) {
      mapName(p.name);
    }

    return WrappedStoryData(
      groupName: mode == WrappedAnonymizeMode.numbered
          ? 'Meu Grupo'
          : _toInitials(groupName, 0, fallback: 'Grupo'),
      periodLabel: periodLabel,
      yearLabel: yearLabel,
      totalMessages: totalMessages,
      totalWords: totalWords,
      totalCharacters: totalCharacters,
      activeDays: activeDays,
      totalSpanDays: totalSpanDays,
      longestStreak: longestStreak,
      avgCharsPerMessage: avgCharsPerMessage,
      avgMessagesPerActiveDay: avgMessagesPerActiveDay,
      peakHour: peakHour,
      peakHourCount: peakHourCount,
      peakWeekdayName: peakWeekdayName,
      peakDayLabel: peakDayLabel,
      peakDayCount: peakDayCount,
      groupChronotypeTitle: groupChronotypeTitle,
      groupChronotypeIcon: groupChronotypeIcon,
      groupChronotypeSubtitle: groupChronotypeSubtitle,
      hourlyActivity: hourlyActivity,
      timelinePoints: timelinePoints,
      peakTimelineIndex: peakTimelineIndex,
      topParticipants: [
        for (final p in topParticipants) p.copyWith(name: mapName(p.name)),
      ],
      awards: [
        for (final a in awards) a.copyWith(winner: mapName(a.winner)),
      ],
      topEmojis: topEmojis,
      topWords: topWords,
      mediaCount: mediaCount,
      editedCount: editedCount,
      totalLaughs: totalLaughs,
      topLaugherName: topLaugherName != null ? mapName(topLaugherName!) : null,
      topLaugherCount: topLaugherCount,
      mostLaughsDayLabel: mostLaughsDayLabel,
      mostLaughsDayCount: mostLaughsDayCount,
      topPairUserA: topPairUserA != null ? mapName(topPairUserA!) : null,
      topPairUserB: topPairUserB != null ? mapName(topPairUserB!) : null,
      topPairInteractions: topPairInteractions,
      monologueKingName:
          monologueKingName != null ? mapName(monologueKingName!) : null,
      monologueKingBurst: monologueKingBurst,
      topCatchphrases: [
        for (final c in topCatchphrases)
          c.copyWith(participant: mapName(c.participant)),
      ],
      topUserPhrases: [
        for (final u in topUserPhrases)
          u.copyWith(participant: mapName(u.participant)),
      ],
    );
  }

  static String _toInitials(String raw, int index, {String? fallback}) {
    final parts = raw
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return fallback ?? 'P$index';
    final letters = parts
        .take(3)
        .map((p) => p.substring(0, 1).toUpperCase())
        .join('.');
    return '$letters.';
  }

  factory WrappedStoryData.fromStatistics(
    ParsedChat chat,
    ChatStatistics stats,
  ) {
    final dateFmt = DateFormat('dd/MM/yyyy');
    final shortDateFmt = DateFormat('dd/MM');

    final firstAt = stats.firstMessageAt;
    final lastAt = stats.lastMessageAt;
    final periodLabel = (firstAt != null && lastAt != null)
        ? (firstAt.year == lastAt.year &&
                firstAt.month == lastAt.month &&
                firstAt.day == lastAt.day
            ? dateFmt.format(firstAt)
            : '${dateFmt.format(firstAt)} – ${dateFmt.format(lastAt)}')
        : 'Conversa completa';

    final yearLabel = (firstAt != null && lastAt != null)
        ? (firstAt.year == lastAt.year
            ? '${firstAt.year}'
            : '${firstAt.year}–${lastAt.year}')
        : '${DateTime.now().year}';

    final topParticipants = <WrappedParticipantEntry>[
      for (var i = 0; i < stats.participants.length && i < 5; i++)
        WrappedParticipantEntry(
          name: stats.participants[i].name,
          messages: stats.participants[i].messageCount,
          sharePercentage: stats.participants[i].sharePercentage,
          avgCharacters: stats.participants[i].avgCharacters,
          color: AppTheme.participantColor(i),
        ),
    ];

    final sourceSeries = stats.dailySeries.length <= 45
        ? stats.dailySeries
        : stats.weeklySeries.length <= 45
            ? stats.weeklySeries
            : stats.monthlySeries;

    final timelinePoints =
        _downsampleTimeline(sourceSeries, shortDateFmt, maxPoints: 36);
    var peakTimelineIdx = 0;
    var peakTimelineVal = -1;
    for (var i = 0; i < timelinePoints.length; i++) {
      if (timelinePoints[i].count > peakTimelineVal) {
        peakTimelineVal = timelinePoints[i].count;
        peakTimelineIdx = i;
      }
    }

    final chronotype = _computeChronotype(stats.messagesByHour);
    final awards = _computeAwards(stats);

    String? topLaugherName;
    var topLaugherCount = 0;
    for (final p in stats.participants) {
      if (p.laughCount > topLaugherCount) {
        topLaugherCount = p.laughCount;
        topLaugherName = p.name;
      }
    }

    final topPair = stats.topInteractionPairs.isNotEmpty
        ? stats.topInteractionPairs.first
        : null;

    String? monologueKingName;
    var monologueKingBurst = 0;
    for (final p in stats.participants) {
      if (p.maxMonologueLength > monologueKingBurst) {
        monologueKingBurst = p.maxMonologueLength;
        monologueKingName = p.name;
      }
    }

    final topCatchphrases = <WrappedCatchphrase>[];
    for (final p in stats.participants) {
      if (p.signatureWords.isNotEmpty) {
        topCatchphrases.add(
          WrappedCatchphrase(
            participant: p.name,
            word: p.signatureWords.first.word,
            count: p.signatureWords.first.count,
          ),
        );
      }
      if (topCatchphrases.length >= 3) break;
    }

    // Top 5 falas mais frequentes dos top 3 participantes para o slide dedicado
    final topUserPhrases = <WrappedUserTopPhrases>[];
    for (var i = 0; i < stats.participants.length && topUserPhrases.length < 3; i++) {
      final p = stats.participants[i];
      if (p.topPhrases.isNotEmpty) {
        topUserPhrases.add(
          WrappedUserTopPhrases(
            participant: p.name,
            color: AppTheme.participantColor(i),
            phrases: p.topPhrases.take(5).toList(growable: false),
          ),
        );
      }
    }

    return WrappedStoryData(
      groupName: chat.chatName,
      periodLabel: periodLabel,
      yearLabel: yearLabel,
      totalMessages: stats.totalMessages,
      totalWords: stats.totalWords,
      totalCharacters: stats.totalCharacters,
      activeDays: stats.activeDaysCount,
      totalSpanDays: stats.totalSpanDays,
      longestStreak: stats.longestDailyStreak,
      avgCharsPerMessage: stats.avgCharactersPerMessage,
      avgMessagesPerActiveDay: stats.avgMessagesPerActiveDay,
      peakHour: stats.mostActiveHour,
      peakHourCount: stats.mostActiveHourCount,
      peakWeekdayName: _weekdayNames[(stats.mostActiveWeekday - 1).clamp(0, 6)],
      peakDayLabel: stats.mostActiveDay != null
          ? dateFmt.format(stats.mostActiveDay!)
          : '-',
      peakDayCount: stats.mostActiveDayCount,
      groupChronotypeTitle: chronotype.$1,
      groupChronotypeIcon: chronotype.$2,
      groupChronotypeSubtitle: chronotype.$3,
      hourlyActivity: stats.messagesByHour,
      timelinePoints: timelinePoints,
      peakTimelineIndex: peakTimelineIdx,
      topParticipants: topParticipants,
      awards: awards,
      topEmojis: stats.topEmojis.take(5).toList(growable: false),
      topWords: stats.topWords.take(8).toList(growable: false),
      mediaCount: stats.mediaMessagesCount,
      editedCount: stats.editedMessagesCount,
      totalLaughs: stats.totalLaughs,
      topLaugherName: topLaugherName,
      topLaugherCount: topLaugherCount,
      mostLaughsDayLabel: stats.mostLaughsDay != null
          ? dateFmt.format(stats.mostLaughsDay!)
          : null,
      mostLaughsDayCount: stats.mostLaughsDayCount,
      topPairUserA: topPair?.userA,
      topPairUserB: topPair?.userB,
      topPairInteractions: topPair?.totalInteractions ?? 0,
      monologueKingName: monologueKingName,
      monologueKingBurst: monologueKingBurst,
      topCatchphrases: topCatchphrases,
      topUserPhrases: topUserPhrases,
    );
  }

  static List<WrappedTimelinePoint> _downsampleTimeline(
    List<TimeBucketStat> series,
    DateFormat fmt, {
    required int maxPoints,
  }) {
    if (series.isEmpty) return const [];
    if (series.length <= maxPoints) {
      return [
        for (final b in series)
          WrappedTimelinePoint(label: fmt.format(b.bucketStart), count: b.total),
      ];
    }

    final step = series.length / maxPoints;
    final result = <WrappedTimelinePoint>[];
    for (var i = 0; i < maxPoints; i++) {
      final start = (i * step).floor();
      final end = ((i + 1) * step).floor().clamp(start + 1, series.length);
      var sum = 0;
      for (var j = start; j < end; j++) {
        sum += series[j].total;
      }
      result.add(
        WrappedTimelinePoint(
          label: fmt.format(series[start].bucketStart),
          count: sum,
        ),
      );
    }
    return result;
  }

  static (String, IconData, String) _computeChronotype(List<int> byHour) {
    final total = byHour.fold<int>(0, (s, v) => s + v);
    if (total == 0) {
      return ('Clube 24h', Icons.dark_mode_rounded, 'Sempre prontos para conversar');
    }
    var lateNight = 0;
    var morning = 0;
    var afternoon = 0;
    var evening = 0;

    for (var h = 0; h < 24; h++) {
      if (h < 6) {
        lateNight += byHour[h];
      } else if (h < 12) {
        morning += byHour[h];
      } else if (h < 18) {
        afternoon += byHour[h];
      } else {
        evening += byHour[h];
      }
    }

    if (lateNight / total >= 0.22) {
      return (
        'Corujas da Madrugada',
        Icons.nights_stay_rounded,
        '${((lateNight / total) * 100).round()}% das msgs entre 0h e 5h',
      );
    }
    if (morning >= afternoon && morning >= evening) {
      return (
        'Turma do Café Cedinho',
        Icons.wb_sunny_rounded,
        '${((morning / total) * 100).round()}% das msgs pela manhã',
      );
    }
    if (afternoon >= evening) {
      return (
        'Papo de Expediente',
        Icons.bolt_rounded,
        '${((afternoon / total) * 100).round()}% das msgs à tarde',
      );
    }
    return (
      'Esquadrão Noturno',
      Icons.dark_mode_rounded,
      '${((evening / total) * 100).round()}% das msgs à noite',
    );
  }

  static List<WrappedAward> _computeAwards(ChatStatistics stats) {
    final awards = <WrappedAward>[];
    final participants = stats.participants;
    if (participants.isEmpty) return awards;

    final withText = participants.where((p) => p.textMessageCount > 0).toList();
    if (withText.isNotEmpty) {
      withText.sort((a, b) => b.avgCharacters.compareTo(a.avgCharacters));
      final topWriter = withText.first;
      awards.add(
        WrappedAward(
          icon: Icons.article_rounded,
          title: 'Mestre dos Textões',
          winner: topWriter.name,
          detail:
              'Média de ${topWriter.avgCharacters.toStringAsFixed(0)} caracteres por msg',
          accentColor: const Color(0xFFF59E0B),
        ),
      );
    }

    final withReplies =
        participants.where((p) => p.avgReplyTimeMinutes != null).toList();
    if (withReplies.isNotEmpty) {
      withReplies.sort(
        (a, b) => a.avgReplyTimeMinutes!.compareTo(b.avgReplyTimeMinutes!),
      );
      final fastest = withReplies.first;
      final mins = fastest.avgReplyTimeMinutes!;
      final formatted = mins < 1
          ? '${(mins * 60).round()} segundos'
          : '${mins.toStringAsFixed(1)} min';
      awards.add(
        WrappedAward(
          icon: Icons.bolt_rounded,
          title: 'Relâmpago nas Respostas',
          winner: fastest.name,
          detail: 'Responde em média em $formatted',
          accentColor: const Color(0xFF38BDF8),
        ),
      );
    }

    final byMonologue = List<ParticipantStats>.from(participants)
      ..sort((a, b) => b.maxMonologueLength.compareTo(a.maxMonologueLength));
    if (byMonologue.first.maxMonologueLength >= 3) {
      awards.add(
        WrappedAward(
          icon: Icons.record_voice_over_rounded,
          title: 'Rei do Monólogo',
          winner: byMonologue.first.name,
          detail:
              'Mandou ${byMonologue.first.maxMonologueLength} mensagens seguidas sem resposta',
          accentColor: const Color(0xFFA855F7),
        ),
      );
    } else {
      final byStarters = List<ParticipantStats>.from(participants)
        ..sort((a, b) => b.conversationStarters.compareTo(a.conversationStarters));
      if (byStarters.first.conversationStarters > 0) {
        awards.add(
          WrappedAward(
            icon: Icons.chat_bubble_rounded,
            title: 'Puxa-Assunto Oficial',
            winner: byStarters.first.name,
            detail:
                'Iniciou ${byStarters.first.conversationStarters} conversas após pausas',
            accentColor: const Color(0xFFF43F5E),
          ),
        );
      }
    }

    final byLaughs = List<ParticipantStats>.from(participants)
      ..sort((a, b) => b.laughCount.compareTo(a.laughCount));
    final byMedia = List<ParticipantStats>.from(participants)
      ..sort((a, b) => b.mediaCount.compareTo(a.mediaCount));
    final byEdited = List<ParticipantStats>.from(participants)
      ..sort((a, b) => b.editedCount.compareTo(a.editedCount));

    if (byLaughs.first.laughCount > 0) {
      awards.add(
        WrappedAward(
          icon: Icons.sentiment_very_satisfied_rounded,
          title: 'Riso Frouxo do Grupo',
          winner: byLaughs.first.name,
          detail: 'Enviou ${byLaughs.first.laughCount} risadas no período',
          accentColor: const Color(0xFF00E5A8),
        ),
      );
    } else if (byMedia.first.mediaCount > 0) {
      awards.add(
        WrappedAward(
          icon: Icons.photo_camera_rounded,
          title: 'Repórter do Grupo',
          winner: byMedia.first.name,
          detail: 'Enviou ${byMedia.first.mediaCount} mídias e arquivos',
          accentColor: const Color(0xFF00E5A8),
        ),
      );
    } else if (byEdited.first.editedCount > 0) {
      awards.add(
        WrappedAward(
          icon: Icons.edit_note_rounded,
          title: 'Perfeccionista',
          winner: byEdited.first.name,
          detail: 'Editou ${byEdited.first.editedCount} mensagens',
          accentColor: const Color(0xFF00E5A8),
        ),
      );
    }

    return awards.take(4).toList(growable: false);
  }
}

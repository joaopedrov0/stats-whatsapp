import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../analytics/models/chat_statistics.dart';
import '../../parser/models/parsed_chat.dart';
import 'wrapped_config.dart';

enum WrappedSlideKind {
  intro,
  bigNumbers,
  topParticipants,
  timeline,
  heatmap,
  habits,
  longestMessage,
  awards,
  replyTimeRanking,
  topPairsReveal,
  laughRanking,
  monologueRanking,
  uniqueVocabulary,
  topPhrasesPerUser,
  vocabAndSummary,
}

class WrappedSlideSpec {
  const WrappedSlideSpec({
    required this.kind,
    required this.durationSeconds,
    this.pageIndex = 0,
    this.totalPages = 1,
  });

  final WrappedSlideKind kind;
  final double durationSeconds;
  final int pageIndex;
  final int totalPages;
}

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

class WrappedReplyEntry {
  const WrappedReplyEntry({
    required this.name,
    required this.avgMinutes,
    required this.replyCount,
    required this.color,
  });

  final String name;
  final double avgMinutes;
  final int replyCount;
  final Color color;

  WrappedReplyEntry copyWith({String? name}) => WrappedReplyEntry(
        name: name ?? this.name,
        avgMinutes: avgMinutes,
        replyCount: replyCount,
        color: color,
      );
}

class WrappedPairEntry {
  const WrappedPairEntry({
    required this.userA,
    required this.userB,
    required this.interactions,
    required this.aToB,
    required this.bToA,
  });

  final String userA;
  final String userB;
  final int interactions;
  final int aToB;
  final int bToA;

  WrappedPairEntry copyWith({String? userA, String? userB}) => WrappedPairEntry(
        userA: userA ?? this.userA,
        userB: userB ?? this.userB,
        interactions: interactions,
        aToB: aToB,
        bToA: bToA,
      );
}

class WrappedRankEntry {
  const WrappedRankEntry({
    required this.name,
    required this.value,
    required this.secondaryValue,
    required this.color,
  });

  final String name;
  final int value;
  final int secondaryValue;
  final Color color;

  WrappedRankEntry copyWith({String? name}) => WrappedRankEntry(
        name: name ?? this.name,
        value: value,
        secondaryValue: secondaryValue,
        color: color,
      );
}

class WrappedUserWordsBlock {
  const WrappedUserWordsBlock({
    required this.participant,
    required this.color,
    required this.items,
  });

  final String participant;
  final Color color;
  final List<CountEntry> items;

  WrappedUserWordsBlock copyWith({String? participant}) => WrappedUserWordsBlock(
        participant: participant ?? this.participant,
        color: color,
        items: items,
      );
}

class WrappedStoryData {
  const WrappedStoryData({
    required this.slides,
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
    required this.weekdayHourHeatmap,
    required this.heatmapMaxValue,
    required this.timelinePoints,
    required this.peakTimelineIndex,
    required this.longestMessageText,
    required this.longestMessageSender,
    required this.longestMessageLength,
    required this.longestMessageWords,
    required this.longestMessageDateLabel,
    required this.topParticipants,
    required this.awards,
    required this.replyRanking,
    required this.topPairs,
    required this.totalLaughs,
    required this.mostLaughsDayLabel,
    required this.mostLaughsDayCount,
    required this.laughRanking,
    required this.monologueRanking,
    required this.uniqueVocabUsers,
    required this.allUsersTopPhrases,
    required this.topEmojis,
    required this.topWords,
  });

  static const int usersPerPaginatedSlide = 3;

  final List<WrappedSlideSpec> slides;
  int get slideCount => slides.length;
  double get totalDurationSeconds =>
      slides.fold<double>(0.0, (sum, s) => sum + s.durationSeconds);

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
  final List<List<int>> weekdayHourHeatmap;
  final int heatmapMaxValue;
  final List<WrappedTimelinePoint> timelinePoints;
  final int peakTimelineIndex;

  // Maior mensagem
  final String? longestMessageText;
  final String? longestMessageSender;
  final int longestMessageLength;
  final int longestMessageWords;
  final String? longestMessageDateLabel;

  final List<WrappedParticipantEntry> topParticipants;
  final List<WrappedAward> awards;
  final List<WrappedReplyEntry> replyRanking;
  final List<WrappedPairEntry> topPairs;

  final int totalLaughs;
  final String? mostLaughsDayLabel;
  final int mostLaughsDayCount;
  final List<WrappedRankEntry> laughRanking;
  final List<WrappedRankEntry> monologueRanking;

  /// Vocabulário único (até 5 palavras exclusivas/quase exclusivas) de cada usuário.
  final List<WrappedUserWordsBlock> uniqueVocabUsers;

  /// Top 5 falas mais frequentes de TODOS os usuários (paginado em stories de 3 usuários).
  final List<WrappedUserWordsBlock> allUsersTopPhrases;

  final List<CountEntry> topEmojis;
  final List<CountEntry> topWords;

  static const _weekdayNames = [
    'Segunda-feira',
    'Terça-feira',
    'Quarta-feira',
    'Quinta-feira',
    'Sexta-feira',
    'Sábado',
    'Domingo',
  ];

  /// Gera cópia com todos os nomes anonimizados consistentemente em 1 clique.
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
      slides: slides,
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
      weekdayHourHeatmap: weekdayHourHeatmap,
      heatmapMaxValue: heatmapMaxValue,
      timelinePoints: timelinePoints,
      peakTimelineIndex: peakTimelineIndex,
      longestMessageText: longestMessageText,
      longestMessageSender:
          longestMessageSender != null ? mapName(longestMessageSender!) : null,
      longestMessageLength: longestMessageLength,
      longestMessageWords: longestMessageWords,
      longestMessageDateLabel: longestMessageDateLabel,
      topParticipants: [
        for (final p in topParticipants) p.copyWith(name: mapName(p.name)),
      ],
      awards: [
        for (final a in awards) a.copyWith(winner: mapName(a.winner)),
      ],
      replyRanking: [
        for (final r in replyRanking) r.copyWith(name: mapName(r.name)),
      ],
      topPairs: [
        for (final p in topPairs)
          p.copyWith(userA: mapName(p.userA), userB: mapName(p.userB)),
      ],
      totalLaughs: totalLaughs,
      mostLaughsDayLabel: mostLaughsDayLabel,
      mostLaughsDayCount: mostLaughsDayCount,
      laughRanking: [
        for (final l in laughRanking) l.copyWith(name: mapName(l.name)),
      ],
      monologueRanking: [
        for (final m in monologueRanking) m.copyWith(name: mapName(m.name)),
      ],
      uniqueVocabUsers: [
        for (final u in uniqueVocabUsers)
          u.copyWith(participant: mapName(u.participant)),
      ],
      allUsersTopPhrases: [
        for (final u in allUsersTopPhrases)
          u.copyWith(participant: mapName(u.participant)),
      ],
      topEmojis: topEmojis,
      topWords: topWords,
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

    final participantColorMap = <String, Color>{};
    for (var i = 0; i < stats.participants.length; i++) {
      participantColorMap[stats.participants[i].name] =
          AppTheme.participantColor(i);
    }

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

    // Ranking de tempo médio de resposta (até 10 usuários na tela, do mais rápido ao mais lento)
    final replyCandidates = stats.participants
        .where((p) => p.avgReplyTimeMinutes != null)
        .toList()
      ..sort(
        (a, b) => a.avgReplyTimeMinutes!.compareTo(b.avgReplyTimeMinutes!),
      );
    final replyRanking = replyCandidates
        .take(10)
        .map(
          (p) => WrappedReplyEntry(
            name: p.name,
            avgMinutes: p.avgReplyTimeMinutes!,
            replyCount: p.replyCount,
            color: participantColorMap[p.name] ?? AppTheme.whatsappTeal,
          ),
        )
        .toList(growable: false);

    // Top 5 duplas inseparáveis
    final topPairs = stats.topInteractionPairs
        .take(5)
        .map(
          (p) => WrappedPairEntry(
            userA: p.userA,
            userB: p.userB,
            interactions: p.totalInteractions,
            aToB: p.aToBCount,
            bToA: p.bToACount,
          ),
        )
        .toList(growable: false);

    // Ranking de risômetros (até 7 participantes)
    final laughSorted = stats.participants
        .where((p) => p.laughCount > 0)
        .toList()
      ..sort((a, b) => b.laughCount.compareTo(a.laughCount));
    final laughRanking = laughSorted
        .take(7)
        .map(
          (p) => WrappedRankEntry(
            name: p.name,
            value: p.laughCount,
            secondaryValue: p.messageCount,
            color: participantColorMap[p.name] ?? const Color(0xFFF59E0B),
          ),
        )
        .toList(growable: false);

    // Ranking de monólogos (até 7 participantes)
    final monoSorted = stats.participants
        .where((p) => p.maxMonologueLength >= 2)
        .toList()
      ..sort((a, b) {
        final cmp = b.maxMonologueLength.compareTo(a.maxMonologueLength);
        return cmp != 0 ? cmp : b.monologueCount.compareTo(a.monologueCount);
      });
    final monologueRanking = monoSorted
        .take(7)
        .map(
          (p) => WrappedRankEntry(
            name: p.name,
            value: p.maxMonologueLength,
            secondaryValue: p.monologueCount,
            color: participantColorMap[p.name] ?? const Color(0xFFA855F7),
          ),
        )
        .toList(growable: false);

    // Vocabulário único (até 5 termos exclusivos por usuário)
    final uniqueVocabUsers = <WrappedUserWordsBlock>[
      for (final p in stats.participants)
        if (p.uniqueWords.isNotEmpty)
          WrappedUserWordsBlock(
            participant: p.name,
            color: participantColorMap[p.name] ?? AppTheme.whatsappTeal,
            items: p.uniqueWords.take(5).toList(growable: false),
          ),
    ];

    // Top 5 falas mais frequentes para TODOS os usuários!
    final allUsersTopPhrases = <WrappedUserWordsBlock>[
      for (final p in stats.participants)
        if (p.topPhrases.isNotEmpty)
          WrappedUserWordsBlock(
            participant: p.name,
            color: participantColorMap[p.name] ?? AppTheme.whatsappTeal,
            items: p.topPhrases.take(5).toList(growable: false),
          ),
    ];

    // Monta a lista dinâmica de stories (1 ideia por story, 10s padrão, 5s/revelação nas duplas!)
    const defaultSec = WrappedExportConfig.fixedSecondsPerSlide; // 10.0s
    final slides = <WrappedSlideSpec>[
      const WrappedSlideSpec(kind: WrappedSlideKind.intro, durationSeconds: defaultSec),
      const WrappedSlideSpec(kind: WrappedSlideKind.bigNumbers, durationSeconds: defaultSec),
      const WrappedSlideSpec(kind: WrappedSlideKind.topParticipants, durationSeconds: defaultSec),
      const WrappedSlideSpec(kind: WrappedSlideKind.timeline, durationSeconds: defaultSec),
      const WrappedSlideSpec(kind: WrappedSlideKind.heatmap, durationSeconds: defaultSec),
      const WrappedSlideSpec(kind: WrappedSlideKind.habits, durationSeconds: defaultSec),
      if (stats.longestMessageText != null && stats.longestMessageText!.isNotEmpty)
        const WrappedSlideSpec(kind: WrappedSlideKind.longestMessage, durationSeconds: defaultSec),
      if (awards.isNotEmpty)
        const WrappedSlideSpec(kind: WrappedSlideKind.awards, durationSeconds: defaultSec),
      if (replyRanking.isNotEmpty)
        const WrappedSlideSpec(kind: WrappedSlideKind.replyTimeRanking, durationSeconds: defaultSec),
      if (topPairs.isNotEmpty)
        WrappedSlideSpec(
          kind: WrappedSlideKind.topPairsReveal,
          // 5 segundos por revelação (do 5º ao 1º lugar -> 25s quando há 5 duplas!)
          durationSeconds: math.max(defaultSec, topPairs.length * 5.0),
        ),
      if (laughRanking.isNotEmpty)
        const WrappedSlideSpec(kind: WrappedSlideKind.laughRanking, durationSeconds: defaultSec),
      if (monologueRanking.isNotEmpty)
        const WrappedSlideSpec(kind: WrappedSlideKind.monologueRanking, durationSeconds: defaultSec),
    ];

    // Vocabulário único paginado (3 usuários por story)
    if (uniqueVocabUsers.isNotEmpty) {
      final pages = (uniqueVocabUsers.length / usersPerPaginatedSlide).ceil();
      for (var p = 0; p < pages; p++) {
        slides.add(
          WrappedSlideSpec(
            kind: WrappedSlideKind.uniqueVocabulary,
            durationSeconds: defaultSec,
            pageIndex: p,
            totalPages: pages,
          ),
        );
      }
    }

    // Top 5 falas mais frequentes para TODOS os usuários (3 usuários por story)
    if (allUsersTopPhrases.isNotEmpty) {
      final pages = (allUsersTopPhrases.length / usersPerPaginatedSlide).ceil();
      for (var p = 0; p < pages; p++) {
        slides.add(
          WrappedSlideSpec(
            kind: WrappedSlideKind.topPhrasesPerUser,
            durationSeconds: defaultSec,
            pageIndex: p,
            totalPages: pages,
          ),
        );
      }
    }

    // Slide final: Emojis reais, Palavras mais frequentes (sem #) e Cartão Resumo
    slides.add(
      const WrappedSlideSpec(
        kind: WrappedSlideKind.vocabAndSummary,
        durationSeconds: defaultSec,
      ),
    );

    return WrappedStoryData(
      slides: slides,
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
      weekdayHourHeatmap: stats.weekdayHourHeatmap,
      heatmapMaxValue: stats.heatmapMaxValue,
      timelinePoints: timelinePoints,
      peakTimelineIndex: peakTimelineIdx,
      longestMessageText: stats.longestMessageText,
      longestMessageSender: stats.longestMessageSender,
      longestMessageLength: stats.longestMessageLength,
      longestMessageWords: stats.longestMessageWordCount,
      longestMessageDateLabel: stats.longestMessageTimestamp != null
          ? dateFmt.format(stats.longestMessageTimestamp!)
          : null,
      topParticipants: topParticipants,
      awards: awards,
      replyRanking: replyRanking,
      topPairs: topPairs,
      totalLaughs: stats.totalLaughs,
      mostLaughsDayLabel: stats.mostLaughsDay != null
          ? dateFmt.format(stats.mostLaughsDay!)
          : null,
      mostLaughsDayCount: stats.mostLaughsDayCount,
      laughRanking: laughRanking,
      monologueRanking: monologueRanking,
      uniqueVocabUsers: uniqueVocabUsers,
      allUsersTopPhrases: allUsersTopPhrases,
      topEmojis: stats.topEmojis.take(5).toList(growable: false),
      topWords: stats.topWords.take(8).toList(growable: false),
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

    // Evita que um bot/usuário com apenas 1 resposta roube o título de "Relâmpago nas Respostas"
    final withReplies =
        participants.where((p) => p.avgReplyTimeMinutes != null).toList();
    if (withReplies.isNotEmpty) {
      final frequentRepliers =
          withReplies.where((p) => p.replyCount >= 3).toList();
      final eligible = frequentRepliers.isNotEmpty ? frequentRepliers : withReplies;
      eligible.sort(
        (a, b) => a.avgReplyTimeMinutes!.compareTo(b.avgReplyTimeMinutes!),
      );
      final fastest = eligible.first;
      final mins = fastest.avgReplyTimeMinutes!;
      final formatted = mins < 1
          ? '${(mins * 60).round()} segundos'
          : '${mins.toStringAsFixed(1)} min';
      awards.add(
        WrappedAward(
          icon: Icons.bolt_rounded,
          title: 'Relâmpago nas Respostas',
          winner: fastest.name,
          detail: 'Responde em média em $formatted (${fastest.replyCount} respostas)',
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

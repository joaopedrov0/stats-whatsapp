import 'dart:math' as math;

import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart';

import '../../parser/models/chat_message.dart';
import '../models/analytics_filter.dart';
import '../models/chat_statistics.dart';
import 'stopwords.dart';

class _StatsRequest {
  const _StatsRequest({
    required this.messages,
    required this.filter,
  });

  final List<ChatMessage> messages;
  final AnalyticsFilter filter;
}

/// Motor de estatísticas 100% offline.
/// Suporta execução assíncrona em Isolate via [computeStatistics].
class ChatStatisticsEngine {
  ChatStatisticsEngine._();

  static const int _conversationGapMinutes = 240; // 4 horas

  static final RegExp _urlRegex = RegExp(
    r'(?:https?:\/\/|www\.)[^\s<>()]+',
    caseSensitive: false,
  );

  static final RegExp _wordRegex = RegExp(
    r"[a-zA-ZÀ-ÖØ-öø-ÿ0-9]+(?:'[a-zA-ZÀ-ÖØ-öø-ÿ]+)?",
  );

  /// Detecta grafemas que representam emojis (incluindo sequências ZWJ, bandeiras e keycaps).
  static final RegExp _emojiRegex = RegExp(
    r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{2300}-\u{23FF}\u{2B50}\u{2B55}\u{203C}\u{2049}]',
    unicode: true,
  );

  static Future<ChatStatistics> computeStatistics(
    List<ChatMessage> messages, {
    AnalyticsFilter filter = const AnalyticsFilter(),
  }) {
    // Para conversas pequenas, calcula diretamente sem custo de serialização de Isolate.
    if (messages.length < 2500) {
      return SynchronousFuture(computeSync(messages, filter: filter));
    }
    return compute(
      _computeInIsolate,
      _StatsRequest(messages: messages, filter: filter),
    );
  }

  static ChatStatistics _computeInIsolate(_StatsRequest request) {
    return computeSync(request.messages, filter: request.filter);
  }

  static ChatStatistics computeSync(
    List<ChatMessage> allMessages, {
    AnalyticsFilter filter = const AnalyticsFilter(),
  }) {
    final startBound = filter.startDate != null
        ? DateTime(filter.startDate!.year, filter.startDate!.month, filter.startDate!.day)
        : null;
    final endBound = filter.endDate != null
        ? DateTime(filter.endDate!.year, filter.endDate!.month, filter.endDate!.day, 23, 59, 59, 999)
        : null;

    var systemCount = 0;
    final filteredUserMessages = <ChatMessage>[];

    for (final msg in allMessages) {
      if (startBound != null && msg.timestamp.isBefore(startBound)) continue;
      if (endBound != null && msg.timestamp.isAfter(endBound)) continue;

      if (msg.isSystem || msg.sender == null) {
        systemCount++;
        continue;
      }

      if (filter.selectedParticipants.isNotEmpty &&
          !filter.selectedParticipants.contains(msg.sender)) {
        continue;
      }
      filteredUserMessages.add(msg);
    }

    if (filteredUserMessages.isEmpty) {
      return _emptyStats(systemMessagesCount: systemCount);
    }

    // Garante ordem cronológica para cálculo de streaks, sessões e tempo de resposta.
    filteredUserMessages.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final messagesByHour = List<int>.filled(24, 0);
    final messagesByWeekday = List<int>.filled(7, 0);
    final heatmap = List<List<int>>.generate(7, (_) => List<int>.filled(24, 0));

    final dailyMap = <DateTime, Map<String, int>>{};
    final weeklyMap = <DateTime, Map<String, int>>{};
    final monthlyMap = <DateTime, Map<String, int>>{};
    final dailyTotals = <DateTime, int>{};

    final wordCounts = <String, int>{};
    final emojiCounts = <String, int>{};
    final domainCounts = <String, int>{};
    final mediaBreakdown = <MessageMediaType, int>{};

    final allCharLengths = <int>[];
    final participantAcc = <String, _ParticipantAccumulator>{};

    var textMessagesCount = 0;
    var mediaMessagesCount = 0;
    var editedMessagesCount = 0;
    var deletedMessagesCount = 0;
    var linksCount = 0;
    var emojisCount = 0;
    var totalWords = 0;
    var totalChars = 0;
    var longestLen = 0;
    String? longestSender;

    // Buckets de comprimento de mensagem (em caracteres)
    var b1To20 = 0;
    var b21To50 = 0;
    var b51To100 = 0;
    var b101To250 = 0;
    var b251To500 = 0;
    var b500Plus = 0;

    ChatMessage? previousMsg;

    for (final msg in filteredUserMessages) {
      final sender = msg.sender!;
      final acc = participantAcc.putIfAbsent(
        sender,
        () => _ParticipantAccumulator(
          name: sender,
          firstMessageAt: msg.timestamp,
          lastMessageAt: msg.timestamp,
        ),
      );

      acc.messageCount++;
      if (msg.timestamp.isBefore(acc.firstMessageAt)) {
        acc.firstMessageAt = msg.timestamp;
      }
      if (msg.timestamp.isAfter(acc.lastMessageAt)) {
        acc.lastMessageAt = msg.timestamp;
      }

      final dayKey = msg.dateOnly;
      acc.activeDays.add(dayKey);

      final weekKey = _startOfWeek(dayKey);
      final monthKey = DateTime(dayKey.year, dayKey.month);

      dailyTotals[dayKey] = (dailyTotals[dayKey] ?? 0) + 1;
      final dBucket = dailyMap.putIfAbsent(dayKey, () => <String, int>{});
      dBucket[sender] = (dBucket[sender] ?? 0) + 1;

      final wBucket = weeklyMap.putIfAbsent(weekKey, () => <String, int>{});
      wBucket[sender] = (wBucket[sender] ?? 0) + 1;

      final mBucket = monthlyMap.putIfAbsent(monthKey, () => <String, int>{});
      mBucket[sender] = (mBucket[sender] ?? 0) + 1;

      final hour = msg.timestamp.hour;
      final weekdayIdx = msg.timestamp.weekday - 1; // 0 = Seg .. 6 = Dom
      messagesByHour[hour]++;
      messagesByWeekday[weekdayIdx]++;
      heatmap[weekdayIdx][hour]++;

      // Conversa iniciada & tempo de resposta
      if (previousMsg == null) {
        acc.conversationStarters++;
      } else {
        final gapMinutes = msg.timestamp.difference(previousMsg.timestamp).inSeconds / 60.0;
        if (gapMinutes >= _conversationGapMinutes) {
          acc.conversationStarters++;
        } else if (previousMsg.sender != sender && gapMinutes >= 0) {
          acc.replyTimeSumMinutes += gapMinutes;
          acc.replyCount++;
        }
      }
      previousMsg = msg;

      if (msg.isEdited) {
        editedMessagesCount++;
        acc.editedCount++;
      }
      if (msg.isDeleted) {
        deletedMessagesCount++;
        acc.deletedCount++;
      }
      if (msg.isMedia) {
        mediaMessagesCount++;
        acc.mediaCount++;
        mediaBreakdown[msg.mediaType] = (mediaBreakdown[msg.mediaType] ?? 0) + 1;
      }

      final shouldMeasureLength =
          msg.isTextMessage || (filter.includeMediaInLength && msg.isMedia);
      if (shouldMeasureLength) {
        if (msg.isTextMessage) {
          textMessagesCount++;
          acc.textMessageCount++;
        }

        final charLen = msg.content.characters.length;
        final words = _extractWords(msg.content);
        final wordLen = words.length;

        totalChars += charLen;
        totalWords += wordLen;
        allCharLengths.add(charLen);

        acc.totalCharacters += charLen;
        acc.totalWords += wordLen;
        acc.charLengths.add(charLen);
        if (charLen > acc.maxCharacters) acc.maxCharacters = charLen;

        if (charLen > longestLen) {
          longestLen = charLen;
          longestSender = sender;
        }

        if (charLen <= 20) {
          b1To20++;
        } else if (charLen <= 50) {
          b21To50++;
        } else if (charLen <= 100) {
          b51To100++;
        } else if (charLen <= 250) {
          b101To250++;
        } else if (charLen <= 500) {
          b251To500++;
        } else {
          b500Plus++;
        }

        // Vocabulário, links e emojis apenas em mensagens de texto reais
        if (msg.isTextMessage) {
          final urls = _urlRegex.allMatches(msg.content);
          var msgLinkCount = 0;
          for (final urlMatch in urls) {
            msgLinkCount++;
            final rawUrl = urlMatch.group(0)!;
            final domain = _extractDomain(rawUrl);
            if (domain != null) {
              domainCounts[domain] = (domainCounts[domain] ?? 0) + 1;
            }
          }
          if (msgLinkCount > 0) {
            linksCount += msgLinkCount;
            acc.linkCount += msgLinkCount;
          }

          // Remove URLs antes de contar palavras para não poluir o vocabulário
          final textWithoutUrls = msgLinkCount > 0
              ? msg.content.replaceAll(_urlRegex, ' ')
              : msg.content;
          for (final w in _extractWords(textWithoutUrls)) {
            final lower = w.toLowerCase();
            if (lower.length < 3) continue;
            if (int.tryParse(lower) != null) continue;
            if (kStopwords.contains(lower)) continue;
            wordCounts[lower] = (wordCounts[lower] ?? 0) + 1;
          }

          // Emojis via grapheme clusters
          var msgEmojiCount = 0;
          for (final grapheme in msg.content.characters) {
            if (_emojiRegex.hasMatch(grapheme)) {
              msgEmojiCount++;
              emojiCounts[grapheme] = (emojiCounts[grapheme] ?? 0) + 1;
            }
          }
          if (msgEmojiCount > 0) {
            emojisCount += msgEmojiCount;
            acc.emojiCount += msgEmojiCount;
          }
        }
      }
    }

    final totalMessages = filteredUserMessages.length;
    final firstAt = filteredUserMessages.first.timestamp;
    final lastAt = filteredUserMessages.last.timestamp;
    final firstDay = filteredUserMessages.first.dateOnly;
    final lastDay = filteredUserMessages.last.dateOnly;
    final totalSpanDays = lastDay.difference(firstDay).inDays + 1;
    final activeDaysCount = dailyTotals.length;

    // Maior sequência (streak) de dias consecutivos
    final sortedDays = dailyTotals.keys.toList()..sort();
    var longestStreak = 0;
    var currentStreak = 0;
    DateTime? prevDay;
    for (final day in sortedDays) {
      if (prevDay != null && day.difference(prevDay).inDays == 1) {
        currentStreak++;
      } else {
        currentStreak = 1;
      }
      if (currentStreak > longestStreak) longestStreak = currentStreak;
      prevDay = day;
    }

    // Dia mais ativo
    DateTime? mostActiveDay;
    var mostActiveDayCount = 0;
    dailyTotals.forEach((day, count) {
      if (count > mostActiveDayCount) {
        mostActiveDayCount = count;
        mostActiveDay = day;
      }
    });

    // Hora mais ativa
    var mostActiveHour = 0;
    var mostActiveHourCount = 0;
    for (var h = 0; h < 24; h++) {
      if (messagesByHour[h] > mostActiveHourCount) {
        mostActiveHourCount = messagesByHour[h];
        mostActiveHour = h;
      }
    }

    // Dia da semana mais ativo
    var mostActiveWeekdayIdx = 0;
    var mostActiveWeekdayCount = 0;
    for (var d = 0; d < 7; d++) {
      if (messagesByWeekday[d] > mostActiveWeekdayCount) {
        mostActiveWeekdayCount = messagesByWeekday[d];
        mostActiveWeekdayIdx = d;
      }
    }

    // Heatmap max
    var heatmapMax = 0;
    for (final row in heatmap) {
      for (final val in row) {
        if (val > heatmapMax) heatmapMax = val;
      }
    }

    // Estatísticas por participante
    final participants = participantAcc.values.map((acc) {
      final measuredCount = acc.charLengths.length;
      return ParticipantStats(
        name: acc.name,
        messageCount: acc.messageCount,
        sharePercentage: (acc.messageCount / totalMessages) * 100.0,
        textMessageCount: acc.textMessageCount,
        mediaCount: acc.mediaCount,
        editedCount: acc.editedCount,
        deletedCount: acc.deletedCount,
        linkCount: acc.linkCount,
        emojiCount: acc.emojiCount,
        totalWords: acc.totalWords,
        totalCharacters: acc.totalCharacters,
        avgCharacters: measuredCount == 0 ? 0 : acc.totalCharacters / measuredCount,
        avgWords: measuredCount == 0 ? 0 : acc.totalWords / measuredCount,
        medianCharacters: _median(acc.charLengths),
        maxCharacters: acc.maxCharacters,
        activeDays: acc.activeDays.length,
        conversationStarters: acc.conversationStarters,
        avgReplyTimeMinutes:
            acc.replyCount == 0 ? null : acc.replyTimeSumMinutes / acc.replyCount,
        firstMessageAt: acc.firstMessageAt,
        lastMessageAt: acc.lastMessageAt,
      );
    }).toList()
      ..sort((a, b) => b.messageCount.compareTo(a.messageCount));

    // Séries temporais (com preenchimento de dias/semanas/meses zerados para continuidade real)
    final dailySeries = _buildDailySeries(dailyMap, firstDay, lastDay, totalSpanDays);
    final weeklySeries = _buildWeeklySeries(weeklyMap, firstDay, lastDay);
    final monthlySeries = _buildMonthlySeries(monthlyMap, firstDay, lastDay);

    final measuredTotal = allCharLengths.length;

    return ChatStatistics(
      totalMessages: totalMessages,
      systemMessagesCount: systemCount,
      textMessagesCount: textMessagesCount,
      mediaMessagesCount: mediaMessagesCount,
      editedMessagesCount: editedMessagesCount,
      deletedMessagesCount: deletedMessagesCount,
      linksCount: linksCount,
      emojisCount: emojisCount,
      totalWords: totalWords,
      totalCharacters: totalChars,
      avgCharactersPerMessage: measuredTotal == 0 ? 0 : totalChars / measuredTotal,
      avgWordsPerMessage: measuredTotal == 0 ? 0 : totalWords / measuredTotal,
      medianCharactersPerMessage: _median(allCharLengths),
      longestMessageLength: longestLen,
      longestMessageSender: longestSender,
      firstMessageAt: firstAt,
      lastMessageAt: lastAt,
      totalSpanDays: totalSpanDays,
      activeDaysCount: activeDaysCount,
      avgMessagesPerActiveDay: activeDaysCount == 0 ? 0 : totalMessages / activeDaysCount,
      avgMessagesPerCalendarDay: totalSpanDays == 0 ? 0 : totalMessages / totalSpanDays,
      longestDailyStreak: longestStreak,
      mostActiveDay: mostActiveDay,
      mostActiveDayCount: mostActiveDayCount,
      mostActiveHour: mostActiveHour,
      mostActiveHourCount: mostActiveHourCount,
      mostActiveWeekday: mostActiveWeekdayIdx + 1,
      mostActiveWeekdayCount: mostActiveWeekdayCount,
      participants: participants,
      dailySeries: dailySeries,
      weeklySeries: weeklySeries,
      monthlySeries: monthlySeries,
      messagesByHour: messagesByHour,
      messagesByWeekday: messagesByWeekday,
      weekdayHourHeatmap: heatmap,
      heatmapMaxValue: heatmapMax,
      lengthBuckets: [
        LengthBucket(label: '1–20', minChars: 1, maxChars: 20, count: b1To20),
        LengthBucket(label: '21–50', minChars: 21, maxChars: 50, count: b21To50),
        LengthBucket(label: '51–100', minChars: 51, maxChars: 100, count: b51To100),
        LengthBucket(label: '101–250', minChars: 101, maxChars: 250, count: b101To250),
        LengthBucket(label: '251–500', minChars: 251, maxChars: 500, count: b251To500),
        LengthBucket(label: '500+', minChars: 501, maxChars: null, count: b500Plus),
      ],
      topWords: _topEntries(wordCounts, 30),
      topEmojis: _topEntries(emojiCounts, 20),
      topDomains: _topEntries(domainCounts, 15),
      mediaBreakdown: mediaBreakdown,
    );
  }

  static List<TimeBucketStat> _buildDailySeries(
    Map<DateTime, Map<String, int>> dailyMap,
    DateTime firstDay,
    DateTime lastDay,
    int totalSpanDays,
  ) {
    // Até ~4 anos (1500 dias), preenche todos os dias zerados para um eixo temporal fiel.
    if (totalSpanDays <= 1500) {
      final result = <TimeBucketStat>[];
      for (var i = 0; i < totalSpanDays; i++) {
        final day = DateTime(firstDay.year, firstDay.month, firstDay.day + i);
        final byP = dailyMap[day] ?? const <String, int>{};
        final total = byP.values.fold<int>(0, (s, v) => s + v);
        result.add(TimeBucketStat(bucketStart: day, total: total, byParticipant: byP));
      }
      return result;
    }

    final sortedKeys = dailyMap.keys.toList()..sort();
    return [
      for (final day in sortedKeys)
        TimeBucketStat(
          bucketStart: day,
          total: dailyMap[day]!.values.fold<int>(0, (s, v) => s + v),
          byParticipant: dailyMap[day]!,
        ),
    ];
  }

  static List<TimeBucketStat> _buildWeeklySeries(
    Map<DateTime, Map<String, int>> weeklyMap,
    DateTime firstDay,
    DateTime lastDay,
  ) {
    final startWeek = _startOfWeek(firstDay);
    final endWeek = _startOfWeek(lastDay);
    final totalWeeks = (endWeek.difference(startWeek).inDays ~/ 7) + 1;

    if (totalWeeks <= 600) {
      final result = <TimeBucketStat>[];
      for (var i = 0; i < totalWeeks; i++) {
        final week = DateTime(startWeek.year, startWeek.month, startWeek.day + i * 7);
        final byP = weeklyMap[week] ?? const <String, int>{};
        final total = byP.values.fold<int>(0, (s, v) => s + v);
        result.add(TimeBucketStat(bucketStart: week, total: total, byParticipant: byP));
      }
      return result;
    }

    final sortedKeys = weeklyMap.keys.toList()..sort();
    return [
      for (final w in sortedKeys)
        TimeBucketStat(
          bucketStart: w,
          total: weeklyMap[w]!.values.fold<int>(0, (s, v) => s + v),
          byParticipant: weeklyMap[w]!,
        ),
    ];
  }

  static List<TimeBucketStat> _buildMonthlySeries(
    Map<DateTime, Map<String, int>> monthlyMap,
    DateTime firstDay,
    DateTime lastDay,
  ) {
    final result = <TimeBucketStat>[];
    var year = firstDay.year;
    var month = firstDay.month;
    final endYear = lastDay.year;
    final endMonth = lastDay.month;

    while (year < endYear || (year == endYear && month <= endMonth)) {
      final key = DateTime(year, month);
      final byP = monthlyMap[key] ?? const <String, int>{};
      final total = byP.values.fold<int>(0, (s, v) => s + v);
      result.add(TimeBucketStat(bucketStart: key, total: total, byParticipant: byP));

      month++;
      if (month > 12) {
        month = 1;
        year++;
      }
    }
    return result;
  }

  static DateTime _startOfWeek(DateTime date) {
    final diffToMonday = date.weekday - DateTime.monday;
    return DateTime(date.year, date.month, date.day - diffToMonday);
  }

  static List<String> _extractWords(String text) {
    return _wordRegex.allMatches(text).map((m) => m.group(0)!).toList(growable: false);
  }

  static String? _extractDomain(String rawUrl) {
    var normalized = rawUrl.trim();
    if (!normalized.toLowerCase().startsWith('http://') &&
        !normalized.toLowerCase().startsWith('https://')) {
      normalized = 'https://$normalized';
    }
    // Remove pontuação final comum (vírgula, ponto, parêntese).
    normalized = normalized.replaceAll(RegExp(r'[.,;:!?)\]]+$'), '');
    final uri = Uri.tryParse(normalized);
    if (uri == null || uri.host.isEmpty) return null;
    return uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  }

  static double _median(List<int> values) {
    if (values.isEmpty) return 0;
    final sorted = List<int>.from(values)..sort();
    final mid = sorted.length ~/ 2;
    if (sorted.length.isOdd) {
      return sorted[mid].toDouble();
    }
    return (sorted[mid - 1] + sorted[mid]) / 2.0;
  }

  static List<CountEntry> _topEntries(Map<String, int> map, int limit) {
    final entries = map.entries.toList()
      ..sort((a, b) {
        final cmp = b.value.compareTo(a.value);
        return cmp != 0 ? cmp : a.key.compareTo(b.key);
      });
    return entries
        .take(math.min(limit, entries.length))
        .map((e) => CountEntry(label: e.key, count: e.value))
        .toList(growable: false);
  }

  static ChatStatistics _emptyStats({required int systemMessagesCount}) {
    return ChatStatistics(
      totalMessages: 0,
      systemMessagesCount: systemMessagesCount,
      textMessagesCount: 0,
      mediaMessagesCount: 0,
      editedMessagesCount: 0,
      deletedMessagesCount: 0,
      linksCount: 0,
      emojisCount: 0,
      totalWords: 0,
      totalCharacters: 0,
      avgCharactersPerMessage: 0,
      avgWordsPerMessage: 0,
      medianCharactersPerMessage: 0,
      longestMessageLength: 0,
      longestMessageSender: null,
      firstMessageAt: null,
      lastMessageAt: null,
      totalSpanDays: 0,
      activeDaysCount: 0,
      avgMessagesPerActiveDay: 0,
      avgMessagesPerCalendarDay: 0,
      longestDailyStreak: 0,
      mostActiveDay: null,
      mostActiveDayCount: 0,
      mostActiveHour: 0,
      mostActiveHourCount: 0,
      mostActiveWeekday: 1,
      mostActiveWeekdayCount: 0,
      participants: const [],
      dailySeries: const [],
      weeklySeries: const [],
      monthlySeries: const [],
      messagesByHour: List<int>.filled(24, 0),
      messagesByWeekday: List<int>.filled(7, 0),
      weekdayHourHeatmap: List<List<int>>.generate(7, (_) => List<int>.filled(24, 0)),
      heatmapMaxValue: 0,
      lengthBuckets: const [],
      topWords: const [],
      topEmojis: const [],
      topDomains: const [],
      mediaBreakdown: const {},
    );
  }
}

class _ParticipantAccumulator {
  _ParticipantAccumulator({
    required this.name,
    required this.firstMessageAt,
    required this.lastMessageAt,
  });

  final String name;
  int messageCount = 0;
  int textMessageCount = 0;
  int mediaCount = 0;
  int editedCount = 0;
  int deletedCount = 0;
  int linkCount = 0;
  int emojiCount = 0;
  int totalWords = 0;
  int totalCharacters = 0;
  int maxCharacters = 0;
  int conversationStarters = 0;
  double replyTimeSumMinutes = 0;
  int replyCount = 0;
  DateTime firstMessageAt;
  DateTime lastMessageAt;
  final Set<DateTime> activeDays = <DateTime>{};
  final List<int> charLengths = <int>[];
}

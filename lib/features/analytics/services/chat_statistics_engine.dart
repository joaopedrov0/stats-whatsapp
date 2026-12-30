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
  static const int _interactionWindowMinutes = 120; // 2 horas para duplas inseparáveis
  static const int _monologueThreshold = 4; // >= 4 mensagens seguidas = monólogo

  static final RegExp _urlRegex = RegExp(
    r'(?:https?:\/\/|www\.)[^\s<>()]+',
    caseSensitive: false,
  );

  static final RegExp _wordRegex = RegExp(
    r"[a-zA-ZÀ-ÖØ-öø-ÿ0-9]+(?:'[a-zA-ZÀ-ÖØ-öø-ÿ]+)?",
  );

  /// Detecta grafemas que representam emojis.
  static final RegExp _emojiRegex = RegExp(
    r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{2300}-\u{23FF}\u{2B50}\u{2B55}\u{203C}\u{2049}]',
    unicode: true,
  );

  /// Detecta risadas textuais em PT-BR e EN (ex: kkk, haha, hehe, rsrs, ksks, hua, hue, lol, lmao).
  static final RegExp _laughTextRegex = RegExp(
    r'\b(?:k{3,}|(?:ha){2,}h?|(?:he){2,}h?|(?:hi){2,}h?|(?:hu){2,}h?|'
    r'(?:rs){2,}|(?:ks){2,}k?|(?:hua){2,}|(?:hue){2,}|(?:ahs){2,}|'
    r'lmao+|lmfao+|lol+|rofl+)\b',
    caseSensitive: false,
  );

  /// Emojis clássicos de risada.
  static const Set<String> _laughEmojis = {'😂', '🤣', '😆', '😹'};

  static Future<ChatStatistics> computeStatistics(
    List<ChatMessage> messages, {
    AnalyticsFilter filter = const AnalyticsFilter(),
  }) {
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
        ? DateTime(
            filter.endDate!.year,
            filter.endDate!.month,
            filter.endDate!.day,
            23,
            59,
            59,
            999,
          )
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

      final rawSender = msg.sender!;
      final displaySender = filter.resolveParticipantName(rawSender);

      if (filter.ignoredParticipants.contains(rawSender) ||
          filter.ignoredParticipants.contains(displaySender)) {
        continue;
      }

      if (filter.selectedParticipants.isNotEmpty &&
          !filter.selectedParticipants.contains(rawSender) &&
          !filter.selectedParticipants.contains(displaySender)) {
        continue;
      }
      filteredUserMessages.add(msg);
    }

    if (filteredUserMessages.isEmpty) {
      return _emptyStats(systemMessagesCount: systemCount);
    }

    filteredUserMessages.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final messagesByHour = List<int>.filled(24, 0);
    final messagesByWeekday = List<int>.filled(7, 0);
    final heatmap = List<List<int>>.generate(7, (_) => List<int>.filled(24, 0));

    final dailyMap = <DateTime, Map<String, int>>{};
    final weeklyMap = <DateTime, Map<String, int>>{};
    final monthlyMap = <DateTime, Map<String, int>>{};
    final dailyTotals = <DateTime, int>{};
    final dailyLaughs = <DateTime, int>{};

    final wordCounts = <String, int>{};
    final emojiCounts = <String, int>{};
    final domainCounts = <String, int>{};
    final mediaBreakdown = <MessageMediaType, int>{};

    /// Pares de interação (`"A\u0000B"` com A < B) -> acumulador
    final pairAcc = <String, _PairAccumulator>{};

    final allCharLengths = <int>[];
    final participantAcc = <String, _ParticipantAccumulator>{};

    var textMessagesCount = 0;
    var mediaMessagesCount = 0;
    var editedMessagesCount = 0;
    var deletedMessagesCount = 0;
    var linksCount = 0;
    var emojisCount = 0;
    var totalLaughs = 0;
    var totalWords = 0;
    var totalChars = 0;
    var longestLen = 0;
    var longestWordCount = 0;
    String? longestSender;
    String? longestText;
    DateTime? longestTimestamp;

    var b1To20 = 0;
    var b21To50 = 0;
    var b51To100 = 0;
    var b101To250 = 0;
    var b251To500 = 0;
    var b500Plus = 0;

    ChatMessage? previousMsg;
    String? previousSender;
    String? currentBurstSender;
    var currentBurstLength = 0;

    void flushBurst() {
      final burstSender = currentBurstSender;
      if (burstSender == null || currentBurstLength <= 0) return;
      final acc = participantAcc[burstSender];
      if (acc != null) {
        if (currentBurstLength > acc.maxMonologueLength) {
          acc.maxMonologueLength = currentBurstLength;
        }
        if (currentBurstLength >= _monologueThreshold) {
          acc.monologueCount++;
        }
      }
    }

    for (final msg in filteredUserMessages) {
      final sender = filter.resolveParticipantName(msg.sender!);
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

      // 1b: Detector de monólogos (rajadas consecutivas do mesmo remetente)
      if (currentBurstSender == sender) {
        currentBurstLength++;
      } else {
        flushBurst();
        currentBurstSender = sender;
        currentBurstLength = 1;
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
      final weekdayIdx = msg.timestamp.weekday - 1;
      messagesByHour[hour]++;
      messagesByWeekday[weekdayIdx]++;
      heatmap[weekdayIdx][hour]++;

      // Conversa iniciada, tempo de resposta & 1a Duplas Inseparáveis
      if (previousMsg == null || previousSender == null) {
        acc.conversationStarters++;
      } else {
        final gapMinutes =
            msg.timestamp.difference(previousMsg.timestamp).inSeconds / 60.0;
        if (gapMinutes >= _conversationGapMinutes) {
          acc.conversationStarters++;
        } else if (previousSender != sender && gapMinutes >= 0) {
          acc.replyTimeSumMinutes += gapMinutes;
          acc.replyCount++;

          if (gapMinutes <= _interactionWindowMinutes) {
            final prevSender = previousSender;
            final isAFirst = prevSender.compareTo(sender) < 0;
            final userA = isAFirst ? prevSender : sender;
            final userB = isAFirst ? sender : prevSender;
            final key = '$userA\u0000$userB';
            final pAcc = pairAcc.putIfAbsent(
              key,
              () => _PairAccumulator(userA: userA, userB: userB),
            );
            // prevSender falou e sender respondeu (direção sender -> prevSender ou troca)
            if (sender == userA) {
              pAcc.aToB++;
            } else {
              pAcc.bToA++;
            }
          }
        }
      }
      previousMsg = msg;
      previousSender = sender;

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
          longestWordCount = wordLen;
          longestSender = sender;
          longestText = msg.content;
          longestTimestamp = msg.timestamp;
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

          final textWithoutUrls = msgLinkCount > 0
              ? msg.content.replaceAll(_urlRegex, ' ')
              : msg.content;

          // Rastreia falas completas normalizadas para o Top 5 falas mais frequentes por usuário
          final normalizedPhrase = _normalizePhrase(textWithoutUrls);
          if (normalizedPhrase != null) {
            acc.phraseCounts[normalizedPhrase] =
                (acc.phraseCounts[normalizedPhrase] ?? 0) + 1;
            acc.phraseDisplay.putIfAbsent(
              normalizedPhrase,
              () => textWithoutUrls.trim().replaceAll(RegExp(r'\s+'), ' '),
            );
          }

          // 1c: Risômetro (risadas textuais + emojis de risada)
          var msgLaughs = _laughTextRegex.allMatches(textWithoutUrls).length;

          for (final w in _extractWords(textWithoutUrls)) {
            final lower = w.toLowerCase();
            if (lower.length < 3) continue;
            if (int.tryParse(lower) != null) continue;
            if (kStopwords.contains(lower)) continue;
            if (_laughTextRegex.hasMatch(lower)) continue;
            wordCounts[lower] = (wordCounts[lower] ?? 0) + 1;
            acc.validWordCounts[lower] = (acc.validWordCounts[lower] ?? 0) + 1;
            acc.totalValidWords++;
          }

          var msgEmojiCount = 0;
          for (final grapheme in msg.content.characters) {
            if (_emojiRegex.hasMatch(grapheme)) {
              msgEmojiCount++;
              emojiCounts[grapheme] = (emojiCounts[grapheme] ?? 0) + 1;
              if (_laughEmojis.contains(grapheme)) {
                msgLaughs++;
              }
            }
          }
          if (msgEmojiCount > 0) {
            emojisCount += msgEmojiCount;
            acc.emojiCount += msgEmojiCount;
          }

          if (msgLaughs > 0) {
            totalLaughs += msgLaughs;
            acc.laughCount += msgLaughs;
            dailyLaughs[dayKey] = (dailyLaughs[dayKey] ?? 0) + msgLaughs;
          }
        }
      }
    }

    // Finaliza a última rajada/monólogo
    flushBurst();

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

    // Dia com mais risadas
    DateTime? mostLaughsDay;
    var mostLaughsDayCount = 0;
    dailyLaughs.forEach((day, count) {
      if (count > mostLaughsDayCount) {
        mostLaughsDayCount = count;
        mostLaughsDay = day;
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

    // 1d: Cálculo TF-IDF das Top 5 palavras-assinatura de cada participante
    final userDocFreq = <String, int>{};
    for (final acc in participantAcc.values) {
      for (final word in acc.validWordCounts.keys) {
        userDocFreq[word] = (userDocFreq[word] ?? 0) + 1;
      }
    }
    final numUsers = math.max(1, participantAcc.length);

    List<SignatureWord> computeTop5SignatureWords(_ParticipantAccumulator acc) {
      if (acc.validWordCounts.isEmpty || acc.totalValidWords == 0) {
        return const [];
      }
      // Se o participante tiver palavras usadas >= 2x, filtra palavras raras de 1x para evitar ruído.
      final hasRepeated = acc.validWordCounts.values.any((c) => c >= 2);
      final minCount = hasRepeated ? 2 : 1;

      final scored = <SignatureWord>[];
      acc.validWordCounts.forEach((word, count) {
        if (count < minCount) return;
        final tf = count / acc.totalValidWords;
        final df = userDocFreq[word] ?? 1;
        final idf = math.log((numUsers + 1.0) / (df + 0.5)) + 0.5;
        final freqWeight = math.log(1.0 + count);
        final score = tf * idf * freqWeight;
        scored.add(SignatureWord(word: word, count: count, tfidfScore: score));
      });

      scored.sort((a, b) {
        final cmp = b.tfidfScore.compareTo(a.tfidfScore);
        if (cmp != 0) return cmp;
        final countCmp = b.count.compareTo(a.count);
        return countCmp != 0 ? countCmp : a.word.compareTo(b.word);
      });
      return scored.take(5).toList(growable: false);
    }

    List<CountEntry> computeTop5UniqueWords(_ParticipantAccumulator acc) {
      if (acc.validWordCounts.isEmpty) return const [];
      final uniqueCandidates = <CountEntry>[];

      // Palavras que este usuário usou e praticamente ninguém mais usou (>= 85% do total do grupo)
      final hasRepeated = acc.validWordCounts.values.any((c) => c >= 2);
      final minCount = hasRepeated ? 2 : 1;

      acc.validWordCounts.forEach((word, count) {
        if (count < minCount) return;
        final totalGroupCount = wordCounts[word] ?? count;
        final othersCount = totalGroupCount - count;
        final dominance = totalGroupCount == 0 ? 1.0 : count / totalGroupCount;
        // Exclusiva (ninguém mais usou) ou quase exclusiva (>= 85% e no máx 2 usos pelos demais)
        if (othersCount == 0 || (dominance >= 0.85 && othersCount <= 2)) {
          uniqueCandidates.add(CountEntry(label: word, count: count));
        }
      });

      uniqueCandidates.sort((a, b) {
        final cmp = b.count.compareTo(a.count);
        return cmp != 0 ? cmp : a.label.compareTo(b.label);
      });
      return uniqueCandidates.take(5).toList(growable: false);
    }

    // 1a: Duplas inseparáveis ordenadas
    final topInteractionPairs = pairAcc.values
        .map(
          (p) => InteractionPairStat(
            userA: p.userA,
            userB: p.userB,
            totalInteractions: p.aToB + p.bToA,
            aToBCount: p.aToB,
            bToACount: p.bToA,
          ),
        )
        .toList()
      ..sort((a, b) => b.totalInteractions.compareTo(a.totalInteractions));

    // Estatísticas por participante
    final participants = participantAcc.values.map((acc) {
      final measuredCount = acc.charLengths.length;
      final sigWords = computeTop5SignatureWords(acc);
      final uniqueWords = computeTop5UniqueWords(acc);
      final topPhrases = _computeTop5Phrases(acc, sigWords);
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
        laughCount: acc.laughCount,
        maxMonologueLength: acc.maxMonologueLength,
        monologueCount: acc.monologueCount,
        signatureWords: sigWords,
        uniqueWords: uniqueWords,
        topPhrases: topPhrases,
        totalWords: acc.totalWords,
        totalCharacters: acc.totalCharacters,
        avgCharacters: measuredCount == 0 ? 0 : acc.totalCharacters / measuredCount,
        avgWords: measuredCount == 0 ? 0 : acc.totalWords / measuredCount,
        medianCharacters: _median(acc.charLengths),
        maxCharacters: acc.maxCharacters,
        activeDays: acc.activeDays.length,
        conversationStarters: acc.conversationStarters,
        replyCount: acc.replyCount,
        avgReplyTimeMinutes:
            acc.replyCount == 0 ? null : acc.replyTimeSumMinutes / acc.replyCount,
        firstMessageAt: acc.firstMessageAt,
        lastMessageAt: acc.lastMessageAt,
      );
    }).toList()
      ..sort((a, b) => b.messageCount.compareTo(a.messageCount));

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
      totalLaughs: totalLaughs,
      mostLaughsDay: mostLaughsDay,
      mostLaughsDayCount: mostLaughsDayCount,
      topInteractionPairs: topInteractionPairs.take(10).toList(growable: false),
      totalWords: totalWords,
      totalCharacters: totalChars,
      avgCharactersPerMessage: measuredTotal == 0 ? 0 : totalChars / measuredTotal,
      avgWordsPerMessage: measuredTotal == 0 ? 0 : totalWords / measuredTotal,
      medianCharactersPerMessage: _median(allCharLengths),
      longestMessageLength: longestLen,
      longestMessageWordCount: longestWordCount,
      longestMessageSender: longestSender,
      longestMessageText: longestText,
      longestMessageTimestamp: longestTimestamp,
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

  static String? _normalizePhrase(String raw) {
    final collapsed = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (collapsed.length < 2 || collapsed.length > 72) return null;
    // Ignora mensagens que sejam apenas pontuação/símbolos
    if (!_wordRegex.hasMatch(collapsed)) return null;
    return collapsed.toLowerCase();
  }

  static List<CountEntry> _computeTop5Phrases(
    _ParticipantAccumulator acc,
    List<SignatureWord> fallbackWords,
  ) {
    if (acc.phraseCounts.isEmpty) {
      return [
        for (final w in fallbackWords.take(5))
          CountEntry(label: w.word, count: w.count),
      ];
    }

    // Prioriza falas realmente repetidas (>= 2x); se não houver suficientes, completa com as demais.
    final entries = acc.phraseCounts.entries.toList()
      ..sort((a, b) {
        final cmp = b.value.compareTo(a.value);
        if (cmp != 0) return cmp;
        return a.key.length.compareTo(b.key.length);
      });

    final repeated = entries.where((e) => e.value >= 2).toList();
    final source = repeated.length >= 2 ? repeated : entries;

    return source
        .take(5)
        .map(
          (e) => CountEntry(
            label: acc.phraseDisplay[e.key] ?? e.key,
            count: e.value,
          ),
        )
        .toList(growable: false);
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
      totalLaughs: 0,
      mostLaughsDay: null,
      mostLaughsDayCount: 0,
      topInteractionPairs: const [],
      totalWords: 0,
      totalCharacters: 0,
      avgCharactersPerMessage: 0,
      avgWordsPerMessage: 0,
      medianCharactersPerMessage: 0,
      longestMessageLength: 0,
      longestMessageWordCount: 0,
      longestMessageSender: null,
      longestMessageText: null,
      longestMessageTimestamp: null,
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

class _PairAccumulator {
  _PairAccumulator({required this.userA, required this.userB});

  final String userA;
  final String userB;
  int aToB = 0;
  int bToA = 0;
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
  int laughCount = 0;
  int maxMonologueLength = 0;
  int monologueCount = 0;
  int totalWords = 0;
  int totalCharacters = 0;
  int totalValidWords = 0;
  int maxCharacters = 0;
  int conversationStarters = 0;
  double replyTimeSumMinutes = 0;
  int replyCount = 0;
  DateTime firstMessageAt;
  DateTime lastMessageAt;
  final Set<DateTime> activeDays = <DateTime>{};
  final List<int> charLengths = <int>[];
  final Map<String, int> validWordCounts = <String, int>{};
  final Map<String, int> phraseCounts = <String, int>{};
  final Map<String, String> phraseDisplay = <String, String>{};
}

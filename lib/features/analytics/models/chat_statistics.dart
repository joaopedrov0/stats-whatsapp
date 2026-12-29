import '../../parser/models/chat_message.dart';
import 'analytics_filter.dart';

class TimeBucketStat {
  const TimeBucketStat({
    required this.bucketStart,
    required this.total,
    required this.byParticipant,
  });

  final DateTime bucketStart;
  final int total;
  final Map<String, int> byParticipant;

  int countFor(String participant) => byParticipant[participant] ?? 0;
}

class CountEntry {
  const CountEntry({
    required this.label,
    required this.count,
  });

  final String label;
  final int count;
}

class SignatureWord {
  const SignatureWord({
    required this.word,
    required this.count,
    required this.tfidfScore,
  });

  final String word;
  final int count;
  final double tfidfScore;
}

class InteractionPairStat {
  const InteractionPairStat({
    required this.userA,
    required this.userB,
    required this.totalInteractions,
    required this.aToBCount,
    required this.bToACount,
  });

  final String userA;
  final String userB;
  final int totalInteractions;
  final int aToBCount;
  final int bToACount;
}

class LengthBucket {
  const LengthBucket({
    required this.label,
    required this.minChars,
    required this.maxChars,
    required this.count,
  });

  final String label;
  final int minChars;
  final int? maxChars;
  final int count;
}

class ParticipantStats {
  const ParticipantStats({
    required this.name,
    required this.messageCount,
    required this.sharePercentage,
    required this.textMessageCount,
    required this.mediaCount,
    required this.editedCount,
    required this.deletedCount,
    required this.linkCount,
    required this.emojiCount,
    required this.laughCount,
    required this.maxMonologueLength,
    required this.monologueCount,
    required this.signatureWords,
    required this.uniqueWords,
    required this.topPhrases,
    required this.totalWords,
    required this.totalCharacters,
    required this.avgCharacters,
    required this.avgWords,
    required this.medianCharacters,
    required this.maxCharacters,
    required this.activeDays,
    required this.conversationStarters,
    required this.replyCount,
    required this.avgReplyTimeMinutes,
    required this.firstMessageAt,
    required this.lastMessageAt,
  });

  final String name;
  final int messageCount;
  final double sharePercentage;
  final int textMessageCount;
  final int mediaCount;
  final int editedCount;
  final int deletedCount;
  final int linkCount;
  final int emojiCount;

  /// 1c: Total de risadas enviadas pelo participante (kkk, haha, rsrs, 😂, 🤣, etc.).
  final int laughCount;

  /// 1b: Maior sequência de mensagens seguidas sem interrupção (monólogo).
  final int maxMonologueLength;

  /// 1b: Quantidade de rajadas com >= 4 mensagens seguidas sem resposta.
  final int monologueCount;

  /// 1d: Top 5 palavras-assinatura calculadas por TF-IDF específico do usuário.
  final List<SignatureWord> signatureWords;

  /// Até 5 termos exclusivos (ou quase exclusivos) que este usuário usou e mais ninguém usou.
  final List<CountEntry> uniqueWords;

  /// Top 5 falas/mensagens mais frequentes enviadas pelo usuário.
  final List<CountEntry> topPhrases;

  final int totalWords;
  final int totalCharacters;
  final double avgCharacters;
  final double avgWords;
  final double medianCharacters;
  final int maxCharacters;
  final int activeDays;
  final int conversationStarters;
  final int replyCount;
  final double? avgReplyTimeMinutes;
  final DateTime firstMessageAt;
  final DateTime lastMessageAt;
}

class ChatStatistics {
  const ChatStatistics({
    required this.totalMessages,
    required this.systemMessagesCount,
    required this.textMessagesCount,
    required this.mediaMessagesCount,
    required this.editedMessagesCount,
    required this.deletedMessagesCount,
    required this.linksCount,
    required this.emojisCount,
    required this.totalLaughs,
    required this.mostLaughsDay,
    required this.mostLaughsDayCount,
    required this.topInteractionPairs,
    required this.totalWords,
    required this.totalCharacters,
    required this.avgCharactersPerMessage,
    required this.avgWordsPerMessage,
    required this.medianCharactersPerMessage,
    required this.longestMessageLength,
    required this.longestMessageWordCount,
    required this.longestMessageSender,
    required this.longestMessageText,
    required this.longestMessageTimestamp,
    required this.firstMessageAt,
    required this.lastMessageAt,
    required this.totalSpanDays,
    required this.activeDaysCount,
    required this.avgMessagesPerActiveDay,
    required this.avgMessagesPerCalendarDay,
    required this.longestDailyStreak,
    required this.mostActiveDay,
    required this.mostActiveDayCount,
    required this.mostActiveHour,
    required this.mostActiveHourCount,
    required this.mostActiveWeekday,
    required this.mostActiveWeekdayCount,
    required this.participants,
    required this.dailySeries,
    required this.weeklySeries,
    required this.monthlySeries,
    required this.messagesByHour,
    required this.messagesByWeekday,
    required this.weekdayHourHeatmap,
    required this.heatmapMaxValue,
    required this.lengthBuckets,
    required this.topWords,
    required this.topEmojis,
    required this.topDomains,
    required this.mediaBreakdown,
  });

  final int totalMessages;
  final int systemMessagesCount;
  final int textMessagesCount;
  final int mediaMessagesCount;
  final int editedMessagesCount;
  final int deletedMessagesCount;
  final int linksCount;
  final int emojisCount;

  /// 1c: Risômetro do grupo.
  final int totalLaughs;
  final DateTime? mostLaughsDay;
  final int mostLaughsDayCount;

  /// 1a: Duplas inseparáveis (pares de participantes que mais trocam respostas).
  final List<InteractionPairStat> topInteractionPairs;

  final int totalWords;
  final int totalCharacters;
  final double avgCharactersPerMessage;
  final double avgWordsPerMessage;
  final double medianCharactersPerMessage;
  final int longestMessageLength;
  final int longestMessageWordCount;
  final String? longestMessageSender;
  final String? longestMessageText;
  final DateTime? longestMessageTimestamp;

  final DateTime? firstMessageAt;
  final DateTime? lastMessageAt;
  final int totalSpanDays;
  final int activeDaysCount;
  final double avgMessagesPerActiveDay;
  final double avgMessagesPerCalendarDay;
  final int longestDailyStreak;

  final DateTime? mostActiveDay;
  final int mostActiveDayCount;
  final int mostActiveHour;
  final int mostActiveHourCount;

  /// Dia da semana no padrão `DateTime.weekday`: 1 = Segunda .. 7 = Domingo.
  final int mostActiveWeekday;
  final int mostActiveWeekdayCount;

  /// Participantes ordenados por volume de mensagens (decrescente).
  final List<ParticipantStats> participants;

  final List<TimeBucketStat> dailySeries;
  final List<TimeBucketStat> weeklySeries;
  final List<TimeBucketStat> monthlySeries;

  /// 24 elementos (índices 0..23).
  final List<int> messagesByHour;

  /// 7 elementos (índice 0 = Segunda .. índice 6 = Domingo).
  final List<int> messagesByWeekday;

  /// Matriz 7x24 (`[weekdayIndex][hour]`).
  final List<List<int>> weekdayHourHeatmap;
  final int heatmapMaxValue;

  final List<LengthBucket> lengthBuckets;
  final List<CountEntry> topWords;
  final List<CountEntry> topEmojis;
  final List<CountEntry> topDomains;
  final Map<MessageMediaType, int> mediaBreakdown;

  List<TimeBucketStat> seriesFor(TimeGranularity granularity) {
    switch (granularity) {
      case TimeGranularity.day:
        return dailySeries;
      case TimeGranularity.week:
        return weeklySeries;
      case TimeGranularity.month:
        return monthlySeries;
    }
  }
}

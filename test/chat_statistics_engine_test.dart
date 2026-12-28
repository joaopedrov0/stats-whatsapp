import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stats_whatsapp/features/analytics/models/analytics_filter.dart';
import 'package:stats_whatsapp/features/analytics/services/chat_statistics_engine.dart';
import 'package:stats_whatsapp/features/parser/services/chat_file_loader.dart';
import 'package:stats_whatsapp/features/parser/services/whatsapp_parser.dart';

void main() {
  group('ChatStatisticsEngine', () {
    test('computes daily series, per-user series, averages, streaks, emojis, links and filters', () {
      const chatText = '''
01/03/2026, 09:00 - Messages and calls are end-to-end encrypted.
01/03/2026, 09:05 - Ana: Bom dia projeto flutter 🚀
01/03/2026, 09:10 - Bruno: Bom dia! Veja https://github.com/flutter/flutter 🚀
01/03/2026, 09:15 - Ana: <Mídia oculta>
03/03/2026, 14:00 - Bruno: Voltando depois de um dia sem mensagens
04/03/2026, 14:20 - Ana: Mensagem editada aqui <Mensagem editada>
04/03/2026, 14:25 - Bruno: Mensagem apagada
''';

      final parsed = WhatsAppParser.parseText(
        chatText,
        sourceFileName: 'WhatsApp Chat with Dev.txt',
      );
      final stats = ChatStatisticsEngine.computeSync(parsed.messages);

      expect(stats.totalMessages, 6);
      expect(stats.systemMessagesCount, 1);
      expect(stats.textMessagesCount, 4);
      expect(stats.mediaMessagesCount, 1);
      expect(stats.editedMessagesCount, 1);
      expect(stats.deletedMessagesCount, 1);
      expect(stats.linksCount, 1);
      expect(stats.emojisCount, 2);

      // Span: Mar 1 to Mar 4 = 4 calendar days (with Mar 2 zero-filled!)
      expect(stats.totalSpanDays, 4);
      expect(stats.activeDaysCount, 3);
      expect(stats.dailySeries.length, 4);
      expect(stats.dailySeries[0].total, 3); // Mar 1
      expect(stats.dailySeries[1].total, 0); // Mar 2 (zero-filled gap)
      expect(stats.dailySeries[2].total, 1); // Mar 3
      expect(stats.dailySeries[3].total, 2); // Mar 4

      // Per-user counts on Mar 1
      expect(stats.dailySeries[0].countFor('Ana'), 2);
      expect(stats.dailySeries[0].countFor('Bruno'), 1);

      // Longest streak: Mar 3 & Mar 4 = 2 consecutive days
      expect(stats.longestDailyStreak, 2);

      // Top emojis & domains
      expect(stats.topEmojis.first.label, '🚀');
      expect(stats.topEmojis.first.count, 2);
      expect(stats.topDomains.first.label, 'github.com');

      // Filter by single participant
      final anaOnly = ChatStatisticsEngine.computeSync(
        parsed.messages,
        filter: const AnalyticsFilter(selectedParticipants: {'Ana'}),
      );
      expect(anaOnly.totalMessages, 3);
      expect(anaOnly.participants.length, 1);
      expect(anaOnly.participants.first.name, 'Ana');
      expect(anaOnly.textMessagesCount, 2);
      expect(anaOnly.mediaMessagesCount, 1);
    });

    test('computes accurate stats on user-provided sample_chat.zip', () {
      final bytes = File('test/fixtures/sample_chat.zip').readAsBytesSync();
      final parsed = ChatFileLoader.parseBytesSync(
        bytes,
        fileName: 'WhatsApp Chat with Chat Público experimental.zip',
      );
      final stats = ChatStatisticsEngine.computeSync(parsed.messages);

      expect(stats.totalMessages, 7);
      expect(stats.systemMessagesCount, 2);
      expect(stats.editedMessagesCount, 1);
      expect(stats.participants.length, 2);
      expect(stats.participants[0].name, 'User A');
      expect(stats.participants[0].messageCount, 5);
      expect(stats.participants[1].name, 'User B');
      expect(stats.participants[1].messageCount, 2);
      expect(stats.dailySeries.length, 1);
      expect(stats.dailySeries.first.total, 7);
      expect(stats.avgCharactersPerMessage, greaterThan(15));
      expect(stats.avgWordsPerMessage, greaterThan(2));
    });
  });
}

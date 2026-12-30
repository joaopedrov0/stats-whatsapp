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

    test('computes 1a interaction pairs, 1b monologues, 1c laughs, and 1d TF-IDF top 5 signature words', () {
      const chatText = '''
01/04/2026, 10:00 - Ana: deploy kubernetes docker terraform pipeline
01/04/2026, 10:01 - Bruno: kkkkkk 😂 muito bom receita bolo chocolate
01/04/2026, 10:02 - Ana: deploy kubernetes docker novamente
01/04/2026, 10:03 - Bruno: haha 🤣 bolo chocolate receita forno
01/04/2026, 10:05 - Carla: primeira mensagem seguida
01/04/2026, 10:06 - Carla: segunda mensagem seguida futebol estadio
01/04/2026, 10:07 - Carla: terceira mensagem seguida futebol gol
01/04/2026, 10:08 - Carla: quarta mensagem seguida futebol estadio
01/04/2026, 10:09 - Carla: quinta mensagem seguida futebol estadio
01/04/2026, 10:12 - Ana: rsrsrs deploy kubernetes
01/04/2026, 10:13 - Bruno: kkkk bolo chocolate
''';

      final parsed = WhatsAppParser.parseText(
        chatText,
        sourceFileName: 'WhatsApp Chat with Squad.txt',
      );
      final stats = ChatStatisticsEngine.computeSync(parsed.messages);

      // 1a: Duplas inseparáveis (Ana <-> Bruno tem 4 trocas diretas)
      expect(stats.topInteractionPairs, isNotEmpty);
      expect(stats.topInteractionPairs.first.userA, 'Ana');
      expect(stats.topInteractionPairs.first.userB, 'Bruno');
      expect(stats.topInteractionPairs.first.totalInteractions, 4);

      // 1b: Monólogos (Carla enviou 5 seguidas = 1 monólogo >= 4)
      final carla = stats.participants.firstWhere((p) => p.name == 'Carla');
      expect(carla.maxMonologueLength, 5);
      expect(carla.monologueCount, 1);

      // 1c: Risômetro (Bruno: kkkkkk + 😂 + haha + 🤣 + kkkk = 5; Ana: rsrsrs = 1 => total 6)
      final bruno = stats.participants.firstWhere((p) => p.name == 'Bruno');
      final ana = stats.participants.firstWhere((p) => p.name == 'Ana');
      expect(stats.totalLaughs, 6);
      expect(bruno.laughCount, 5);
      expect(ana.laughCount, 1);
      expect(stats.mostLaughsDay, DateTime(2026, 4, 1));
      expect(stats.mostLaughsDayCount, 6);

      // 1d: Palavras-assinatura TF-IDF (Top 5 por usuário) + Top 5 falas mais frequentes
      expect(ana.signatureWords.length, lessThanOrEqualTo(5));
      expect(ana.signatureWords.map((w) => w.word), containsAll(['deploy', 'kubernetes']));
      expect(bruno.signatureWords.map((w) => w.word), containsAll(['bolo', 'chocolate']));
      expect(carla.signatureWords.map((w) => w.word), containsAll(['futebol', 'estadio']));
      expect(ana.topPhrases, isNotEmpty);
      expect(ana.topPhrases.length, lessThanOrEqualTo(5));

      // Vocabulário único (exclusivo de cada pessoa) + maior mensagem
      expect(ana.uniqueWords.map((w) => w.label), containsAll(['deploy', 'kubernetes']));
      expect(bruno.uniqueWords.map((w) => w.label), containsAll(['bolo', 'chocolate']));
      expect(stats.longestMessageText, isNotNull);
      expect(stats.longestMessageText, contains('deploy kubernetes docker terraform pipeline'));
      expect(stats.longestMessageWordCount, 5);
    });

    test('ignores specified users/bots like Meta AI completely', () {
      const chatText = '''
01/04/2026, 10:00 - Ana: Olá Meta AI, qual a previsão do tempo?
01/04/2026, 10:00 - Meta AI: Olá! Hoje faz sol com máxima de 28 graus.
01/04/2026, 10:05 - Bruno: Boa Ana, vamos sair então!
01/04/2026, 10:08 - Ana: Bora!
''';
      final parsed = WhatsAppParser.parseText(
        chatText,
        sourceFileName: 'WhatsApp Chat with Amigos.txt',
      );
      final stats = ChatStatisticsEngine.computeSync(
        parsed.messages,
        filter: const AnalyticsFilter(ignoredParticipants: {'Meta AI'}),
      );

      expect(stats.totalMessages, 3);
      expect(stats.participants.map((p) => p.name), isNot(contains('Meta AI')));
      expect(stats.participants.map((p) => p.name), containsAll(['Ana', 'Bruno']));
    });

    test('renames participants and merges stats when two contacts share the same alias', () {
      const chatText = '''
01/04/2026, 10:00 - +55 11 99999-0001: Oi pessoal!
01/04/2026, 10:01 - Bruno: Fala João!
01/04/2026, 10:02 - João Antigo: Troquei de número mas sou eu
01/04/2026, 10:03 - Bruno: Show, salvo aqui!
''';
      final parsed = WhatsAppParser.parseText(
        chatText,
        sourceFileName: 'WhatsApp Chat with Galera.txt',
      );
      final stats = ChatStatisticsEngine.computeSync(
        parsed.messages,
        filter: const AnalyticsFilter(
          participantAliases: {
            '+55 11 99999-0001': 'João',
            'João Antigo': 'João',
            'Bruno': 'Brunão',
          },
        ),
      );

      expect(stats.totalMessages, 4);
      expect(stats.participants.length, 2);
      final joao = stats.participants.firstWhere((p) => p.name == 'João');
      final brunao = stats.participants.firstWhere((p) => p.name == 'Brunão');
      expect(joao.messageCount, 2);
      expect(brunao.messageCount, 2);
      expect(stats.topInteractionPairs.first.userA, 'Brunão');
      expect(stats.topInteractionPairs.first.userB, 'João');
    });
  });
}

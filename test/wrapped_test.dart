import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stats_whatsapp/features/analytics/models/analytics_filter.dart';
import 'package:stats_whatsapp/features/analytics/services/chat_statistics_engine.dart';
import 'package:stats_whatsapp/features/parser/services/chat_file_loader.dart';
import 'package:stats_whatsapp/features/parser/services/whatsapp_parser.dart';
import 'package:stats_whatsapp/features/wrapped/models/wrapped_config.dart';
import 'package:stats_whatsapp/features/wrapped/models/wrapped_story_data.dart';
import 'package:stats_whatsapp/features/wrapped/pages/wrapped_stories_page.dart';
import 'package:stats_whatsapp/features/wrapped/services/wrapped_audio_synth.dart';

void main() {
  group('WrappedAudioSynth', () {
    test('synthesizes valid 16-bit stereo 44.1kHz RIFF/WAVE and continuous seamless loops', () {
      for (final preset in [
        WrappedAudioPreset.neonPulse,
        WrappedAudioPreset.lofiChill,
      ]) {
        final wav = WrappedAudioSynth.generateWavSync(
          preset: preset,
          durationSeconds: 2.0,
          seamlessLoop: true,
        );

        expect(wav.length, 44 + 44100 * 2 * 2 * 2);
        expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
        expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
        expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');

        // Confirma que no modo seamlessLoop o áudio segue contínuo até o fim (sem fade-out longo de silêncio)
        final pcm = ByteData.sublistView(wav, 44);
        final nearEndOffset = pcm.lengthInBytes - 44100; // 0.25s antes do final
        var hasSignalNearEnd = false;
        for (var i = nearEndOffset; i < pcm.lengthInBytes - 2000; i += 40) {
          if (pcm.getInt16(i, Endian.little).abs() > 200) {
            hasSignalNearEnd = true;
            break;
          }
        }
        expect(hasSignalNearEnd, isTrue);
      }
    });
  });

  group('WrappedStoryData (1 idea per story + dynamic pagination)', () {
    test('creates dedicated slides for heatmap, longest msg, reply ranking, 5s/reveal pairs, laughs, monologues, unique vocab, and ALL users top phrases', () {
      final buf = StringBuffer();
      final users = ['Ana', 'Bruno', 'Carla', 'Diego', 'Eduarda', 'Felipe', 'Gabi'];
      for (var i = 0; i < 40; i++) {
        final u = users[i % users.length];
        final uniqueWord = 'exclusivo${u.toLowerCase()}';
        final mm = (10 + i).toString().padLeft(2, '0');
        buf.writeln('01/03/2026, 20:$mm - $u: kkkk 😂 $uniqueWord mensagem recorrente de $u');
        buf.writeln('01/03/2026, 20:$mm - $u: $uniqueWord mensagem recorrente de $u');
      }

      final parsed = WhatsAppParser.parseText(
        buf.toString(),
        sourceFileName: 'WhatsApp Chat with Galera.txt',
      );
      final stats = ChatStatisticsEngine.computeSync(parsed.messages);
      final wrapped = WrappedStoryData.fromStatistics(parsed, stats);

      final kinds = wrapped.slides.map((s) => s.kind).toList();
      expect(kinds, contains(WrappedSlideKind.heatmap));
      expect(kinds, contains(WrappedSlideKind.longestMessage));
      expect(kinds, contains(WrappedSlideKind.replyTimeRanking));
      expect(kinds, contains(WrappedSlideKind.topPairsReveal));
      expect(kinds, contains(WrappedSlideKind.laughRanking));
      expect(kinds, contains(WrappedSlideKind.monologueRanking));
      expect(kinds, contains(WrappedSlideKind.uniqueVocabulary));

      // Top 5 duplas = 5 segundos por revelação = 25s
      final pairsSlide =
          wrapped.slides.firstWhere((s) => s.kind == WrappedSlideKind.topPairsReveal);
      expect(wrapped.topPairs.length, 5);
      expect(pairsSlide.durationSeconds, 25.0);

      // 7 usuários -> 3 páginas de Top 5 falas (3 + 3 + 1) cobrindo TODOS os 7 usuários!
      final phraseSlides = wrapped.slides
          .where((s) => s.kind == WrappedSlideKind.topPhrasesPerUser)
          .toList();
      expect(wrapped.allUsersTopPhrases.length, 7);
      expect(phraseSlides.length, 3);
    });

    test('anonymizes all participant and group names consistently', () {
      const sample = '''
01/03/2026, 21:05 - Ana Silva: Boa noite galera!! kkkk deploy kubernetes
01/03/2026, 21:06 - Bruno Souza: Bora!! 😂 receita bolo
01/03/2026, 21:07 - Ana Silva: deploy kubernetes novamente
01/03/2026, 21:08 - Bruno Souza: receita bolo novamente 😂
''';
      final parsed = WhatsAppParser.parseText(
        sample,
        sourceFileName: 'WhatsApp Chat with Grupo Secreto.txt',
      );
      final stats = ChatStatisticsEngine.computeSync(parsed.messages);
      final wrapped = WrappedStoryData.fromStatistics(parsed, stats);

      final numbered = wrapped.anonymized(WrappedAnonymizeMode.numbered);
      expect(numbered.groupName, 'Meu Grupo');
      expect(numbered.topParticipants.map((p) => p.name), ['Pessoa 1', 'Pessoa 2']);
      expect(numbered.longestMessageSender, anyOf('Pessoa 1', 'Pessoa 2'));
      for (final pair in numbered.topPairs) {
        expect(pair.userA, anyOf('Pessoa 1', 'Pessoa 2'));
        expect(pair.userB, anyOf('Pessoa 1', 'Pessoa 2'));
      }

      final initials = wrapped.anonymized(WrappedAnonymizeMode.initials);
      expect(initials.topParticipants.map((p) => p.name), containsAll(['A.S.', 'B.S.']));
    });
  });

  testWidgets('WrappedStoriesPage navigates cleanly across all dynamic stories and opens export dialog', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final bytes = File('test/fixtures/sample_chat.zip').readAsBytesSync();
    final parsed = ChatFileLoader.parseBytesSync(
      bytes,
      fileName: 'WhatsApp Chat with Chat Público experimental.zip',
    );
    final stats = ChatStatisticsEngine.computeSync(parsed.messages);
    final wrapped = WrappedStoryData.fromStatistics(parsed, stats);

    await tester.pumpWidget(
      MaterialApp(
        home: WrappedStoriesPage(
          data: wrapped,
          sourceChat: parsed,
          enableAudio: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('Story 1 de ${wrapped.slideCount}'), findsOneWidget);

    // Testa troca rápida de tema visual e privacidade
    await tester.tap(find.byIcon(Icons.palette_outlined));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Vaporwave'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Meu Grupo'), findsOneWidget);

    // Avança por todos os stories gerados dinamicamente
    for (var s = 2; s <= wrapped.slideCount; s++) {
      await tester.tap(find.byTooltip('Próximo slide'));
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.textContaining('Story $s de ${wrapped.slideCount}'), findsOneWidget);
    }

    // Abre diálogo de exportação
    await tester.tap(find.text('Trilha & Exportar MP4'));
    await tester.pumpAndSettle();

    expect(find.text('Exportar WhatsApp Wrapped'), findsOneWidget);
    expect(find.textContaining('10s padrão'), findsOneWidget);
    expect(find.text('Tema Visual do Wrapped'), findsOneWidget);
  });

  testWidgets('WrappedStoriesPage offers 1-click year filter for multi-year chats', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const multiYearChat = '''
10/05/2025, 10:00 - Ana: Mensagem de 2025
10/05/2025, 10:02 - Bruno: Resposta de 2025
15/03/2026, 14:00 - Ana: Mensagem de 2026
15/03/2026, 14:05 - Bruno: Resposta de 2026
''';
    final parsed = WhatsAppParser.parseText(
      multiYearChat,
      sourceFileName: 'WhatsApp Chat with MultiAno.txt',
    );
    final stats = ChatStatisticsEngine.computeSync(parsed.messages);
    final wrapped = WrappedStoryData.fromStatistics(parsed, stats);

    expect(wrapped.yearLabel, '2025–2026');

    await tester.pumpWidget(
      MaterialApp(
        home: WrappedStoriesPage(
          data: wrapped,
          sourceChat: parsed,
          enableAudio: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('2025–2026'), findsOneWidget);
    expect(find.byIcon(Icons.calendar_month_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.calendar_month_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Somente 2026'), findsOneWidget);
    expect(find.text('Somente 2025'), findsOneWidget);

    await tester.tap(find.text('Somente 2026'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.textContaining('• 2026 •'), findsOneWidget);
  });

  testWidgets('WrappedStoriesPage allows renaming participants live', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const chatText = '''
15/03/2026, 14:00 - +55 11 98888-7777: Fala galera!
15/03/2026, 14:01 - Bruno: Salve!
''';
    final parsed = WhatsAppParser.parseText(
      chatText,
      sourceFileName: 'WhatsApp Chat with Amigos.txt',
    );
    final stats = ChatStatisticsEngine.computeSync(parsed.messages);
    final wrapped = WrappedStoryData.fromStatistics(parsed, stats);
    AnalyticsFilter? syncedFilter;

    await tester.pumpWidget(
      MaterialApp(
        home: WrappedStoriesPage(
          data: wrapped,
          sourceChat: parsed,
          onFilterUpdated: (f) => syncedFilter = f,
          enableAudio: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byIcon(Icons.drive_file_rename_outline_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Renomear usuários'), findsOneWidget);

    // Preenche o campo do número +55 11 98888-7777 com "Lucas"
    final numberField = find.widgetWithText(TextField, '+55 11 98888-7777');
    await tester.enterText(numberField, 'Lucas');
    await tester.pump();

    await tester.tap(find.text('Aplicar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(syncedFilter?.participantAliases['+55 11 98888-7777'], 'Lucas');
  });
}

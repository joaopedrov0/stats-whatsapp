import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stats_whatsapp/features/analytics/services/chat_statistics_engine.dart';
import 'package:stats_whatsapp/features/parser/services/chat_file_loader.dart';
import 'package:stats_whatsapp/features/parser/services/whatsapp_parser.dart';
import 'package:stats_whatsapp/features/wrapped/models/wrapped_config.dart';
import 'package:stats_whatsapp/features/wrapped/models/wrapped_story_data.dart';
import 'package:stats_whatsapp/features/wrapped/pages/wrapped_stories_page.dart';
import 'package:stats_whatsapp/features/wrapped/services/wrapped_audio_synth.dart';

void main() {
  group('WrappedAudioSynth', () {
    test('synthesizes valid 16-bit stereo 44.1kHz RIFF/WAVE files offline', () {
      for (final preset in [
        WrappedAudioPreset.neonPulse,
        WrappedAudioPreset.lofiChill,
      ]) {
        final wav = WrappedAudioSynth.generateWavSync(
          preset: preset,
          durationSeconds: 1.0,
        );

        expect(wav.length, 44 + 44100 * 2 * 2);
        expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
        expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
        expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');

        // Confirma que há sinal de áudio real (não é tudo zero).
        final pcm = ByteData.sublistView(wav, 44);
        var hasNonZero = false;
        for (var i = 0; i < pcm.lengthInBytes; i += 200) {
          if (pcm.getInt16(i, Endian.little) != 0) {
            hasNonZero = true;
            break;
          }
        }
        expect(hasNonZero, isTrue);
      }
    });
  });

  group('WrappedStoryData', () {
    test('builds awards, chronotype, and timeline from multi-day chat', () {
      const sample = '''
01/03/2026, 21:05 - Ana: Boa noite galera!! Vamos começar esse projeto incrível agora 🚀🔥
01/03/2026, 21:06 - Bruno: Bora!! 😂
01/03/2026, 21:08 - Ana: <Mídia oculta>
02/03/2026, 21:15 - Bruno: Atualizei o repositório com todos os gráficos e testes prontos para revisão completa.
03/03/2026, 22:00 - Ana: Ficou sensacional demais 🔥😂
''';
      final parsed = WhatsAppParser.parseText(
        sample,
        sourceFileName: 'WhatsApp Chat with Squad.txt',
      );
      final stats = ChatStatisticsEngine.computeSync(parsed.messages);
      final wrapped = WrappedStoryData.fromStatistics(parsed, stats);

      expect(wrapped.groupName, 'Squad');
      expect(wrapped.totalMessages, 5);
      expect(wrapped.topParticipants.first.name, 'Ana');
      expect(wrapped.groupChronotypeTitle, 'Esquadrão Noturno');
      expect(wrapped.timelinePoints.length, 3);
      expect(wrapped.awards, isNotEmpty);
      expect(wrapped.topEmojis, isNotEmpty);
    });

    test('handles single-day sample_chat.zip cleanly', () {
      final bytes = File('test/fixtures/sample_chat.zip').readAsBytesSync();
      final parsed = ChatFileLoader.parseBytesSync(
        bytes,
        fileName: 'WhatsApp Chat with Chat Público experimental.zip',
      );
      final stats = ChatStatisticsEngine.computeSync(parsed.messages);
      final wrapped = WrappedStoryData.fromStatistics(parsed, stats);

      expect(wrapped.groupName, 'Chat Público experimental');
      expect(wrapped.totalMessages, 7);
      expect(wrapped.timelinePoints.length, 1);
    });
    test('anonymizes all participant and group names consistently (2b)', () {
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
      for (final award in numbered.awards) {
        expect(award.winner, anyOf('Pessoa 1', 'Pessoa 2'));
      }
      expect(numbered.topPairUserA, anyOf('Pessoa 1', 'Pessoa 2'));
      expect(numbered.topPairUserB, anyOf('Pessoa 1', 'Pessoa 2'));

      final initials = wrapped.anonymized(WrappedAnonymizeMode.initials);
      expect(initials.topParticipants.map((p) => p.name), containsAll(['A.S.', 'B.S.']));
    });
  });

  testWidgets('WrappedStoriesPage renders all 8 slides, cycles themes/privacy, and opens export dialog', (tester) async {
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
          enableAudio: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('Slide 1 de 9'), findsOneWidget);

    // Testa troca rápida de tema visual (2c) e privacidade (2b)
    await tester.tap(find.byIcon(Icons.palette_outlined));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Vaporwave'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Meu Grupo'), findsOneWidget);

    // Avança por todos os 9 slides
    for (var s = 2; s <= WrappedStoryData.slideCount; s++) {
      await tester.tap(find.byTooltip('Próximo slide'));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.textContaining('Slide $s de 9'), findsOneWidget);
    }

    // Abre o diálogo de configuração de tema, privacidade, trilha e exportação MP4
    await tester.tap(find.text('Trilha & Exportar MP4'));
    await tester.pumpAndSettle();

    expect(find.text('Exportar WhatsApp Wrapped'), findsOneWidget);
    expect(find.textContaining('10s'), findsOneWidget);
    expect(find.text('Tema Visual do Wrapped'), findsOneWidget);
    expect(find.text('Minimalista Claro'), findsOneWidget);
    expect(find.text('Cyberpunk'), findsOneWidget);
    expect(find.text('Privacidade / Anonimização'), findsOneWidget);
  });
}

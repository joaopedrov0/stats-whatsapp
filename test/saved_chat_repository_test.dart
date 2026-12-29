import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stats_whatsapp/features/parser/services/whatsapp_parser.dart';
import 'package:stats_whatsapp/features/storage/saved_chat_repository.dart';

void main() {
  group('SavedChatRepository (offline local library)', () {
    late Directory tempDir;
    late SavedChatRepository repo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('stats_wa_saved_test_');
      repo = SavedChatRepository(storageDir: tempDir);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('saves, deduplicates, lists, reloads, and deletes parsed chats offline', () async {
      const sample = '''
01/03/2026, 10:00 - Ana: Olá pessoal!
01/03/2026, 10:05 - Bruno: Tudo bem? <Mensagem editada>
01/03/2026, 10:06 - Ana: <Mídia oculta>
''';
      final parsed = WhatsAppParser.parseText(
        sample,
        sourceFileName: 'WhatsApp Chat with Familia.txt',
      );

      final saved1 = await repo.saveChat(parsed);
      expect(saved1.chatName, 'Familia');
      expect(saved1.messageCount, 3);
      expect(saved1.participantCount, 2);

      // Reimportar exatamente a mesma conversa não duplica o registro
      final saved2 = await repo.saveChat(parsed);
      expect(saved2.id, saved1.id);

      final list = await repo.listSaved();
      expect(list.length, 1);

      final reloaded = await repo.loadChat(saved1.id);
      expect(reloaded, isNotNull);
      expect(reloaded!.chatName, 'Familia');
      expect(reloaded.userMessages.length, 3);
      expect(reloaded.userMessages[1].isEdited, isTrue);
      expect(reloaded.userMessages[2].isMedia, isTrue);

      await repo.deleteChat(saved1.id);
      expect(await repo.listSaved(), isEmpty);
      expect(await repo.loadChat(saved1.id), isNull);
    });
  });
}

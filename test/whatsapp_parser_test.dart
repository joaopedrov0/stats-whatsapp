import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stats_whatsapp/features/parser/models/chat_message.dart';
import 'package:stats_whatsapp/features/parser/services/chat_file_loader.dart';
import 'package:stats_whatsapp/features/parser/services/whatsapp_parser.dart';

void main() {
  group('WhatsAppParser & ChatFileLoader', () {
    test('parses real sample ZIP export provided by user (nested txt, MDY, edited)', () {
      final zipFile = File('test/fixtures/sample_chat.zip');
      expect(zipFile.existsSync(), isTrue, reason: 'Sample zip fixture must exist');

      final bytes = zipFile.readAsBytesSync();
      final parsed = ChatFileLoader.parseBytesSync(
        bytes,
        fileName: 'WhatsApp Chat with Chat Público experimental.zip',
      );

      expect(parsed.chatName, 'Chat Público experimental');
      expect(parsed.platformFormat, ChatPlatformFormat.android);
      expect(parsed.detectedDateOrder, DateOrder.mdy);
      expect(parsed.messages.length, 9);
      expect(parsed.systemMessages.length, 2);
      expect(parsed.userMessages.length, 7);
      expect(parsed.participants, {'User A', 'User B'});

      // First message timestamp: 12/28/26, 16:53 -> 2026-12-28 16:53
      expect(parsed.firstMessageAt, DateTime(2026, 12, 28, 16, 53));
      expect(parsed.lastMessageAt, DateTime(2026, 12, 28, 16, 54));

      // Edited message detection & suffix removal
      final editedMsg = parsed.userMessages.firstWhere((m) => m.sender == 'User B');
      expect(editedMsg.isEdited, isTrue);
      expect(editedMsg.content, 'editei a mensagem');
      expect(editedMsg.isMedia, isFalse);
      expect(editedMsg.isDeleted, isFalse);
    });

    test('parses iOS bracketed format with invisible Unicode marks, seconds, and PT-BR DMY', () {
      const sample = '\uFEFF\u200E[28/12/2026, 16:53:12] Maria: Olá pessoal!\n'
          'Segunda linha da mesma mensagem\n'
          '\u200E[28/12/2026, 16:54:05] João: \u200E<Mídia oculta>\n'
          '[28/12/2026, 16:55:00] Maria: Mensagem corrigida <Mensagem editada>\n'
          '[28/12/2026, 16:56:10] João: Mensagem apagada\n';

      final parsed = WhatsAppParser.parseText(
        sample,
        sourceFileName: '_chat.txt',
      );

      expect(parsed.platformFormat, ChatPlatformFormat.ios);
      expect(parsed.detectedDateOrder, DateOrder.dmy);
      expect(parsed.userMessages.length, 4);

      expect(parsed.userMessages[0].timestamp, DateTime(2026, 12, 28, 16, 53, 12));
      expect(
        parsed.userMessages[0].content,
        'Olá pessoal!\nSegunda linha da mesma mensagem',
      );

      expect(parsed.userMessages[1].isMedia, isTrue);
      expect(parsed.userMessages[1].isTextMessage, isFalse);

      expect(parsed.userMessages[2].isEdited, isTrue);
      expect(parsed.userMessages[2].content, 'Mensagem corrigida');

      expect(parsed.userMessages[3].isDeleted, isTrue);
      expect(parsed.userMessages[3].isTextMessage, isFalse);
    });

    test('parses 12-hour AM/PM clock and attached media extensions', () {
      const sample = '12/31/25, 11:59\u202FPM - Alice: Quase meia-noite!\n'
          '01/01/26, 12:01\u202FAM - Bob: IMG-20260101-WA0001.jpg (file attached)\n'
          '01/01/26, 12:05 PM - Alice: <attached: 00000012-AUDIO.opus>\n';

      final parsed = WhatsAppParser.parseText(
        sample,
        sourceFileName: 'WhatsApp Chat with Reveillon.txt',
      );

      expect(parsed.chatName, 'Reveillon');
      expect(parsed.detectedDateOrder, DateOrder.mdy);
      expect(parsed.userMessages.length, 3);
      expect(parsed.userMessages[0].timestamp, DateTime(2025, 12, 31, 23, 59));
      expect(parsed.userMessages[1].timestamp, DateTime(2026, 1, 1, 0, 1));
      expect(parsed.userMessages[1].isMedia, isTrue);
      expect(parsed.userMessages[1].mediaType, MessageMediaType.image);
      expect(parsed.userMessages[2].timestamp, DateTime(2026, 1, 1, 12, 5));
      expect(parsed.userMessages[2].mediaType, MessageMediaType.audio);
    });

    test('auto-detects DMY vs MDY on chronological ambiguous dates <= 12', () {
      const dmyChrono = '01/05/26, 10:00 - Ana: Dia 1\n'
          '02/05/26, 10:00 - Ana: Dia 2\n'
          '03/05/26, 10:00 - Ana: Dia 3\n';

      final parsedDmy = WhatsAppParser.parseText(dmyChrono, sourceFileName: 'a.txt');
      expect(parsedDmy.detectedDateOrder, DateOrder.dmy);
      expect(parsedDmy.userMessages.last.timestamp, DateTime(2026, 5, 3, 10, 0));

      const mdyChrono = '05/01/26, 10:00 - Ana: May 1\n'
          '05/02/26, 10:00 - Ana: May 2\n'
          '05/03/26, 10:00 - Ana: May 3\n';

      final parsedMdy = WhatsAppParser.parseText(mdyChrono, sourceFileName: 'b.txt');
      expect(parsedMdy.detectedDateOrder, DateOrder.mdy);
      expect(parsedMdy.userMessages.last.timestamp, DateTime(2026, 5, 3, 10, 0));
    });
  });
}

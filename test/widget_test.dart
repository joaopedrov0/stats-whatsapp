import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stats_whatsapp/features/dashboard/controllers/chat_controller.dart';
import 'package:stats_whatsapp/features/storage/saved_chat_repository.dart';
import 'package:stats_whatsapp/features/updates/services/github_update_service.dart';
import 'package:stats_whatsapp/main.dart';

ChatController _createTestController(Directory tempDir) {
  final mockService = GitHubUpdateService(
    httpClient: MockClient((_) async => http.Response('{}', 404)),
  );
  return ChatController(
    updateService: mockService,
    savedChatRepository: SavedChatRepository(storageDir: tempDir),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('HomePage renders offline badge and loads demo dashboard across all tabs', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final tempDir = Directory.systemTemp.createTempSync('stats_wa_widget_');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final controller = _createTestController(tempDir);
    addTearDown(controller.dispose);

    await tester.pumpWidget(StatsWhatsAppApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('WhatsApp Stats'), findsOneWidget);
    expect(find.textContaining('100% Offline'), findsOneWidget);
    expect(find.text('Importar conversa (.zip ou .txt)'), findsOneWidget);

    // Load offline demo chat
    await tester.tap(find.text('Ver demonstração offline'));
    await tester.pumpAndSettle();

    expect(find.text('Grupo Demo (Offline)'), findsOneWidget);
    expect(find.text('Total de Mensagens'), findsOneWidget);

    // Navigate through all tabs
    await tester.tap(find.text('Frequência'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Frequência de Mensagens por Pessoa'), findsOneWidget);

    await tester.tap(find.text('Participantes'));
    await tester.pumpAndSettle();
    expect(find.text('Tamanho Médio das Mensagens por Pessoa'), findsOneWidget);

    await tester.tap(find.text('Padrões'));
    await tester.pumpAndSettle();
    expect(find.text('Mapa de Calor: Dia da Semana × Hora do Dia'), findsOneWidget);

    await tester.tap(find.text('Conteúdo'));
    await tester.pumpAndSettle();
    expect(find.text('Distribuição de Tamanho das Mensagens (Caracteres)'), findsOneWidget);
  });

  testWidgets('Dashboard renders real single-day sample_chat.zip cleanly across all tabs', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final tempDir = Directory.systemTemp.createTempSync('stats_wa_widget2_');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final controller = _createTestController(tempDir);
    addTearDown(controller.dispose);

    final bytes = File('test/fixtures/sample_chat.zip').readAsBytesSync();
    await controller.loadFromBytes(
      bytes,
      fileName: 'WhatsApp Chat with Chat Público experimental.zip',
      persistLocally: false,
    );

    await tester.pumpWidget(StatsWhatsAppApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Chat Público experimental'), findsOneWidget);

    for (final tab in ['Frequência', 'Participantes', 'Padrões', 'Conteúdo']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
    }
  });
}

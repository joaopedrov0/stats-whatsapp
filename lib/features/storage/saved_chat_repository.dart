import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../parser/models/chat_message.dart';
import '../parser/models/parsed_chat.dart';

class SavedChatSummary {
  const SavedChatSummary({
    required this.id,
    required this.chatName,
    required this.sourceFileName,
    required this.savedAt,
    required this.messageCount,
    required this.participantCount,
    this.firstMessageAt,
    this.lastMessageAt,
  });

  final String id;
  final String chatName;
  final String sourceFileName;
  final DateTime savedAt;
  final int messageCount;
  final int participantCount;
  final DateTime? firstMessageAt;
  final DateTime? lastMessageAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'chatName': chatName,
        'sourceFileName': sourceFileName,
        'savedAt': savedAt.toIso8601String(),
        'messageCount': messageCount,
        'participantCount': participantCount,
        'firstMessageAt': firstMessageAt?.toIso8601String(),
        'lastMessageAt': lastMessageAt?.toIso8601String(),
      };

  factory SavedChatSummary.fromJson(Map<String, dynamic> json) {
    return SavedChatSummary(
      id: json['id'] as String,
      chatName: json['chatName'] as String,
      sourceFileName: json['sourceFileName'] as String? ?? '',
      savedAt: DateTime.tryParse(json['savedAt'] as String? ?? '') ?? DateTime.now(),
      messageCount: (json['messageCount'] as num? ?? 0).toInt(),
      participantCount: (json['participantCount'] as num? ?? 0).toInt(),
      firstMessageAt: json['firstMessageAt'] != null
          ? DateTime.tryParse(json['firstMessageAt'] as String)
          : null,
      lastMessageAt: json['lastMessageAt'] != null
          ? DateTime.tryParse(json['lastMessageAt'] as String)
          : null,
    );
  }
}

/// Repositório 100% offline para salvar e reabrir análises de conversas importadas.
/// Os arquivos ficam compactados em gzip localmente no diretório privado do app.
class SavedChatRepository {
  SavedChatRepository({Directory? storageDir}) : _overrideDir = storageDir;

  final Directory? _overrideDir;

  Future<Directory> _resolveDir() async {
    if (_overrideDir != null) {
      await _overrideDir.create(recursive: true);
      return _overrideDir;
    }
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}saved_chats');
    await dir.create(recursive: true);
    return dir;
  }

  Future<File> _indexFile() async {
    final dir = await _resolveDir();
    return File('${dir.path}${Platform.pathSeparator}index.json');
  }

  Future<File> _payloadFile(String id) async {
    final dir = await _resolveDir();
    return File('${dir.path}${Platform.pathSeparator}$id.json.gz');
  }

  Future<List<SavedChatSummary>> listSaved() async {
    try {
      final idxFile = await _indexFile();
      if (!await idxFile.exists()) return const [];
      final raw = jsonDecode(await idxFile.readAsString()) as List<dynamic>;
      final list = raw
          .whereType<Map<String, dynamic>>()
          .map(SavedChatSummary.fromJson)
          .toList()
        ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
      return list;
    } catch (_) {
      return const [];
    }
  }

  /// Salva uma conversa importada localmente (atualiza se já existir o mesmo chat/período).
  Future<SavedChatSummary> saveChat(ParsedChat chat) async {
    final existing = await listSaved();
    final userMsgsCount = chat.userMessages.length;

    // Deduplica se o usuário reimportar exatamente a mesma conversa/período
    final matchIdx = existing.indexWhere(
      (s) =>
          s.chatName == chat.chatName &&
          s.messageCount == userMsgsCount &&
          s.firstMessageAt == chat.firstMessageAt &&
          s.lastMessageAt == chat.lastMessageAt,
    );

    final id = matchIdx >= 0
        ? existing[matchIdx].id
        : 'chat_${DateTime.now().microsecondsSinceEpoch}';

    final summary = SavedChatSummary(
      id: id,
      chatName: chat.chatName,
      sourceFileName: chat.sourceFileName,
      savedAt: DateTime.now(),
      messageCount: userMsgsCount,
      participantCount: chat.participants.length,
      firstMessageAt: chat.firstMessageAt,
      lastMessageAt: chat.lastMessageAt,
    );

    final payload = _serializeParsedChat(chat);
    final compressed = gzip.encode(utf8.encode(jsonEncode(payload)));
    final pFile = await _payloadFile(id);
    await pFile.writeAsBytes(compressed, flush: true);

    final updated = List<SavedChatSummary>.from(existing);
    if (matchIdx >= 0) {
      updated[matchIdx] = summary;
    } else {
      updated.insert(0, summary);
    }
    updated.sort((a, b) => b.savedAt.compareTo(a.savedAt));

    final idxFile = await _indexFile();
    await idxFile.writeAsString(
      jsonEncode(updated.map((e) => e.toJson()).toList()),
      flush: true,
    );

    return summary;
  }

  /// Reabre uma conversa salva anteriormente.
  Future<ParsedChat?> loadChat(String id) async {
    final pFile = await _payloadFile(id);
    if (!await pFile.exists()) return null;
    final compressed = await pFile.readAsBytes();
    final decoded = utf8.decode(gzip.decode(compressed));
    final map = jsonDecode(decoded) as Map<String, dynamic>;
    return _deserializeParsedChat(map);
  }

  /// Remove uma conversa salva do dispositivo.
  Future<void> deleteChat(String id) async {
    final existing = await listSaved();
    final updated = existing.where((e) => e.id != id).toList();

    final pFile = await _payloadFile(id);
    if (await pFile.exists()) {
      await pFile.delete();
    }

    final idxFile = await _indexFile();
    await idxFile.writeAsString(
      jsonEncode(updated.map((e) => e.toJson()).toList()),
      flush: true,
    );
  }

  static Map<String, dynamic> _serializeParsedChat(ParsedChat chat) {
    return {
      'chatName': chat.chatName,
      'sourceFileName': chat.sourceFileName,
      'extractedTxtFileName': chat.extractedTxtFileName,
      'platformFormat': chat.platformFormat.name,
      'detectedDateOrder': chat.detectedDateOrder.name,
      'rawLineCount': chat.rawLineCount,
      'messages': [
        for (final m in chat.messages)
          {
            't': m.timestamp.millisecondsSinceEpoch,
            if (m.sender != null) 's': m.sender,
            'c': m.content,
            if (m.rawContent != m.content) 'r': m.rawContent,
            if (m.isSystem) 'sys': true,
            if (m.isEdited) 'ed': true,
            if (m.isDeleted) 'del': true,
            if (m.isMedia) 'med': m.mediaType.name,
          },
      ],
    };
  }

  static ParsedChat _deserializeParsedChat(Map<String, dynamic> json) {
    final rawMessages = (json['messages'] as List<dynamic>? ?? const []);
    final messages = rawMessages.whereType<Map<String, dynamic>>().map((m) {
      final content = m['c'] as String? ?? '';
      final mediaName = m['med'] as String?;
      final mediaType = mediaName != null
          ? MessageMediaType.values.firstWhere(
              (v) => v.name == mediaName,
              orElse: () => MessageMediaType.generic,
            )
          : MessageMediaType.none;
      return ChatMessage(
        timestamp: DateTime.fromMillisecondsSinceEpoch((m['t'] as num).toInt()),
        sender: m['s'] as String?,
        content: content,
        rawContent: m['r'] as String? ?? content,
        isSystem: m['sys'] == true,
        isEdited: m['ed'] == true,
        isDeleted: m['del'] == true,
        isMedia: mediaType != MessageMediaType.none,
        mediaType: mediaType,
      );
    }).toList(growable: false);

    return ParsedChat(
      chatName: json['chatName'] as String? ?? 'Conversa do WhatsApp',
      sourceFileName: json['sourceFileName'] as String? ?? '',
      extractedTxtFileName: json['extractedTxtFileName'] as String?,
      platformFormat: ChatPlatformFormat.values.firstWhere(
        (v) => v.name == json['platformFormat'],
        orElse: () => ChatPlatformFormat.unknown,
      ),
      detectedDateOrder: DateOrder.values.firstWhere(
        (v) => v.name == json['detectedDateOrder'],
        orElse: () => DateOrder.dmy,
      ),
      rawLineCount: (json['rawLineCount'] as num? ?? messages.length).toInt(),
      messages: messages,
    );
  }
}

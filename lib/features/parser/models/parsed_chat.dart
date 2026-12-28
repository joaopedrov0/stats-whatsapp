import 'chat_message.dart';

class ParsedChat {
  const ParsedChat({
    required this.chatName,
    required this.sourceFileName,
    required this.messages,
    required this.platformFormat,
    required this.detectedDateOrder,
    required this.rawLineCount,
    this.extractedTxtFileName,
  });

  final String chatName;
  final String sourceFileName;
  final String? extractedTxtFileName;
  final List<ChatMessage> messages;
  final ChatPlatformFormat platformFormat;
  final DateOrder detectedDateOrder;
  final int rawLineCount;

  List<ChatMessage> get userMessages =>
      messages.where((m) => !m.isSystem).toList(growable: false);

  List<ChatMessage> get systemMessages =>
      messages.where((m) => m.isSystem).toList(growable: false);

  Set<String> get participants => {
        for (final m in messages)
          if (!m.isSystem && m.sender != null) m.sender!,
      };

  DateTime? get firstMessageAt =>
      messages.isEmpty ? null : messages.first.timestamp;

  DateTime? get lastMessageAt =>
      messages.isEmpty ? null : messages.last.timestamp;
}

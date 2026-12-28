enum MessageMediaType {
  none,
  generic,
  image,
  video,
  audio,
  sticker,
  gif,
  document,
  contact,
  location,
}

enum ChatPlatformFormat {
  android,
  ios,
  mixed,
  unknown,
}

enum DateOrder {
  dmy,
  mdy,
  ymd,
}

enum DateOrderPreference {
  auto,
  dmy,
  mdy,
  ymd,
}

class ChatMessage {
  const ChatMessage({
    required this.timestamp,
    required this.sender,
    required this.content,
    required this.rawContent,
    this.isSystem = false,
    this.isEdited = false,
    this.isDeleted = false,
    this.isMedia = false,
    this.mediaType = MessageMediaType.none,
  });

  final DateTime timestamp;

  /// Nome do remetente. `null` quando [isSystem] é `true`.
  final String? sender;

  /// Conteúdo limpo (sem sufixos como `<This message was edited>`).
  final String content;

  /// Conteúdo original conforme exportado.
  final String rawContent;

  final bool isSystem;
  final bool isEdited;
  final bool isDeleted;
  final bool isMedia;
  final MessageMediaType mediaType;

  /// Indica se a mensagem contém texto analisável para tamanho/vocabulário.
  bool get isTextMessage => !isSystem && !isMedia && !isDeleted;

  /// Retorna a data normalizada para meia-noite (ano, mês, dia).
  DateTime get dateOnly =>
      DateTime(timestamp.year, timestamp.month, timestamp.day);
}

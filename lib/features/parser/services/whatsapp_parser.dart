import 'dart:math' as math;

import '../models/chat_message.dart';
import '../models/parsed_chat.dart';

/// Parser offline e multiplataforma para arquivos `.txt` exportados pelo WhatsApp
/// (Android e iOS, formatos de data DMY / MDY / YMD, relógio 12h/24h,
/// mensagens multilinha, mídias ocultas/anexadas, mensagens editadas e apagadas).
class WhatsAppParser {
  WhatsAppParser._();

  /// Caracteres invisíveis de direção / BOM comuns em exportações do WhatsApp (especialmente iOS).
  static final RegExp _invisibleCharsRegex = RegExp(
    r'[\uFEFF\u200E\u200F\u202A-\u202E\u2066-\u2069]',
  );

  /// Espaços não-quebráveis comuns antes de AM/PM (ex: U+202F Narrow No-Break Space).
  static final RegExp _specialSpacesRegex = RegExp(r'[\u00A0\u202F\u2007]');

  /// Cabeçalho no formato Android:
  /// Exemplos:
  /// - `12/28/26, 16:53 - User A: Olá`
  /// - `28/12/2026 16:53 - User A: Olá`
  /// - `28.12.2026, 16:53:10 - User A: Olá`
  /// - `2026-12-28, 4:53 PM - User A: Olá`
  /// - `28/12/2026, 4:53 p. m. - User A: Olá`
  static final RegExp _androidHeaderRegex = RegExp(
    r'^(\d{1,4})([./-])(\d{1,2})\2(\d{1,4}),?\s+'
    r'(\d{1,2}):(\d{2})(?::(\d{2}))?'
    r'(?:\s*([AaPp]\.?\s*[Mm]\.?))?'
    r'\s*[-–—]\s*(.*)$',
  );

  /// Cabeçalho no formato iOS:
  /// Exemplos:
  /// - `[28/12/2026, 16:53:12] User A: Olá`
  /// - `[12/28/26, 4:53:12 PM] User A: Olá`
  /// - `[28/12/2026 16:53:12] User A: Olá`
  static final RegExp _iosHeaderRegex = RegExp(
    r'^\[(\d{1,4})([./-])(\d{1,2})\2(\d{1,4}),?\s+'
    r'(\d{1,2}):(\d{2})(?::(\d{2}))?'
    r'(?:\s*([AaPp]\.?\s*[Mm]\.?))?\]\s*(.*)$',
  );

  /// Tags de mensagem editada em múltiplos idiomas.
  static final RegExp _editedTagRegex = RegExp(
    r'\s*<\s*(?:This message was edited|Mensagem editada|'
    r'Se editó este mensaje|Diese Nachricht wurde bearbeitet|'
    r'Ce message a été modifié|Questo messaggio è stato modificato)\s*>\s*$',
    caseSensitive: false,
  );

  /// Padrões de mensagens apagadas.
  static final RegExp _deletedRegex = RegExp(
    r'^(?:This message was deleted\.?|You deleted this message\.?|'
    r'Mensagem apagada\.?|Você apagou esta mensagem\.?|'
    r'Esta mensagem foi apagada\.?|'
    r'Se eliminó este mensaje\.?|Eliminaste este mensaje\.?|'
    r'Diese Nachricht wurde gelöscht\.?|Ce message a été supprimé\.?)$',
    caseSensitive: false,
  );

  /// Padrões de anexos explícitos (exportação com mídia).
  static final RegExp _attachedFileRegex = RegExp(
    r'^(?:<\s*(?:attached|anexado|adjunto):\s*(.+?)\s*>|'
    r'(.+?)\s*\((?:file attached|arquivo anexado|archivo adjunto|Datei angehängt|fichier joint)\))$',
    caseSensitive: false,
  );

  /// Padrões comuns de eventos de sistema que podem conter `:` no texto.
  static final List<RegExp> _knownSystemBodyPatterns = [
    RegExp(r'^Messages and calls are end-to-end encrypted', caseSensitive: false),
    RegExp(r'^As mensagens e (?:as )?chamadas são protegidas com a criptografia', caseSensitive: false),
    RegExp(r'^Los mensajes y las llamadas están cifrados', caseSensitive: false),
    RegExp(r'changed the subject from .+ to .+', caseSensitive: false),
    RegExp(r'changed the group description', caseSensitive: false),
    RegExp(r'alterou o assunto de .+ para .+', caseSensitive: false),
    RegExp(r'alterou a descrição do grupo', caseSensitive: false),
    RegExp(r'mudou a descrição do grupo', caseSensitive: false),
    RegExp(r'created group\b', caseSensitive: false),
    RegExp(r'criou o grupo\b', caseSensitive: false),
    RegExp(r'security code changed', caseSensitive: false),
    RegExp(r'código de segurança .* mudou', caseSensitive: false),
  ];

  /// Analisa o texto completo de uma exportação do WhatsApp.
  static ParsedChat parseText(
    String rawText, {
    required String sourceFileName,
    String? extractedTxtFileName,
    DateOrderPreference dateOrderPreference = DateOrderPreference.auto,
  }) {
    final normalizedText = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final rawLines = normalizedText.split('\n');

    final entries = <_RawEntry>[];
    var androidCount = 0;
    var iosCount = 0;

    for (final rawLine in rawLines) {
      final cleaned = _cleanLine(rawLine);
      final matchResult = _matchHeader(cleaned);
      if (matchResult != null) {
        if (matchResult.isIos) {
          iosCount++;
        } else {
          androidCount++;
        }
        entries.add(matchResult);
      } else if (entries.isNotEmpty) {
        // Linha de continuação de mensagem multilinha.
        entries.last.bodyLines.add(cleaned);
      }
    }

    final platformFormat = _resolvePlatform(androidCount, iosCount);
    final dateOrder = _resolveDateOrder(entries, dateOrderPreference);

    final messages = <ChatMessage>[];
    for (final entry in entries) {
      final timestamp = _buildTimestamp(entry, dateOrder);
      if (timestamp == null) continue;

      final fullRest = entry.bodyLines.join('\n');
      final parsed = _parseRest(timestamp, fullRest);
      messages.add(parsed);
    }

    final chatName = extractChatName(extractedTxtFileName ?? sourceFileName);

    return ParsedChat(
      chatName: chatName,
      sourceFileName: sourceFileName,
      extractedTxtFileName: extractedTxtFileName,
      messages: messages,
      platformFormat: platformFormat,
      detectedDateOrder: dateOrder,
      rawLineCount: rawLines.length,
    );
  }

  /// Extrai um nome amigável da conversa a partir do nome do arquivo `.txt` ou `.zip`.
  static String extractChatName(String fileName) {
    var base = fileName.replaceAll('\\', '/').split('/').last;
    base = base.replaceAll(RegExp(r'\.(txt|zip)$', caseSensitive: false), '');

    final prefixes = [
      RegExp(r'^WhatsApp Chat with\s+', caseSensitive: false),
      RegExp(r'^Conversa do WhatsApp com\s+', caseSensitive: false),
      RegExp(r'^Chat de WhatsApp con\s+', caseSensitive: false),
      RegExp(r'^WhatsApp-Chat mit\s+', caseSensitive: false),
      RegExp(r'^Discussion WhatsApp avec\s+', caseSensitive: false),
      RegExp(r'^Chat WhatsApp con\s+', caseSensitive: false),
    ];

    for (final prefix in prefixes) {
      if (prefix.hasMatch(base)) {
        base = base.replaceFirst(prefix, '');
        break;
      }
    }

    final trimmed = base.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == '_chat') {
      return 'Conversa do WhatsApp';
    }
    return trimmed;
  }

  static String _cleanLine(String line) {
    return line
        .replaceAll(_invisibleCharsRegex, '')
        .replaceAll(_specialSpacesRegex, ' ');
  }

  static _RawEntry? _matchHeader(String line) {
    if (line.isEmpty) return null;

    var isIos = false;
    RegExpMatch? match;

    if (line.startsWith('[')) {
      match = _iosHeaderRegex.firstMatch(line);
      isIos = match != null;
    }

    match ??= _androidHeaderRegex.firstMatch(line);
    if (match == null) return null;

    final p1 = int.tryParse(match.group(1)!);
    final p2 = int.tryParse(match.group(3)!);
    final p3 = int.tryParse(match.group(4)!);
    final hour = int.tryParse(match.group(5)!);
    final minute = int.tryParse(match.group(6)!);
    final second = match.group(7) != null ? int.tryParse(match.group(7)!) : 0;
    final amPm = match.group(8);
    final rest = match.group(9) ?? '';

    if (p1 == null ||
        p2 == null ||
        p3 == null ||
        hour == null ||
        minute == null ||
        second == null) {
      return null;
    }

    if (hour > 23 || minute > 59 || second > 59) return null;
    if (amPm != null && (hour < 1 || hour > 12)) return null;

    return _RawEntry(
      part1: p1,
      part2: p2,
      part3: p3,
      part1Length: match.group(1)!.length,
      hour: hour,
      minute: minute,
      second: second,
      amPm: amPm,
      isIos: isIos,
      bodyLines: [rest],
    );
  }

  static ChatPlatformFormat _resolvePlatform(int androidCount, int iosCount) {
    if (androidCount == 0 && iosCount == 0) return ChatPlatformFormat.unknown;
    if (androidCount > 0 && iosCount == 0) return ChatPlatformFormat.android;
    if (iosCount > 0 && androidCount == 0) return ChatPlatformFormat.ios;
    return ChatPlatformFormat.mixed;
  }

  /// Auto-detecta a ordem da data (`DMY`, `MDY` ou `YMD`) analisando todas as
  /// entradas do arquivo. Evita erros entre exportações em inglês (`12/28/26`)
  /// e português (`28/12/26`).
  static DateOrder _resolveDateOrder(
    List<_RawEntry> entries,
    DateOrderPreference preference,
  ) {
    switch (preference) {
      case DateOrderPreference.dmy:
        return DateOrder.dmy;
      case DateOrderPreference.mdy:
        return DateOrder.mdy;
      case DateOrderPreference.ymd:
        return DateOrder.ymd;
      case DateOrderPreference.auto:
        break;
    }

    if (entries.isEmpty) return DateOrder.dmy;

    // 1. Se a primeira parte tiver 4 dígitos (ex: 2026-12-28), é YMD.
    if (entries.any((e) => e.part1Length == 4 || e.part1 > 31)) {
      return DateOrder.ymd;
    }

    // 2. Checa valores inequívocos (> 12 só pode ser dia).
    var dmyVotes = 0;
    var mdyVotes = 0;
    for (final e in entries) {
      if (e.part1 > 12 && e.part2 <= 12) dmyVotes++;
      if (e.part2 > 12 && e.part1 <= 12) mdyVotes++;
    }
    if (dmyVotes > mdyVotes) return DateOrder.dmy;
    if (mdyVotes > dmyVotes) return DateOrder.mdy;

    // 3. Caso todas as datas tenham ambos os valores <= 12, avalia qual hipótese
    // produz menos "saltos para trás" e menos transições bruscas de mês.
    var dmyBackward = 0;
    var mdyBackward = 0;
    var dmySpanScore = 0;
    var mdySpanScore = 0;

    DateTime? prevDmy;
    DateTime? prevMdy;
    for (final e in entries) {
      final dmy = _buildTimestamp(e, DateOrder.dmy);
      final mdy = _buildTimestamp(e, DateOrder.mdy);

      if (dmy != null && prevDmy != null) {
        final diff = dmy.difference(prevDmy).inMinutes;
        if (diff < 0) {
          dmyBackward++;
        } else {
          dmySpanScore += math.min(diff, 60 * 24 * 60);
        }
      }
      if (mdy != null && prevMdy != null) {
        final diff = mdy.difference(prevMdy).inMinutes;
        if (diff < 0) {
          mdyBackward++;
        } else {
          mdySpanScore += math.min(diff, 60 * 24 * 60);
        }
      }

      prevDmy = dmy ?? prevDmy;
      prevMdy = mdy ?? prevMdy;
    }

    if (dmyBackward != mdyBackward) {
      return dmyBackward < mdyBackward ? DateOrder.dmy : DateOrder.mdy;
    }
    if (dmySpanScore != mdySpanScore) {
      return dmySpanScore <= mdySpanScore ? DateOrder.dmy : DateOrder.mdy;
    }

    // Padrão brasileiro/europeu quando 100% ambíguo (ex: apenas 1 dia 05/05/26).
    return DateOrder.dmy;
  }

  static DateTime? _buildTimestamp(_RawEntry entry, DateOrder order) {
    int year;
    int month;
    int day;

    switch (order) {
      case DateOrder.dmy:
        day = entry.part1;
        month = entry.part2;
        year = entry.part3;
      case DateOrder.mdy:
        month = entry.part1;
        day = entry.part2;
        year = entry.part3;
      case DateOrder.ymd:
        year = entry.part1;
        month = entry.part2;
        day = entry.part3;
    }

    if (year < 100) {
      year += year >= 70 ? 1900 : 2000;
    }

    if (month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }

    var hour24 = entry.hour;
    if (entry.amPm != null) {
      final normalized = entry.amPm!.toLowerCase().replaceAll(RegExp(r'[\s.]'), '');
      if (normalized == 'pm' && hour24 < 12) {
        hour24 += 12;
      } else if (normalized == 'am' && hour24 == 12) {
        hour24 = 0;
      }
    }

    final candidate = DateTime(year, month, day, hour24, entry.minute, entry.second);
    // Verifica se o DateTime não deu overflow (ex: 31 de fevereiro).
    if (candidate.year != year || candidate.month != month || candidate.day != day) {
      return null;
    }
    return candidate;
  }

  static ChatMessage _parseRest(DateTime timestamp, String fullRest) {
    // Verifica primeiro se o corpo inteiro é um aviso de sistema conhecido.
    for (final pattern in _knownSystemBodyPatterns) {
      if (pattern.hasMatch(fullRest)) {
        return ChatMessage(
          timestamp: timestamp,
          sender: null,
          content: fullRest.trim(),
          rawContent: fullRest,
          isSystem: true,
        );
      }
    }

    // Procura o separador `: ` apenas na primeira linha (o nome do remetente não quebra linha).
    final firstNewline = fullRest.indexOf('\n');
    final firstLine = firstNewline == -1 ? fullRest : fullRest.substring(0, firstNewline);
    final colonIndex = firstLine.indexOf(': ');

    if (colonIndex <= 0) {
      // Sem remetente -> mensagem de sistema (ex: "You created this group").
      return ChatMessage(
        timestamp: timestamp,
        sender: null,
        content: fullRest.trim(),
        rawContent: fullRest,
        isSystem: true,
      );
    }

    final sender = firstLine.substring(0, colonIndex).trim();
    final rawMessageBody = fullRest.substring(colonIndex + 2);

    if (sender.isEmpty) {
      return ChatMessage(
        timestamp: timestamp,
        sender: null,
        content: fullRest.trim(),
        rawContent: fullRest,
        isSystem: true,
      );
    }

    // Detecta e remove marcador de mensagem editada.
    var cleanBody = rawMessageBody;
    var isEdited = false;
    if (_editedTagRegex.hasMatch(cleanBody)) {
      isEdited = true;
      cleanBody = cleanBody.replaceFirst(_editedTagRegex, '');
    }
    final trimmedBody = cleanBody.trim();

    // Detecta mensagem apagada.
    final isDeleted = _deletedRegex.hasMatch(trimmedBody);

    // Detecta mídia oculta ou arquivo anexado.
    final mediaType = isDeleted ? MessageMediaType.none : _detectMediaType(trimmedBody);
    final isMedia = mediaType != MessageMediaType.none;

    return ChatMessage(
      timestamp: timestamp,
      sender: sender,
      content: trimmedBody,
      rawContent: rawMessageBody,
      isSystem: false,
      isEdited: isEdited,
      isDeleted: isDeleted,
      isMedia: isMedia,
      mediaType: mediaType,
    );
  }

  static MessageMediaType _detectMediaType(String text) {
    final lower = text.toLowerCase();
    final stripped = lower.replaceAll(RegExp(r'^<|>$'), '').trim();

    if (stripped == 'media omitted' ||
        stripped == 'mídia oculta' ||
        stripped == 'arquivo de mídia oculto' ||
        stripped == 'multimedia omitido' ||
        stripped == 'medien ausgeschlossen' ||
        stripped == 'médias omis' ||
        stripped == 'file multimediali omessi') {
      return MessageMediaType.generic;
    }

    if (stripped == 'image omitted' ||
        stripped == 'imagem ocultada' ||
        stripped == 'imagen omitida') {
      return MessageMediaType.image;
    }
    if (stripped == 'video omitted' ||
        stripped == 'vídeo ocultado' ||
        stripped == 'video omitido') {
      return MessageMediaType.video;
    }
    if (stripped == 'audio omitted' ||
        stripped == 'áudio ocultado' ||
        stripped == 'audio omitido') {
      return MessageMediaType.audio;
    }
    if (stripped == 'sticker omitted' ||
        stripped == 'figurinha ocultada' ||
        stripped == 'sticker omitido') {
      return MessageMediaType.sticker;
    }
    if (stripped == 'gif omitted' ||
        stripped == 'gif ocultado' ||
        stripped == 'gif omitido') {
      return MessageMediaType.gif;
    }
    if (stripped == 'document omitted' ||
        stripped == 'documento ocultado' ||
        stripped == 'documento omitido') {
      return MessageMediaType.document;
    }
    if (stripped == 'contact card omitted' ||
        stripped == 'cartão de contato ocultado' ||
        stripped == 'tarjeta de contacto omitida') {
      return MessageMediaType.contact;
    }

    final attachMatch = _attachedFileRegex.firstMatch(text);
    if (attachMatch != null) {
      final fileName = (attachMatch.group(1) ?? attachMatch.group(2) ?? '').toLowerCase();
      return _mediaTypeFromExtension(fileName);
    }

    return MessageMediaType.none;
  }

  static MessageMediaType _mediaTypeFromExtension(String fileName) {
    if (fileName.endsWith('.jpg') ||
        fileName.endsWith('.jpeg') ||
        fileName.endsWith('.png') ||
        fileName.endsWith('.heic')) {
      return MessageMediaType.image;
    }
    if (fileName.endsWith('.webp')) {
      return MessageMediaType.sticker;
    }
    if (fileName.endsWith('.gif')) {
      return MessageMediaType.gif;
    }
    if (fileName.endsWith('.mp4') ||
        fileName.endsWith('.mov') ||
        fileName.endsWith('.mkv') ||
        fileName.endsWith('.3gp')) {
      return MessageMediaType.video;
    }
    if (fileName.endsWith('.opus') ||
        fileName.endsWith('.mp3') ||
        fileName.endsWith('.m4a') ||
        fileName.endsWith('.ogg') ||
        fileName.endsWith('.wav') ||
        fileName.endsWith('.aac')) {
      return MessageMediaType.audio;
    }
    if (fileName.endsWith('.vcf')) {
      return MessageMediaType.contact;
    }
    if (fileName.endsWith('.pdf') ||
        fileName.endsWith('.doc') ||
        fileName.endsWith('.docx') ||
        fileName.endsWith('.xls') ||
        fileName.endsWith('.xlsx') ||
        fileName.endsWith('.ppt') ||
        fileName.endsWith('.pptx') ||
        fileName.endsWith('.txt') ||
        fileName.endsWith('.zip')) {
      return MessageMediaType.document;
    }
    return MessageMediaType.generic;
  }
}

class _RawEntry {
  _RawEntry({
    required this.part1,
    required this.part2,
    required this.part3,
    required this.part1Length,
    required this.hour,
    required this.minute,
    required this.second,
    required this.amPm,
    required this.isIos,
    required this.bodyLines,
  });

  final int part1;
  final int part2;
  final int part3;
  final int part1Length;
  final int hour;
  final int minute;
  final int second;
  final String? amPm;
  final bool isIos;
  final List<String> bodyLines;
}

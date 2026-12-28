import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

import '../models/chat_message.dart';
import '../models/parsed_chat.dart';
import 'whatsapp_parser.dart';

class ChatLoadException implements Exception {
  const ChatLoadException(this.message);
  final String message;

  @override
  String toString() => message;
}

class _ParseRequest {
  const _ParseRequest({
    required this.bytes,
    required this.fileName,
    required this.dateOrderPreference,
  });

  final Uint8List bytes;
  final String fileName;
  final DateOrderPreference dateOrderPreference;
}

/// Carrega e decodifica arquivos `.zip` ou `.txt` exportados pelo WhatsApp
/// 100% localmente, executando o parsing em Isolate separado para manter a UI fluida.
class ChatFileLoader {
  ChatFileLoader._();

  static Future<ParsedChat> loadFromFilePath(
    String filePath, {
    DateOrderPreference dateOrderPreference = DateOrderPreference.auto,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw const ChatLoadException('Arquivo não encontrado.');
    }
    final bytes = await file.readAsBytes();
    final fileName = filePath.replaceAll('\\', '/').split('/').last;
    return loadFromBytes(
      bytes,
      fileName: fileName,
      dateOrderPreference: dateOrderPreference,
    );
  }

  static Future<ParsedChat> loadFromBytes(
    Uint8List bytes, {
    required String fileName,
    DateOrderPreference dateOrderPreference = DateOrderPreference.auto,
  }) {
    // Arquivos pequenos (< 200 KB) são processados diretamente sem o custo de
    // inicializar um Isolate separado.
    if (bytes.length < 200 * 1024) {
      return SynchronousFuture(
        parseBytesSync(
          bytes,
          fileName: fileName,
          dateOrderPreference: dateOrderPreference,
        ),
      );
    }
    return compute(
      _parseInIsolate,
      _ParseRequest(
        bytes: bytes,
        fileName: fileName,
        dateOrderPreference: dateOrderPreference,
      ),
    );
  }

  /// Versão síncrona (útil para testes unitários e chamadas dentro de Isolates).
  static ParsedChat parseBytesSync(
    Uint8List bytes, {
    required String fileName,
    DateOrderPreference dateOrderPreference = DateOrderPreference.auto,
  }) {
    final lowerName = fileName.toLowerCase();
    final isZip = lowerName.endsWith('.zip') || _hasZipMagicBytes(bytes);

    if (isZip) {
      return _parseZipBytes(
        bytes,
        sourceFileName: fileName,
        dateOrderPreference: dateOrderPreference,
      );
    }

    final text = _decodeTextBytes(bytes);
    final parsed = WhatsAppParser.parseText(
      text,
      sourceFileName: fileName,
      dateOrderPreference: dateOrderPreference,
    );
    if (parsed.messages.isEmpty) {
      throw const ChatLoadException(
        'Nenhuma mensagem do WhatsApp foi reconhecida neste arquivo. '
        'Verifique se o arquivo é uma exportação válida do WhatsApp (.zip ou .txt).',
      );
    }
    return parsed;
  }

  static ParsedChat _parseInIsolate(_ParseRequest request) {
    return parseBytesSync(
      request.bytes,
      fileName: request.fileName,
      dateOrderPreference: request.dateOrderPreference,
    );
  }

  static ParsedChat _parseZipBytes(
    Uint8List bytes, {
    required String sourceFileName,
    required DateOrderPreference dateOrderPreference,
  }) {
    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const ChatLoadException(
        'Não foi possível abrir o arquivo .zip. Verifique se o arquivo não está corrompido.',
      );
    }

    final txtFiles = archive.files.where((file) {
      if (!file.isFile) return false;
      final name = file.name.replaceAll('\\', '/');
      if (name.startsWith('__MACOSX/') || name.split('/').last.startsWith('._')) {
        return false;
      }
      return name.toLowerCase().endsWith('.txt');
    }).toList();

    if (txtFiles.isEmpty) {
      throw const ChatLoadException(
        'Nenhum arquivo .txt de conversa foi encontrado dentro do .zip.',
      );
    }

    txtFiles.sort((a, b) {
      final scoreDiff = _txtCandidateScore(b) - _txtCandidateScore(a);
      if (scoreDiff != 0) return scoreDiff;
      return b.size.compareTo(a.size);
    });

    for (final candidate in txtFiles) {
      final contentBytes = candidate.content;
      final text = _decodeTextBytes(contentBytes);
      final parsed = WhatsAppParser.parseText(
        text,
        sourceFileName: sourceFileName,
        extractedTxtFileName: candidate.name,
        dateOrderPreference: dateOrderPreference,
      );
      if (parsed.messages.isNotEmpty) {
        return parsed;
      }
    }

    throw const ChatLoadException(
      'Os arquivos .txt encontrados no .zip não contêm mensagens válidas do WhatsApp.',
    );
  }

  static int _txtCandidateScore(ArchiveFile file) {
    final baseName = file.name.replaceAll('\\', '/').split('/').last.toLowerCase();
    if (baseName == '_chat.txt') return 100;
    if (baseName.startsWith('whatsapp chat') ||
        baseName.startsWith('conversa do whatsapp') ||
        baseName.startsWith('chat de whatsapp') ||
        baseName.startsWith('whatsapp-chat') ||
        baseName.startsWith('discussion whatsapp')) {
      return 90;
    }
    return 10;
  }

  static bool _hasZipMagicBytes(Uint8List bytes) {
    return bytes.length >= 4 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        (bytes[2] == 0x03 || bytes[2] == 0x05 || bytes[2] == 0x07);
  }

  static String _decodeTextBytes(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      try {
        return utf8.decode(bytes, allowMalformed: true);
      } catch (_) {
        return latin1.decode(bytes);
      }
    }
  }
}

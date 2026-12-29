import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/release_info.dart';

class AppUpdateProgress {
  const AppUpdateProgress({
    required this.downloadedBytes,
    required this.totalBytes,
    required this.stageLabel,
  });

  final int downloadedBytes;
  final int totalBytes;
  final String stageLabel;

  double? get fraction =>
      totalBytes > 0 ? (downloadedBytes / totalBytes).clamp(0.0, 1.0) : null;
}

class AppUpdateException implements Exception {
  const AppUpdateException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Serviço para baixar e instalar atualizações diretamente de uma GitHub Release
/// (após confirmação explícita do usuário).
class AppUpdaterService {
  AppUpdaterService._();

  static const MethodChannel _androidUpdaterChannel =
      MethodChannel('com.statswhatsapp/app_updater');

  /// Seleciona automaticamente o asset compatível com a plataforma atual.
  static ReleaseAsset? findPlatformAsset(ReleaseInfo release) {
    if (Platform.isAndroid) {
      for (final asset in release.assets) {
        if (asset.name.toLowerCase().endsWith('.apk')) return asset;
      }
    } else if (Platform.isWindows) {
      for (final asset in release.assets) {
        final lower = asset.name.toLowerCase();
        if (lower.contains('windows') && lower.endsWith('.zip')) return asset;
      }
      for (final asset in release.assets) {
        if (asset.name.toLowerCase().endsWith('.zip')) return asset;
      }
    }
    return null;
  }

  /// Baixa o asset da release e inicia a instalação nativa (Android APK ou Windows auto-update).
  static Future<void> downloadAndInstall({
    required ReleaseInfo release,
    required void Function(AppUpdateProgress progress) onProgress,
    bool Function()? isCancelled,
  }) async {
    final asset = findPlatformAsset(release);
    if (asset == null || asset.downloadUrl.isEmpty) {
      throw const AppUpdateException(
        'Nenhum pacote de atualização compatível com esta plataforma foi encontrado nesta release.',
      );
    }

    final tempDir = await getTemporaryDirectory();
    final targetFile = File(
      '${tempDir.path}${Platform.pathSeparator}${asset.name}',
    );

    final client = http.Client();
    IOSink? sink;
    try {
      onProgress(
        const AppUpdateProgress(
          downloadedBytes: 0,
          totalBytes: 0,
          stageLabel: 'Conectando ao GitHub Releases...',
        ),
      );

      final request = http.Request('GET', Uri.parse(asset.downloadUrl));
      request.headers['User-Agent'] = 'stats-whatsapp-flutter-app';
      final response = await client.send(request);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AppUpdateException(
          'Falha ao baixar atualização (HTTP ${response.statusCode}).',
        );
      }

      final totalBytes = response.contentLength ?? asset.sizeBytes;
      var downloaded = 0;

      final fileSink = targetFile.openWrite();
      sink = fileSink;
      await for (final chunk in response.stream) {
        if (isCancelled?.call() == true) {
          await fileSink.close();
          sink = null;
          if (await targetFile.exists()) await targetFile.delete();
          return;
        }
        fileSink.add(chunk);
        downloaded += chunk.length;
        onProgress(
          AppUpdateProgress(
            downloadedBytes: downloaded,
            totalBytes: totalBytes,
            stageLabel: 'Baixando ${asset.name}...',
          ),
        );
      }
      await fileSink.flush();
      await fileSink.close();
      sink = null;

      if (Platform.isAndroid) {
        onProgress(
          AppUpdateProgress(
            downloadedBytes: totalBytes,
            totalBytes: totalBytes,
            stageLabel: 'Abrindo instalador do Android...',
          ),
        );
        await _androidUpdaterChannel.invokeMethod<bool>('installApk', {
          'apkPath': targetFile.path,
        });
      } else if (Platform.isWindows) {
        onProgress(
          AppUpdateProgress(
            downloadedBytes: totalBytes,
            totalBytes: totalBytes,
            stageLabel: 'Extraindo e aplicando atualização...',
          ),
        );
        await _applyWindowsZipUpdate(targetFile);
      } else {
        throw const AppUpdateException(
          'Atualização automática disponível no Android e Windows. Abra a release no GitHub para baixar manualmente.',
        );
      }
    } finally {
      await sink?.close();
      client.close();
    }
  }

  static Future<void> _applyWindowsZipUpdate(File zipFile) async {
    final exePath = Platform.resolvedExecutable;
    final installDir = File(exePath).parent.path;
    final tempDir = await getTemporaryDirectory();
    final stagingDir = Directory(
      '${tempDir.path}${Platform.pathSeparator}stats_wa_update_${DateTime.now().millisecondsSinceEpoch}',
    );
    await stagingDir.create(recursive: true);

    final archive = ZipDecoder().decodeBytes(await zipFile.readAsBytes());
    for (final entry in archive.files) {
      final outPath = '${stagingDir.path}${Platform.pathSeparator}${entry.name}';
      if (entry.isFile) {
        final outFile = File(outPath);
        await outFile.parent.create(recursive: true);
        await outFile.writeAsBytes(entry.content, flush: true);
      } else {
        await Directory(outPath).create(recursive: true);
      }
    }

    // Script PowerShell fora do processo atual: aguarda o app fechar, substitui os arquivos e reabre.
    final scriptFile = File(
      '${tempDir.path}${Platform.pathSeparator}apply_stats_wa_update.ps1',
    );
    final escapedSrc = stagingDir.path.replaceAll("'", "''");
    final escapedDst = installDir.replaceAll("'", "''");
    final escapedExe = exePath.replaceAll("'", "''");
    final currentPid = pid;

    await scriptFile.writeAsString('''
Start-Sleep -Milliseconds 600
try { Wait-Process -Id $currentPid -Timeout 15 -ErrorAction SilentlyContinue } catch {}
Start-Sleep -Milliseconds 500
Copy-Item -Path '$escapedSrc\\*' -Destination '$escapedDst' -Recurse -Force
Start-Process -FilePath '$escapedExe'
Remove-Item -Path '$escapedSrc' -Recurse -Force -ErrorAction SilentlyContinue
''', flush: true);

    await Process.start(
      'powershell',
      [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-WindowStyle',
        'Hidden',
        '-File',
        scriptFile.path,
      ],
      mode: ProcessStartMode.detached,
    );

    exit(0);
  }
}

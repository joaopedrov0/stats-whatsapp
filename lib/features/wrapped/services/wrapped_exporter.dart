import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../models/wrapped_config.dart';
import '../models/wrapped_story_data.dart';
import 'wrapped_audio_synth.dart';
import 'wrapped_canvas_renderer.dart';

class WrappedExportException implements Exception {
  const WrappedExportException(this.message);
  final String message;

  @override
  String toString() => message;
}

class WrappedExportProgress {
  const WrappedExportProgress({
    required this.currentFrame,
    required this.totalFrames,
    required this.stageLabel,
  });

  final int currentFrame;
  final int totalFrames;
  final String stageLabel;

  double get fraction => totalFrames <= 0 ? 0.0 : (currentFrame / totalFrames).clamp(0.0, 1.0);
}

/// Exportador 100% offline para o WhatsApp Wrapped:
/// - **PNG (1080×1920)**: todas as plataformas (Windows, Linux, macOS, Android, iOS).
/// - **MP4 (1080×1920 H.264 + AAC)**:
///   - Desktop: pipe direto de RGBA + áudio para FFmpeg local.
///   - Android: encoder nativo de hardware (`MediaCodec` + `MediaMuxer`) via MethodChannel.
class WrappedExporter {
  WrappedExporter._();

  static const MethodChannel _androidEncoderChannel =
      MethodChannel('com.statswhatsapp/video_encoder');

  /// Gera os bytes PNG (1080×1920) de um slide específico no ponto ideal de descanso visual.
  static Future<Uint8List> renderSlidePngBytes({
    required WrappedStoryData data,
    required int slideIndex,
    WrappedVisualTheme theme = WrappedVisualTheme.neonPulse,
    int width = 1080,
    int height = 1920,
    double? slideProgress,
    bool showStoryBars = false,
  }) async {
    final safeIdx = data.slides.isEmpty
        ? 0
        : slideIndex.clamp(0, data.slides.length - 1);
    final effectiveProgress = slideProgress ??
        (data.slides.isNotEmpty &&
                data.slides[safeIdx].kind == WrappedSlideKind.topPairsReveal
            ? 0.92
            : 0.78);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );

    WrappedCanvasRenderer.paint(
      canvas: canvas,
      size: Size(width.toDouble(), height.toDouble()),
      data: data,
      slideIndex: safeIdx,
      slideProgress: effectiveProgress,
      globalSeconds: safeIdx * WrappedExportConfig.fixedSecondsPerSlide + 5.0,
      showStoryBars: showStoryBars,
      theme: theme,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();

    if (byteData == null) {
      throw const WrappedExportException('Falha ao converter o slide para PNG.');
    }
    return byteData.buffer.asUint8List();
  }

  /// Exporta o slide atual como imagem PNG 1080×1920.
  /// Retorna o caminho/URI do arquivo salvo ou `null` se o usuário cancelou.
  static Future<String?> exportSlidePng({
    required WrappedStoryData data,
    required int slideIndex,
    WrappedVisualTheme theme = WrappedVisualTheme.neonPulse,
    String? explicitOutputPath,
  }) async {
    final pngBytes = await renderSlidePngBytes(
      data: data,
      slideIndex: slideIndex,
      theme: theme,
    );

    if (explicitOutputPath != null) {
      final file = File(explicitOutputPath);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(pngBytes, flush: true);
      return file.path;
    }

    final safeSlug = _slugify(data.groupName);
    final suggestedName = 'wrapped-$safeSlug-slide${slideIndex + 1}.png';
    return _saveBytesWithDialog(
      bytes: pngBytes,
      fileName: suggestedName,
      mimeType: 'image/png',
      dialogTitle: 'Salvar card do Wrapped (PNG)',
    );
  }

  /// Verifica se o FFmpeg está disponível no Desktop.
  static Future<bool> isFfmpegAvailable() async {
    if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS) {
      return false;
    }
    try {
      final res = await Process.run('ffmpeg', const ['-version']);
      return res.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Exporta o vídeo MP4 completo (H.264 + AAC) 100% offline.
  /// Retorna o caminho/URI do MP4 salvo ou `null` se cancelado.
  static Future<String?> exportMp4({
    required WrappedStoryData data,
    required WrappedExportConfig config,
    void Function(WrappedExportProgress progress)? onProgress,
    bool Function()? isCancelled,
    String? explicitOutputPath,
  }) async {
    final effectiveData = data.anonymized(config.anonymizeMode);
    final safeSlug = _slugify(effectiveData.groupName);
    final suggestedName = 'whatsapp-wrapped-$safeSlug.mp4';

    final tempDir = await getTemporaryDirectory();
    final renderTargetPath = explicitOutputPath ??
        '${tempDir.path}${Platform.pathSeparator}wrapped_render_${DateTime.now().millisecondsSinceEpoch}.mp4';

    final totalDurationSec = effectiveData.totalDurationSeconds;
    final totalFrames = _computeTotalFrames(effectiveData, config.fps);

    // 1. Prepara o arquivo de áudio contínuo para toda a duração do MP4
    String? audioPath;
    File? tempWavFile;

    if (config.audioPreset == WrappedAudioPreset.customFile &&
        config.customAudioPath != null &&
        await File(config.customAudioPath!).exists()) {
      audioPath = config.customAudioPath!;
    } else if (config.audioPreset == WrappedAudioPreset.neonPulse ||
        config.audioPreset == WrappedAudioPreset.lofiChill) {
      onProgress?.call(
        WrappedExportProgress(
          currentFrame: 0,
          totalFrames: totalFrames,
          stageLabel: 'Sintetizando trilha sonora contínua offline...',
        ),
      );
      final wavBytes = await WrappedAudioSynth.generateWavAsync(
        preset: config.audioPreset,
        durationSeconds: totalDurationSec,
        seamlessLoop: false,
      );
      tempWavFile = File(
        '${tempDir.path}${Platform.pathSeparator}wrapped_audio_${DateTime.now().millisecondsSinceEpoch}.wav',
      );
      await tempWavFile.writeAsBytes(wavBytes, flush: true);
      audioPath = tempWavFile.path;
    }

    try {
      String? renderedPath;
      if (Platform.isAndroid) {
        final lowerAudio = audioPath?.toLowerCase();
        final supportedAndroidAudio = lowerAudio != null &&
            (lowerAudio.endsWith('.wav') ||
                lowerAudio.endsWith('.m4a') ||
                lowerAudio.endsWith('.aac'));
        renderedPath = await _exportMp4Android(
          data: effectiveData,
          config: config,
          outputPath: renderTargetPath,
          audioWavPath: supportedAndroidAudio ? audioPath : null,
          onProgress: onProgress,
          isCancelled: isCancelled,
        );
      } else if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        renderedPath = await _exportMp4DesktopFfmpeg(
          data: effectiveData,
          config: config,
          outputPath: renderTargetPath,
          audioPath: audioPath,
          onProgress: onProgress,
          isCancelled: isCancelled,
        );
      } else {
        throw const WrappedExportException(
          'Exportação direta de vídeo MP4 disponível no Desktop (Windows/Linux/macOS) e Android. '
          'Nesta plataforma, utilize a exportação de cards PNG.',
        );
      }

      if (renderedPath == null) return null;
      if (explicitOutputPath != null) return renderedPath;

      onProgress?.call(
        WrappedExportProgress(
          currentFrame: totalFrames,
          totalFrames: totalFrames,
          stageLabel: 'Escolha onde salvar o vídeo MP4...',
        ),
      );

      final renderedFile = File(renderedPath);
      try {
        if (FilePicker.supportsSaveFileFromStream) {
          final uri = await FilePicker.saveFileFromStream(
            fileName: suggestedName,
            data: renderedFile.openRead().map(Uint8List.fromList),
            mimeType: 'video/mp4',
            dialogTitle: 'Salvar vídeo do WhatsApp Wrapped (MP4)',
          );
          return _formatSavedUri(uri);
        }
        final mp4Bytes = await renderedFile.readAsBytes();
        return await _saveBytesWithDialog(
          bytes: mp4Bytes,
          fileName: suggestedName,
          mimeType: 'video/mp4',
          dialogTitle: 'Salvar vídeo do WhatsApp Wrapped (MP4)',
        );
      } finally {
        if (await renderedFile.exists()) {
          try {
            await renderedFile.delete();
          } catch (_) {}
        }
      }
    } finally {
      if (tempWavFile != null && await tempWavFile.exists()) {
        try {
          await tempWavFile.delete();
        } catch (_) {}
      }
    }
  }

  static Future<String?> _exportMp4DesktopFfmpeg({
    required WrappedStoryData data,
    required WrappedExportConfig config,
    required String outputPath,
    required String? audioPath,
    void Function(WrappedExportProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!await isFfmpegAvailable()) {
      throw const WrappedExportException(
        'FFmpeg não encontrado no PATH do sistema. '
        'Instale o FFmpeg localmente para exportar MP4 no desktop (ou exporte os slides em PNG).',
      );
    }

    await File(outputPath).parent.create(recursive: true);

    final totalFrames = _computeTotalFrames(data, config.fps);
    final bpm = config.audioPreset.bpm;

    final args = <String>[
      '-y',
      '-loglevel',
      'error',
      '-f',
      'rawvideo',
      '-pix_fmt',
      'rgba',
      '-s',
      '${config.width}x${config.height}',
      '-r',
      '${config.fps}',
      '-i',
      'pipe:0',
      if (audioPath != null) ...[
        '-i',
        audioPath,
        '-map',
        '0:v:0',
        '-map',
        '1:a:0',
        '-c:a',
        'aac',
        '-b:a',
        '192k',
        '-shortest',
      ],
      '-c:v',
      'libx264',
      '-preset',
      'medium',
      '-crf',
      '18',
      '-pix_fmt',
      'yuv420p',
      '-movflags',
      '+faststart',
      outputPath,
    ];

    final ffmpeg = await Process.start('ffmpeg', args);
    final stderrFuture = ffmpeg.stderr.transform(utf8.decoder).join();

    try {
      var globalFrame = 0;
      for (var slideIndex = 0; slideIndex < data.slides.length; slideIndex++) {
        final slideFrames = (data.slides[slideIndex].durationSeconds * config.fps).round();
        for (var localFrame = 0; localFrame < slideFrames; localFrame++) {
          if (isCancelled?.call() == true) {
            ffmpeg.kill();
            try {
              await File(outputPath).delete();
            } catch (_) {}
            return null;
          }

          final slideProgress = localFrame / slideFrames;
          final globalSec = globalFrame / config.fps;

          final recorder = ui.PictureRecorder();
          final canvas = Canvas(
            recorder,
            Rect.fromLTWH(0, 0, config.width.toDouble(), config.height.toDouble()),
          );
          WrappedCanvasRenderer.paint(
            canvas: canvas,
            size: Size(config.width.toDouble(), config.height.toDouble()),
            data: data,
            slideIndex: slideIndex,
            slideProgress: slideProgress,
            globalSeconds: globalSec,
            bpm: bpm,
            showStoryBars: true,
            theme: config.visualTheme,
          );

          final picture = recorder.endRecording();
          final image = await picture.toImage(config.width, config.height);
          final byteData =
              await image.toByteData(format: ui.ImageByteFormat.rawRgba);
          image.dispose();
          picture.dispose();

          if (byteData != null) {
            ffmpeg.stdin.add(byteData.buffer.asUint8List());
            if (globalFrame % 15 == 14) {
              await ffmpeg.stdin.flush();
            }
          }

          globalFrame++;
          if (globalFrame % 5 == 0 || globalFrame == totalFrames) {
            onProgress?.call(
              WrappedExportProgress(
                currentFrame: globalFrame,
                totalFrames: totalFrames,
                stageLabel: 'Renderizando story ${slideIndex + 1}/${data.slideCount} '
                    '(frame $globalFrame/$totalFrames)...',
              ),
            );
          }
        }
      }

      onProgress?.call(
        WrappedExportProgress(
          currentFrame: totalFrames,
          totalFrames: totalFrames,
          stageLabel: 'Finalizando MP4 com áudio...',
        ),
      );

      await ffmpeg.stdin.flush();
      await ffmpeg.stdin.close();
      final exitCode = await ffmpeg.exitCode;
      final stderrText = await stderrFuture;

      if (exitCode != 0) {
        throw WrappedExportException(
          'Erro ao codificar MP4 no FFmpeg (código $exitCode): $stderrText',
        );
      }

      return outputPath;
    } catch (_) {
      ffmpeg.kill();
      rethrow;
    }
  }

  static Future<String?> _exportMp4Android({
    required WrappedStoryData data,
    required WrappedExportConfig config,
    required String outputPath,
    required String? audioWavPath,
    void Function(WrappedExportProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final totalFrames = _computeTotalFrames(data, config.fps);
    final bpm = config.audioPreset.bpm;

    await _androidEncoderChannel.invokeMethod<bool>('start', {
      'outputPath': outputPath,
      'width': config.width,
      'height': config.height,
      'fps': config.fps,
      'audioWavPath': audioWavPath,
    });

    try {
      var globalFrame = 0;
      for (var slideIndex = 0; slideIndex < data.slides.length; slideIndex++) {
        final slideFrames = (data.slides[slideIndex].durationSeconds * config.fps).round();
        for (var localFrame = 0; localFrame < slideFrames; localFrame++) {
          if (isCancelled?.call() == true) {
            await _androidEncoderChannel.invokeMethod<bool>('cancel');
            return null;
          }

          final slideProgress = localFrame / slideFrames;
          final globalSec = globalFrame / config.fps;

          final recorder = ui.PictureRecorder();
          final canvas = Canvas(
            recorder,
            Rect.fromLTWH(0, 0, config.width.toDouble(), config.height.toDouble()),
          );
          WrappedCanvasRenderer.paint(
            canvas: canvas,
            size: Size(config.width.toDouble(), config.height.toDouble()),
            data: data,
            slideIndex: slideIndex,
            slideProgress: slideProgress,
            globalSeconds: globalSec,
            bpm: bpm,
            showStoryBars: true,
            theme: config.visualTheme,
          );

          final picture = recorder.endRecording();
          final image = await picture.toImage(config.width, config.height);
          final byteData =
              await image.toByteData(format: ui.ImageByteFormat.rawRgba);
          image.dispose();
          picture.dispose();

          if (byteData != null) {
            await _androidEncoderChannel.invokeMethod<bool>('addFrame', {
              'rgbaBytes': byteData.buffer.asUint8List(),
            });
          }

          globalFrame++;
          if (globalFrame % 5 == 0 || globalFrame == totalFrames) {
            onProgress?.call(
              WrappedExportProgress(
                currentFrame: globalFrame,
                totalFrames: totalFrames,
                stageLabel: 'Codificando via hardware (story ${slideIndex + 1}/${data.slideCount})...',
              ),
            );
          }
        }
      }

      onProgress?.call(
        WrappedExportProgress(
          currentFrame: totalFrames,
          totalFrames: totalFrames,
          stageLabel: 'Finalizando MP4 e trilha de áudio...',
        ),
      );

      final savedPath = await _androidEncoderChannel.invokeMethod<String>('finish');
      return savedPath ?? outputPath;
    } catch (_) {
      try {
        await _androidEncoderChannel.invokeMethod<bool>('cancel');
      } catch (_) {}
      rethrow;
    }
  }

  static int _computeTotalFrames(WrappedStoryData data, int fps) {
    return data.slides.fold<int>(
      0,
      (sum, spec) => sum + (spec.durationSeconds * fps).round(),
    );
  }

  static Future<String?> _saveBytesWithDialog({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    required String dialogTitle,
  }) async {
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      dialogTitle: dialogTitle,
    );
    return _formatSavedUri(uri);
  }

  static String? _formatSavedUri(Uri? uri) {
    if (uri == null) return null;
    if (uri.scheme == 'file') {
      return uri.toFilePath();
    }
    return uri.toString();
  }

  static String _slugify(String raw) {
    final cleaned = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return cleaned.isEmpty ? 'conversa' : cleaned;
  }
}

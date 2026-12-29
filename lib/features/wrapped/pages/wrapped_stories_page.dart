import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/wrapped_config.dart';
import '../models/wrapped_story_data.dart';
import '../services/wrapped_audio_synth.dart';
import '../services/wrapped_canvas_renderer.dart';
import '../services/wrapped_exporter.dart';

/// Tela de Experiência Stories 9:16 em tempo real (60fps) com trilha sonora offline
/// e exportação direta de cards PNG ou vídeo MP4 (com áudio embutido).
class WrappedStoriesPage extends StatefulWidget {
  const WrappedStoriesPage({
    super.key,
    required this.data,
    this.enableAudio = true,
  });

  final WrappedStoryData data;

  /// Pode ser desativado em testes de widget sem dispositivo de áudio.
  final bool enableAudio;

  @override
  State<WrappedStoriesPage> createState() => _WrappedStoriesPageState();
}

class _WrappedStoriesPageState extends State<WrappedStoriesPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _slideController;
  AudioPlayer? _audioPlayer;

  int _currentSlide = 0;
  bool _isPaused = false;
  bool _isMuted = false;
  bool _isExportingPng = false;
  double _accumulatedGlobalSeconds = 0.0;

  WrappedExportConfig _config = const WrappedExportConfig(
    secondsPerSlide: WrappedExportConfig.fixedSecondsPerSlide,
    audioPreset: WrappedAudioPreset.neonPulse,
    visualTheme: WrappedVisualTheme.neonPulse,
    anonymizeMode: WrappedAnonymizeMode.none,
  );

  WrappedStoryData get _displayData => widget.data.anonymized(_config.anonymizeMode);

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: (_config.secondsPerSlide * 1000).round(),
      ),
    )..addStatusListener(_onSlideStatus);

    _slideController.forward();

    if (widget.enableAudio) {
      _audioPlayer = AudioPlayer();
      _startAudioTrack();
    }
  }

  @override
  void dispose() {
    _slideController.dispose();
    _audioPlayer?.dispose();
    super.dispose();
  }

  void _onSlideStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _accumulatedGlobalSeconds += _config.secondsPerSlide;
    setState(() {
      _currentSlide = (_currentSlide + 1) % WrappedStoryData.slideCount;
    });
    _slideController.forward(from: 0.0);
  }

  Future<void> _startAudioTrack() async {
    final player = _audioPlayer;
    if (player == null) return;

    try {
      await player.stop();
      if (_config.audioPreset == WrappedAudioPreset.silent) return;

      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(_isMuted ? 0.0 : 0.72);

      if (_config.audioPreset == WrappedAudioPreset.customFile &&
          _config.customAudioPath != null &&
          await File(_config.customAudioPath!).exists()) {
        await player.play(DeviceFileSource(_config.customAudioPath!));
      } else {
        // Sintetiza um loop limpo de 16 segundos (múltiplo exato de compassos) para preview instantâneo
        final loopSeconds = _config.audioPreset == WrappedAudioPreset.lofiChill
            ? (60.0 / 88.0) * 16.0
            : (60.0 / 116.0) * 16.0;
        final wavBytes = await WrappedAudioSynth.generateWavAsync(
          preset: _config.audioPreset,
          durationSeconds: loopSeconds,
        );
        if (!mounted) return;
        await player.play(BytesSource(wavBytes));
      }

      if (_isPaused) {
        await player.pause();
      }
    } catch (_) {
      // Silencia erros de driver de áudio em dispositivos sem saída de som.
    }
  }

  void _goNext() {
    _accumulatedGlobalSeconds += _slideController.value * _config.secondsPerSlide;
    setState(() {
      _currentSlide = (_currentSlide + 1) % WrappedStoryData.slideCount;
    });
    _slideController.forward(from: 0.0);
    if (_isPaused) {
      _slideController.stop();
    }
  }

  void _goPrevious() {
    setState(() {
      if (_slideController.value > 0.25) {
        // Reinicia o slide atual se já passou de 25%
      } else {
        _currentSlide = (_currentSlide - 1 + WrappedStoryData.slideCount) %
            WrappedStoryData.slideCount;
      }
    });
    _slideController.forward(from: 0.0);
    if (_isPaused) {
      _slideController.stop();
    }
  }

  void _togglePause() {
    setState(() => _isPaused = !_isPaused);
    if (_isPaused) {
      _slideController.stop();
      _audioPlayer?.pause();
    } else {
      _slideController.forward();
      if (!_isMuted && _config.audioPreset != WrappedAudioPreset.silent) {
        _audioPlayer?.resume();
      }
    }
  }

  void _toggleMute() {
    setState(() => _isMuted = !_isMuted);
    _audioPlayer?.setVolume(_isMuted ? 0.0 : 0.72);
  }

  void _updateConfig(WrappedExportConfig next) {
    final audioChanged = next.audioPreset != _config.audioPreset ||
        next.customAudioPath != _config.customAudioPath;
    final durationChanged = next.secondsPerSlide != _config.secondsPerSlide;

    setState(() => _config = next);

    if (durationChanged) {
      final currentVal = _slideController.value;
      _slideController.duration = Duration(
        milliseconds: (next.secondsPerSlide * 1000).round(),
      );
      if (!_isPaused) {
        _slideController.forward(from: currentVal);
      }
    }

    if (audioChanged && widget.enableAudio) {
      _startAudioTrack();
    }
  }

  void _cyclePrivacyMode() {
    final modes = WrappedAnonymizeMode.values;
    final nextMode = modes[(_config.anonymizeMode.index + 1) % modes.length];
    _updateConfig(_config.copyWith(anonymizeMode: nextMode));
  }

  void _cycleTheme() {
    final themes = WrappedVisualTheme.values;
    final nextTheme = themes[(_config.visualTheme.index + 1) % themes.length];
    _updateConfig(_config.copyWith(visualTheme: nextTheme));
  }

  Future<void> _handleExportPng() async {
    if (_isExportingPng) return;
    setState(() => _isExportingPng = true);
    try {
      final savedPath = await WrappedExporter.exportSlidePng(
        data: _displayData,
        slideIndex: _currentSlide,
        theme: _config.visualTheme,
      );
      if (!mounted) return;
      if (savedPath != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Slide ${_currentSlide + 1} salvo em PNG: $savedPath'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao salvar PNG: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExportingPng = false);
    }
  }

  Future<void> _openExportSettingsDialog() async {
    final wasPaused = _isPaused;
    if (!wasPaused) _togglePause();

    final shouldExport = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        var localConfig = _config;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final totalSec = localConfig
                .totalDurationSeconds(WrappedStoryData.slideCount)
                .toStringAsFixed(1);

            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.movie_creation_outlined, color: AppTheme.whatsappTeal),
                  SizedBox(width: 10),
                  Text('Exportar WhatsApp Wrapped'),
                ],
              ),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Formato da Exportação',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${WrappedStoryData.slideCount} stories × ${localConfig.secondsPerSlide.toStringAsFixed(0)}s = ${totalSec}s • 1080×1920 @ 30fps (H.264)',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Tema Visual do Wrapped',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final theme in WrappedVisualTheme.values)
                            ChoiceChip(
                              avatar: Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: theme.previewColor,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.black26,
                                  ),
                                ),
                              ),
                              label: Text(theme.label),
                              selected: localConfig.visualTheme == theme,
                              onSelected: (_) {
                                setDialogState(() {
                                  localConfig =
                                      localConfig.copyWith(visualTheme: theme);
                                });
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Privacidade / Anonimização',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<WrappedAnonymizeMode>(
                        initialValue: localConfig.anonymizeMode,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: [
                          for (final mode in WrappedAnonymizeMode.values)
                            DropdownMenuItem(
                              value: mode,
                              child: Text(mode.label),
                            ),
                        ],
                        onChanged: (mode) {
                          if (mode != null) {
                            setDialogState(() {
                              localConfig =
                                  localConfig.copyWith(anonymizeMode: mode);
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Trilha Sonora (100% Offline)',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<WrappedAudioPreset>(
                        initialValue: localConfig.audioPreset,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: [
                          for (final preset in WrappedAudioPreset.values)
                            DropdownMenuItem(
                              value: preset,
                              child: Text(preset.label),
                            ),
                        ],
                        onChanged: (preset) async {
                          if (preset == null) return;
                          if (preset == WrappedAudioPreset.customFile) {
                            final picked = await FilePicker.pickFile(
                              dialogTitle: 'Escolher trilha de áudio local',
                              type: FileType.custom,
                              allowedExtensions: const ['mp3', 'wav', 'm4a', 'aac'],
                            );
                            if (picked?.path != null) {
                              setDialogState(() {
                                localConfig = localConfig.copyWith(
                                  audioPreset: preset,
                                  customAudioPath: picked!.path,
                                );
                              });
                            }
                          } else {
                            setDialogState(() {
                              localConfig = localConfig.copyWith(audioPreset: preset);
                            });
                          }
                        },
                      ),
                      if (localConfig.audioPreset == WrappedAudioPreset.customFile &&
                          localConfig.customAudioPath != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Arquivo: ${localConfig.customAudioPath!.replaceAll('\\', '/').split('/').last}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    _updateConfig(localConfig);
                    Navigator.of(dialogCtx).pop(false);
                  },
                  child: const Text('Aplicar no Preview'),
                ),
                FilledButton.icon(
                  onPressed: () {
                    _updateConfig(localConfig);
                    Navigator.of(dialogCtx).pop(true);
                  },
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Exportar Vídeo MP4'),
                ),
              ],
            );
          },
        );
      },
    );

    if (shouldExport == true && mounted) {
      await _runMp4Export();
    } else if (!wasPaused && mounted && _isPaused) {
      _togglePause();
    }
  }

  Future<void> _runMp4Export() async {
    var cancelled = false;
    final progressNotifier = ValueNotifier<WrappedExportProgress>(
      WrappedExportProgress(
        currentFrame: 0,
        totalFrames: _config.totalFrames(WrappedStoryData.slideCount),
        stageLabel: 'Preparando exportação offline...',
      ),
    );

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return AlertDialog(
          title: const Text('Exportando Wrapped em MP4'),
          content: SizedBox(
            width: 380,
            child: ValueListenableBuilder<WrappedExportProgress>(
              valueListenable: progressNotifier,
              builder: (_, progress, _) {
                final pct = (progress.fraction * 100).round();
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LinearProgressIndicator(value: progress.fraction),
                    const SizedBox(height: 12),
                    Text('$pct% • ${progress.stageLabel}'),
                  ],
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                cancelled = true;
              },
              child: const Text('Cancelar'),
            ),
          ],
        );
      },
    );

    String? savedPath;
    String? errorMsg;
    try {
      savedPath = await WrappedExporter.exportMp4(
        data: widget.data,
        config: _config,
        onProgress: (p) => progressNotifier.value = p,
        isCancelled: () => cancelled,
      );
    } catch (e) {
      errorMsg = e.toString();
    } finally {
      progressNotifier.dispose();
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    }

    if (!mounted) return;
    if (errorMsg != null) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Não foi possível exportar o MP4'),
          content: Text(errorMsg!),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } else if (savedPath != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 6),
          content: Text('Vídeo MP4 exportado com sucesso: $savedPath'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bpm = _config.audioPreset.bpm;

    return Scaffold(
      backgroundColor: const Color(0xFF04080A),
      body: SafeArea(
        child: Column(
          children: [
            // Barra superior fora do canvas 9:16
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Voltar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'WhatsApp Wrapped • ${_displayData.groupName}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Slide ${_currentSlide + 1} de ${WrappedStoryData.slideCount} • '
                          '${_config.visualTheme.label}'
                          '${_config.anonymizeMode.isAnonymized ? ' • Privado' : ''}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.65),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Trocar tema visual (${_config.visualTheme.label})',
                    onPressed: _cycleTheme,
                    icon: const Icon(Icons.palette_outlined, color: Colors.white),
                  ),
                  IconButton(
                    tooltip: 'Privacidade: ${_config.anonymizeMode.label}',
                    onPressed: _cyclePrivacyMode,
                    icon: Icon(
                      _config.anonymizeMode.isAnonymized
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_outlined,
                      color: _config.anonymizeMode.isAnonymized
                          ? AppTheme.whatsappTeal
                          : Colors.white,
                    ),
                  ),
                  IconButton(
                    tooltip: _isMuted ? 'Ativar áudio' : 'Silenciar áudio',
                    onPressed: _toggleMute,
                    icon: Icon(
                      _isMuted || _config.audioPreset == WrappedAudioPreset.silent
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      color: Colors.white,
                    ),
                  ),
                  IconButton(
                    tooltip: _isPaused ? 'Retomar' : 'Pausar',
                    onPressed: _togglePause,
                    icon: Icon(
                      _isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),

            // Viewport central 9:16 com gestos estilo Stories (toque esquerda/direita + segurar para pausar)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: AspectRatio(
                    aspectRatio: 9 / 16,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedBuilder(
                            animation: _slideController,
                            builder: (context, _) {
                              final t = _slideController.value;
                              final globalSec = _accumulatedGlobalSeconds +
                                  t * _config.secondsPerSlide;
                              return CustomPaint(
                                painter: _WrappedStoryPainter(
                                  data: _displayData,
                                  slideIndex: _currentSlide,
                                  slideProgress: t,
                                  globalSeconds: globalSec,
                                  bpm: bpm,
                                  theme: _config.visualTheme,
                                ),
                              );
                            },
                          ),
                          // Zonas de toque esquerda / direita e segurar para pausar
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onTap: _goPrevious,
                                  onLongPressStart: (_) {
                                    if (!_isPaused) _togglePause();
                                  },
                                  onLongPressEnd: (_) {
                                    if (_isPaused) _togglePause();
                                  },
                                ),
                              ),
                              Expanded(
                                flex: 7,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onTap: _goNext,
                                  onLongPressStart: (_) {
                                    if (!_isPaused) _togglePause();
                                  },
                                  onLongPressEnd: (_) {
                                    if (_isPaused) _togglePause();
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Barra inferior de ações (Anterior / Próximo / Exportar PNG / Exportar MP4 & Trilha)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IconButton.outlined(
                    tooltip: 'Slide anterior',
                    onPressed: _goPrevious,
                    icon: const Icon(Icons.chevron_left_rounded, color: Colors.white),
                  ),
                  OutlinedButton.icon(
                    onPressed: _isExportingPng ? null : _handleExportPng,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                    ),
                    icon: const Icon(Icons.image_outlined, size: 18),
                    label: Text(
                      _isExportingPng ? 'Salvando...' : 'Salvar Card PNG',
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _openExportSettingsDialog,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.whatsappTeal,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.movie_creation_outlined, size: 18),
                    label: const Text('Trilha & Exportar MP4'),
                  ),
                  IconButton.outlined(
                    tooltip: 'Próximo slide',
                    onPressed: _goNext,
                    icon: const Icon(Icons.chevron_right_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WrappedStoryPainter extends CustomPainter {
  const _WrappedStoryPainter({
    required this.data,
    required this.slideIndex,
    required this.slideProgress,
    required this.globalSeconds,
    required this.bpm,
    required this.theme,
  });

  final WrappedStoryData data;
  final int slideIndex;
  final double slideProgress;
  final double globalSeconds;
  final double bpm;
  final WrappedVisualTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    WrappedCanvasRenderer.paint(
      canvas: canvas,
      size: size,
      data: data,
      slideIndex: slideIndex,
      slideProgress: slideProgress,
      globalSeconds: globalSeconds,
      bpm: bpm,
      showStoryBars: true,
      theme: theme,
    );
  }

  @override
  bool shouldRepaint(covariant _WrappedStoryPainter oldDelegate) {
    return oldDelegate.slideIndex != slideIndex ||
        oldDelegate.slideProgress != slideProgress ||
        oldDelegate.globalSeconds != globalSeconds ||
        oldDelegate.bpm != bpm ||
        oldDelegate.theme != theme ||
        oldDelegate.data != data;
  }
}

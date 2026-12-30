import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../analytics/models/analytics_filter.dart';
import '../../analytics/services/chat_statistics_engine.dart';
import '../../dashboard/widgets/rename_participants_dialog.dart';
import '../../parser/models/parsed_chat.dart';
import '../models/wrapped_config.dart';
import '../models/wrapped_story_data.dart';
import '../services/wrapped_audio_synth.dart';
import '../services/wrapped_canvas_renderer.dart';
import '../services/wrapped_exporter.dart';

/// Tela de Experiência Stories 9:16 em tempo real (60fps) com trilha sonora contínua offline,
/// 1 ideia por story, filtro de ignorar usuários/bots e exportação PNG/MP4.
class WrappedStoriesPage extends StatefulWidget {
  const WrappedStoriesPage({
    super.key,
    required this.data,
    this.sourceChat,
    this.initialFilter,
    this.onFilterUpdated,
    this.enableAudio = true,
  });

  final WrappedStoryData data;
  final ParsedChat? sourceChat;
  final AnalyticsFilter? initialFilter;
  final ValueChanged<AnalyticsFilter>? onFilterUpdated;

  /// Pode ser desativado em testes de widget sem dispositivo de áudio.
  final bool enableAudio;

  @override
  State<WrappedStoriesPage> createState() => _WrappedStoriesPageState();
}

class _WrappedStoriesPageState extends State<WrappedStoriesPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _slideController;
  AudioPlayer? _audioPlayer;

  late WrappedStoryData _activeData;
  late AnalyticsFilter _activeFilter;
  late List<int> _availableYears;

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

  WrappedStoryData get _displayData => _activeData.anonymized(_config.anonymizeMode);

  double get _currentSlideDurationSec {
    if (_activeData.slides.isEmpty) return WrappedExportConfig.fixedSecondsPerSlide;
    final idx = _currentSlide.clamp(0, _activeData.slides.length - 1);
    return _activeData.slides[idx].durationSeconds;
  }

  @override
  void initState() {
    super.initState();
    _activeData = widget.data;
    _activeFilter = widget.initialFilter ?? const AnalyticsFilter();
    _availableYears = _extractAvailableYears(widget.sourceChat);

    _slideController = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: (_currentSlideDurationSec * 1000).round(),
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

  void _syncControllerDurationAndStart({bool restart = true}) {
    _slideController.duration = Duration(
      milliseconds: (_currentSlideDurationSec * 1000).round(),
    );
    if (restart) {
      _slideController.forward(from: 0.0);
    } else {
      _slideController.forward();
    }
    if (_isPaused) {
      _slideController.stop();
    }
  }

  void _onSlideStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _accumulatedGlobalSeconds += _currentSlideDurationSec;
    setState(() {
      _currentSlide = (_currentSlide + 1) % _activeData.slideCount;
    });
    _syncControllerDurationAndStart(restart: true);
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
        // Gera ciclo musical longo e contínuo (64 tempos, sem cortes/fade-out nas emendas!)
        final loopSeconds =
            WrappedAudioSynth.seamlessLoopDurationSeconds(_config.audioPreset);
        final wavBytes = await WrappedAudioSynth.generateWavAsync(
          preset: _config.audioPreset,
          durationSeconds: loopSeconds,
          seamlessLoop: true,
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
    _accumulatedGlobalSeconds += _slideController.value * _currentSlideDurationSec;
    setState(() {
      _currentSlide = (_currentSlide + 1) % _activeData.slideCount;
    });
    _syncControllerDurationAndStart(restart: true);
  }

  void _goPrevious() {
    setState(() {
      if (_slideController.value > 0.25) {
        // Reinicia o story atual
      } else {
        _currentSlide = (_currentSlide - 1 + _activeData.slideCount) %
            _activeData.slideCount;
      }
    });
    _syncControllerDurationAndStart(restart: true);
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

    setState(() => _config = next);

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

  static List<int> _extractAvailableYears(ParsedChat? chat) {
    if (chat == null) return const [];
    final years = <int>{};
    for (final msg in chat.messages) {
      if (!msg.isSystem) years.add(msg.timestamp.year);
    }
    return years.toList()..sort((a, b) => b.compareTo(a));
  }

  int? get _selectedYear {
    final s = _activeFilter.startDate;
    final e = _activeFilter.endDate;
    if (s == null || e == null) return null;
    if (s.year == e.year &&
        s.month == 1 &&
        s.day == 1 &&
        e.month == 12 &&
        e.day == 31) {
      return s.year;
    }
    return null;
  }

  Future<void> _applyYearFilter(int year) async {
    final chat = widget.sourceChat;
    if (chat == null) return;

    final newFilter = year == 0
        ? _activeFilter.copyWith(clearStartDate: true, clearEndDate: true)
        : _activeFilter.copyWith(
            startDate: DateTime(year, 1, 1),
            endDate: DateTime(year, 12, 31),
          );

    final newStats = await ChatStatisticsEngine.computeStatistics(
      chat.messages,
      filter: newFilter,
    );
    if (!mounted) return;

    if (newStats.totalMessages == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Nenhuma mensagem encontrada em $year com os filtros atuais.'),
        ),
      );
      return;
    }

    setState(() {
      _activeFilter = newFilter;
      _activeData = WrappedStoryData.fromStatistics(chat, newStats);
      _currentSlide = 0;
      _accumulatedGlobalSeconds = 0.0;
    });
    widget.onFilterUpdated?.call(newFilter);
    _syncControllerDurationAndStart(restart: true);
  }

  Future<void> _openIgnoreUsersDialog() async {
    final chat = widget.sourceChat;
    if (chat == null) return;

    final wasPaused = _isPaused;
    if (!wasPaused) _togglePause();

    final allParticipants = chat.participants.toList()..sort();
    final current = Set<String>.from(_activeFilter.ignoredParticipants);
    var search = '';

    bool looksLikeBot(String name) {
      final lower = name.toLowerCase();
      return lower.contains('meta ai') ||
          lower.endsWith(' bot') ||
          lower == 'bot' ||
          lower.contains('assistente');
    }

    final result = await showDialog<Set<String>>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final filtered = search.isEmpty
                ? allParticipants
                : allParticipants
                    .where((p) => p.toLowerCase().contains(search.toLowerCase()))
                    .toList();

            return AlertDialog(
              title: const Text('Ignorar usuários no Wrapped'),
              content: SizedBox(
                width: 400,
                height: 400,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Remova bots (como Meta AI) ou participantes indesejados dos stories e rankings.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Buscar usuário (ex: Meta AI)...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (v) => setDialogState(() => search = v),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: () => setDialogState(() {
                            for (final p in allParticipants) {
                              if (looksLikeBot(p)) current.add(p);
                            }
                          }),
                          child: const Text('Marcar bots (Meta AI)'),
                        ),
                        TextButton(
                          onPressed: () => setDialogState(() => current.clear()),
                          child: const Text('Limpar'),
                        ),
                      ],
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, idx) {
                          final name = filtered[idx];
                          return CheckboxListTile(
                            dense: true,
                            value: current.contains(name),
                            title: Text(name, overflow: TextOverflow.ellipsis),
                            subtitle: looksLikeBot(name)
                                ? const Text('Possível bot')
                                : null,
                            onChanged: (checked) {
                              setDialogState(() {
                                if (checked == true) {
                                  current.add(name);
                                } else {
                                  current.remove(name);
                                }
                              });
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(current),
                  child: const Text('Aplicar'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result != null && mounted) {
      final newFilter = _activeFilter.copyWith(ignoredParticipants: result);
      final newStats = await ChatStatisticsEngine.computeStatistics(
        chat.messages,
        filter: newFilter,
      );
      if (newStats.totalMessages > 0 && mounted) {
        setState(() {
          _activeFilter = newFilter;
          _activeData = WrappedStoryData.fromStatistics(chat, newStats);
          if (_currentSlide >= _activeData.slideCount) {
            _currentSlide = 0;
          }
        });
        widget.onFilterUpdated?.call(newFilter);
        _syncControllerDurationAndStart(restart: true);
      }
    }

    if (!wasPaused && mounted && _isPaused) {
      _togglePause();
    }
  }

  Future<void> _openRenameUsersDialog() async {
    final chat = widget.sourceChat;
    if (chat == null) return;

    final wasPaused = _isPaused;
    if (!wasPaused) _togglePause();

    final allParticipants = chat.participants.toList()..sort();
    final result = await showRenameParticipantsDialog(
      context: context,
      allParticipants: allParticipants,
      initialAliases: _activeFilter.participantAliases,
    );

    if (result != null && mounted) {
      final newFilter = _activeFilter.copyWith(participantAliases: result);
      final newStats = await ChatStatisticsEngine.computeStatistics(
        chat.messages,
        filter: newFilter,
      );
      if (newStats.totalMessages > 0 && mounted) {
        setState(() {
          _activeFilter = newFilter;
          _activeData = WrappedStoryData.fromStatistics(chat, newStats);
          if (_currentSlide >= _activeData.slideCount) {
            _currentSlide = 0;
          }
        });
        widget.onFilterUpdated?.call(newFilter);
        _syncControllerDurationAndStart(restart: true);
      }
    }

    if (!wasPaused && mounted && _isPaused) {
      _togglePause();
    }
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
            content: Text('Story ${_currentSlide + 1} salvo em PNG: $savedPath'),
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
            final totalSec = _activeData.totalDurationSeconds.round();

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
                        '${_activeData.slideCount} stories (10s padrão; 5s/revelação nas duplas) = '
                        '${totalSec}s • 1080×1920 @ 30fps (H.264)',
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
                                  border: Border.all(color: Colors.black26),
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
                        'Trilha Sonora Contínua (100% Offline)',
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
    final totalFrames = _activeData.slides.fold<int>(
      0,
      (sum, s) => sum + (s.durationSeconds * _config.fps).round(),
    );
    final progressNotifier = ValueNotifier<WrappedExportProgress>(
      WrappedExportProgress(
        currentFrame: 0,
        totalFrames: totalFrames,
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
        data: _activeData,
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
                          'Story ${_currentSlide + 1} de ${_activeData.slideCount} • '
                          '${_displayData.yearLabel} • ${_config.visualTheme.label}'
                          '${_config.anonymizeMode.isAnonymized ? ' • Privado' : ''}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.65),
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (widget.sourceChat != null && _availableYears.length >= 2)
                    PopupMenuButton<int>(
                      tooltip: _selectedYear != null
                          ? 'Ano filtrado: $_selectedYear'
                          : 'Filtrar ano do Wrapped',
                      onSelected: _applyYearFilter,
                      icon: Badge(
                        isLabelVisible: _selectedYear != null,
                        label: Text(
                          _selectedYear != null
                              ? _selectedYear.toString().substring(2)
                              : '',
                        ),
                        child: Icon(
                          Icons.calendar_month_rounded,
                          color: _selectedYear != null
                              ? AppTheme.whatsappTeal
                              : Colors.white,
                        ),
                      ),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 0,
                          child: Row(
                            children: [
                              Icon(
                                _selectedYear == null
                                    ? Icons.check_rounded
                                    : Icons.all_inclusive_rounded,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              const Text('Todo o histórico'),
                            ],
                          ),
                        ),
                        const PopupMenuDivider(),
                        for (final year in _availableYears)
                          PopupMenuItem(
                            value: year,
                            child: Row(
                              children: [
                                Icon(
                                  _selectedYear == year
                                      ? Icons.check_rounded
                                      : Icons.calendar_today_rounded,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text('Somente $year'),
                              ],
                            ),
                          ),
                      ],
                    ),
                  if (widget.sourceChat != null)
                    IconButton(
                      tooltip: 'Renomear usuários',
                      onPressed: _openRenameUsersDialog,
                      icon: Badge(
                        isLabelVisible:
                            _activeFilter.participantAliases.isNotEmpty,
                        label: Text(
                          '${_activeFilter.participantAliases.length}',
                        ),
                        child: Icon(
                          Icons.drive_file_rename_outline_rounded,
                          color: _activeFilter.participantAliases.isNotEmpty
                              ? AppTheme.whatsappTeal
                              : Colors.white,
                        ),
                      ),
                    ),
                  if (widget.sourceChat != null)
                    IconButton(
                      tooltip: 'Ignorar usuários / bots',
                      onPressed: _openIgnoreUsersDialog,
                      icon: Badge(
                        isLabelVisible:
                            _activeFilter.ignoredParticipants.isNotEmpty,
                        label: Text(
                          '${_activeFilter.ignoredParticipants.length}',
                        ),
                        child: const Icon(
                          Icons.person_off_outlined,
                          color: Colors.white,
                        ),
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
                                  t * _currentSlideDurationSec;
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

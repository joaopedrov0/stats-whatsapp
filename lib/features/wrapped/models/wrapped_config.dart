import 'package:flutter/material.dart';

enum WrappedAudioPreset {
  neonPulse,
  lofiChill,
  customFile,
  silent,
}

extension WrappedAudioPresetExt on WrappedAudioPreset {
  String get label {
    switch (this) {
      case WrappedAudioPreset.neonPulse:
        return 'Neon Pulse (116 BPM • Animado)';
      case WrappedAudioPreset.lofiChill:
        return 'Lo-Fi Chill (88 BPM • Nostálgico)';
      case WrappedAudioPreset.customFile:
        return 'Áudio local (.mp3 / .wav / .m4a)';
      case WrappedAudioPreset.silent:
        return 'Sem trilha sonora';
    }
  }

  double get bpm {
    switch (this) {
      case WrappedAudioPreset.neonPulse:
        return 116.0;
      case WrappedAudioPreset.lofiChill:
        return 88.0;
      case WrappedAudioPreset.customFile:
        return 110.0;
      case WrappedAudioPreset.silent:
        return 100.0;
    }
  }
}

/// 2c: Temas visuais selecionáveis para o WhatsApp Wrapped (Stories, PNG e MP4).
enum WrappedVisualTheme {
  neonPulse,
  vaporwave,
  whatsappClassic,
  minimalLight,
  cyberpunk,
}

extension WrappedVisualThemeExt on WrappedVisualTheme {
  String get label {
    switch (this) {
      case WrappedVisualTheme.neonPulse:
        return 'Neon Pulse';
      case WrappedVisualTheme.vaporwave:
        return 'Vaporwave';
      case WrappedVisualTheme.whatsappClassic:
        return 'WhatsApp Clássico';
      case WrappedVisualTheme.minimalLight:
        return 'Minimalista Claro';
      case WrappedVisualTheme.cyberpunk:
        return 'Cyberpunk';
    }
  }

  bool get isLight => this == WrappedVisualTheme.minimalLight;

  Color get previewColor {
    switch (this) {
      case WrappedVisualTheme.neonPulse:
        return const Color(0xFF00E5A8);
      case WrappedVisualTheme.vaporwave:
        return const Color(0xFFE879F9);
      case WrappedVisualTheme.whatsappClassic:
        return const Color(0xFF25D366);
      case WrappedVisualTheme.minimalLight:
        return const Color(0xFFE2E8F0);
      case WrappedVisualTheme.cyberpunk:
        return const Color(0xFFFACC15);
    }
  }
}

/// 2b: Modo Privacidade / Anonimização 1 clique para compartilhar sem expor nomes reais.
enum WrappedAnonymizeMode {
  none,
  numbered,
  initials,
}

extension WrappedAnonymizeModeExt on WrappedAnonymizeMode {
  String get label {
    switch (this) {
      case WrappedAnonymizeMode.none:
        return 'Nomes reais';
      case WrappedAnonymizeMode.numbered:
        return 'Anônimo (Pessoa 1, 2...)';
      case WrappedAnonymizeMode.initials:
        return 'Iniciais (A.S., B.)';
    }
  }

  bool get isAnonymized => this != WrappedAnonymizeMode.none;
}

class WrappedExportConfig {
  const WrappedExportConfig({
    this.secondsPerSlide = fixedSecondsPerSlide,
    this.fps = 30,
    this.width = 1080,
    this.height = 1920,
    this.audioPreset = WrappedAudioPreset.neonPulse,
    this.customAudioPath,
    this.visualTheme = WrappedVisualTheme.neonPulse,
    this.anonymizeMode = WrappedAnonymizeMode.none,
  });

  /// Duração fixa de cada story (10 segundos para leitura confortável).
  static const double fixedSecondsPerSlide = 10.0;

  final double secondsPerSlide;
  final int fps;
  final int width;
  final int height;
  final WrappedAudioPreset audioPreset;
  final String? customAudioPath;
  final WrappedVisualTheme visualTheme;
  final WrappedAnonymizeMode anonymizeMode;

  int get framesPerSlide => (secondsPerSlide * fps).round();

  double totalDurationSeconds(int slideCount) => secondsPerSlide * slideCount;
  int totalFrames(int slideCount) => framesPerSlide * slideCount;

  WrappedExportConfig copyWith({
    double? secondsPerSlide,
    int? fps,
    int? width,
    int? height,
    WrappedAudioPreset? audioPreset,
    String? customAudioPath,
    bool clearCustomAudioPath = false,
    WrappedVisualTheme? visualTheme,
    WrappedAnonymizeMode? anonymizeMode,
  }) {
    return WrappedExportConfig(
      secondsPerSlide: secondsPerSlide ?? this.secondsPerSlide,
      fps: fps ?? this.fps,
      width: width ?? this.width,
      height: height ?? this.height,
      audioPreset: audioPreset ?? this.audioPreset,
      customAudioPath:
          clearCustomAudioPath ? null : (customAudioPath ?? this.customAudioPath),
      visualTheme: visualTheme ?? this.visualTheme,
      anonymizeMode: anonymizeMode ?? this.anonymizeMode,
    );
  }
}

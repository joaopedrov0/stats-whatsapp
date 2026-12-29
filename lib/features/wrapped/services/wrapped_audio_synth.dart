import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/wrapped_config.dart';

class _SynthRequest {
  const _SynthRequest({
    required this.preset,
    required this.durationSeconds,
  });

  final WrappedAudioPreset preset;
  final double durationSeconds;
}

/// Sintetizador de trilhas sonoras 100% offline em Dart puro (WAV PCM 16-bit estéreo, 44.1 kHz).
/// Zero arquivos externos, zero direitos autorais e sincronizado ao BPM da animação.
class WrappedAudioSynth {
  WrappedAudioSynth._();

  static const int sampleRate = 44100;
  static const int numChannels = 2;

  static Future<Uint8List> generateWavAsync({
    required WrappedAudioPreset preset,
    required double durationSeconds,
  }) {
    if (durationSeconds <= 6.0) {
      return SynchronousFuture(
        generateWavSync(preset: preset, durationSeconds: durationSeconds),
      );
    }
    return compute(
      _generateInIsolate,
      _SynthRequest(preset: preset, durationSeconds: durationSeconds),
    );
  }

  static Uint8List _generateInIsolate(_SynthRequest req) {
    return generateWavSync(
      preset: req.preset,
      durationSeconds: req.durationSeconds,
    );
  }

  static Uint8List generateWavSync({
    required WrappedAudioPreset preset,
    required double durationSeconds,
  }) {
    final totalSamples = (durationSeconds * sampleRate).round().clamp(1, sampleRate * 180);
    final pcmBytes = totalSamples * numChannels * 2;
    final buffer = ByteData(44 + pcmBytes);

    // Cabeçalho RIFF/WAVE padrão (PCM 16-bit signed LE, 44100 Hz, 2 canais)
    _writeAscii(buffer, 0, 'RIFF');
    buffer.setUint32(4, 36 + pcmBytes, Endian.little);
    _writeAscii(buffer, 8, 'WAVE');
    _writeAscii(buffer, 12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little); // PCM chunk size
    buffer.setUint16(20, 1, Endian.little); // AudioFormat = PCM
    buffer.setUint16(22, numChannels, Endian.little);
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * numChannels * 2, Endian.little); // ByteRate
    buffer.setUint16(32, numChannels * 2, Endian.little); // BlockAlign
    buffer.setUint16(34, 16, Endian.little); // BitsPerSample
    _writeAscii(buffer, 36, 'data');
    buffer.setUint32(40, pcmBytes, Endian.little);

    if (preset == WrappedAudioPreset.silent) {
      return buffer.buffer.asUint8List();
    }

    if (preset == WrappedAudioPreset.lofiChill) {
      _renderLofiChill(buffer, totalSamples, durationSeconds);
    } else {
      _renderNeonPulse(buffer, totalSamples, durationSeconds);
    }

    return buffer.buffer.asUint8List();
  }

  /// Trilha 1: "Neon Pulse" (116 BPM) — synth-pop moderno, enérgico e envolvente.
  static void _renderNeonPulse(
    ByteData buffer,
    int totalSamples,
    double durationSeconds,
  ) {
    const bpm = 116.0;
    const beatDur = 60.0 / bpm;
    const twoPi = 2.0 * math.pi;

    // Progressão: Fmaj7 -> Cmaj7 -> Am7 -> G6 (4 tempos cada acorde = 16 tempos/ciclo)
    const chords = [
      [174.61, 220.00, 261.63, 329.63], // Fmaj7
      [130.81, 196.00, 246.94, 329.63], // Cmaj7
      [220.00, 261.63, 329.63, 392.00], // Am7
      [196.00, 246.94, 293.66, 329.63], // G6
    ];
    const bassRoots = [87.31, 65.41, 110.00, 98.00];
    const arpNotes = [
      523.25, 659.25, 783.99, 659.25,
      587.33, 659.25, 880.00, 783.99,
    ];

    var rng = 1337;
    double nextNoise() {
      rng = (rng * 1664525 + 1013904223) & 0x7fffffff;
      return (rng / 0x3fffffff) - 1.0;
    }

    var lpNoise = 0.0;
    var byteOffset = 44;

    for (var i = 0; i < totalSamples; i++) {
      final t = i / sampleRate;
      final beatPos = t / beatDur;
      final beatFrac = beatPos - beatPos.floor();
      final step16 = (beatPos * 4).floor();
      final stepFrac = (beatPos * 4) - step16;
      final chordIdx = (beatPos ~/ 4) % chords.length;

      // Sidechain suave no bumbo (dá o "breathing" moderno de música eletrônica)
      final sidechain = 0.52 + 0.48 * math.min(1.0, beatFrac * 2.6);

      // 1. Kick 4-on-the-floor
      var kick = 0.0;
      if (beatFrac < 0.24) {
        final kEnv = math.exp(-beatFrac * 18.0);
        final kPhase = twoPi * (46.0 * beatFrac + 16.0 * (1.0 - math.exp(-beatFrac * 35.0)));
        kick = math.sin(kPhase) * kEnv * 0.42;
      }

      // 2. Hi-hat em contratempo (colcheias e semicolcheias leves)
      final rawNoise = nextNoise();
      lpNoise = lpNoise * 0.72 + rawNoise * 0.28;
      final hpNoise = rawNoise - lpNoise;
      var hat = 0.0;
      if (step16 % 2 == 1 && stepFrac < 0.35) {
        final hatAccent = (step16 % 4 == 2) ? 0.14 : 0.07;
        hat = hpNoise * math.exp(-stepFrac * 28.0) * hatAccent;
      }

      // 3. Clap/snare suave nos tempos 2 e 4
      var snare = 0.0;
      final beatInBar = beatPos.floor() % 4;
      if ((beatInBar == 1 || beatInBar == 3) && beatFrac < 0.18) {
        snare = hpNoise * math.exp(-beatFrac * 22.0) * 0.16;
      }

      // 4. Sub-bass quente com leve harmônico
      final bassFreq = bassRoots[chordIdx];
      final bassEnv = 0.75 + 0.25 * math.exp(-beatFrac * 6.0);
      final bass = (math.sin(twoPi * bassFreq * t) * 0.24 +
              math.sin(twoPi * bassFreq * 2 * t) * 0.06) *
          bassEnv *
          sidechain;

      // 5. Pad estéreo quente (leve detune entre L e R para abertura espacial)
      var padL = 0.0;
      var padR = 0.0;
      final chord = chords[chordIdx];
      for (final f in chord) {
        padL += math.sin(twoPi * (f * 0.9985) * t) + 0.22 * math.sin(twoPi * f * 2 * t);
        padR += math.sin(twoPi * (f * 1.0015) * t) + 0.22 * math.sin(twoPi * f * 2 * t);
      }
      padL *= 0.055 * sidechain;
      padR *= 0.055 * sidechain;

      // 6. Pluck/Arpejo brilhante em semicolcheias alternadas
      var arp = 0.0;
      if (step16 % 2 == 0) {
        final noteFreq = arpNotes[(step16 ~/ 2 + chordIdx * 2) % arpNotes.length];
        final env = math.exp(-stepFrac * 8.5);
        arp = (math.sin(twoPi * noteFreq * t) + 0.35 * math.sin(twoPi * noteFreq * 2 * t)) *
            env *
            0.095;
      }

      // Fade-in (0.4s) e fade-out suave (1.4s)
      final fadeIn = math.min(1.0, t / 0.4);
      final fadeOut = math.min(1.0, math.max(0.0, (durationSeconds - t) / 1.4));
      final master = fadeIn * fadeOut * 0.92;

      final left = _softClip((kick + hat + snare + bass + padL + arp * 0.85) * master);
      final right = _softClip((kick + hat + snare + bass + padR + arp * 1.15) * master);

      buffer.setInt16(byteOffset, (left * 32767).round(), Endian.little);
      buffer.setInt16(byteOffset + 2, (right * 32767).round(), Endian.little);
      byteOffset += 4;
    }
  }

  /// Trilha 2: "Lo-Fi Chill" (88 BPM) — acordes de piano elétrico suaves e nostálgicos.
  static void _renderLofiChill(
    ByteData buffer,
    int totalSamples,
    double durationSeconds,
  ) {
    const bpm = 88.0;
    const beatDur = 60.0 / bpm;
    const twoPi = 2.0 * math.pi;

    // Dm9 -> G13 -> Cmaj9 -> Am9
    const chords = [
      [146.83, 220.00, 261.63, 329.63],
      [196.00, 246.94, 329.63, 349.23],
      [130.81, 196.00, 246.94, 293.66],
      [220.00, 261.63, 329.63, 493.88],
    ];
    const bassRoots = [73.42, 98.00, 65.41, 110.00];
    const melody = [523.25, 587.33, 659.25, 783.99, 659.25, 587.33];

    var rng = 4242;
    double nextNoise() {
      rng = (rng * 1664525 + 1013904223) & 0x7fffffff;
      return (rng / 0x3fffffff) - 1.0;
    }

    var lpNoise = 0.0;
    var byteOffset = 44;

    for (var i = 0; i < totalSamples; i++) {
      final t = i / sampleRate;
      final beatPos = t / beatDur;
      final beatInBar = beatPos.floor() % 4;
      final beatFrac = beatPos - beatPos.floor();
      final barFrac = (beatPos % 4.0) / 4.0;
      final chordIdx = (beatPos ~/ 4) % chords.length;

      // Leve vibrato analógico ("tape wobble")
      final wobble = 1.0 + 0.0018 * math.sin(twoPi * 0.45 * t);

      // Piano elétrico Rhodes (FM suave) atacado no início do compasso
      final chordEnv = math.min(1.0, barFrac * 24.0) * math.exp(-barFrac * 2.1);
      var epL = 0.0;
      var epR = 0.0;
      for (final f in chords[chordIdx]) {
        final fw = f * wobble;
        final mod = 0.45 * math.exp(-barFrac * 6.0) * math.sin(twoPi * fw * 2.0 * t);
        epL += math.sin(twoPi * (fw * 0.999) * t + mod);
        epR += math.sin(twoPi * (fw * 1.001) * t + mod);
      }
      epL *= 0.085 * chordEnv;
      epR *= 0.085 * chordEnv;

      // Kick suave no 1 e no 3
      var kick = 0.0;
      if ((beatInBar == 0 || beatInBar == 2) && beatFrac < 0.25) {
        final env = math.exp(-beatFrac * 15.0);
        kick = math.sin(twoPi * (44.0 * beatFrac + 11.0 * (1 - math.exp(-beatFrac * 28.0)))) *
            env *
            0.34;
      }

      // Snare macia (brush) no 2 e no 4
      final n = nextNoise();
      lpNoise = lpNoise * 0.85 + n * 0.15;
      var snare = 0.0;
      if ((beatInBar == 1 || beatInBar == 3) && beatFrac < 0.2) {
        snare = (n - lpNoise) * math.exp(-beatFrac * 20.0) * 0.12;
      }

      // Baixo redondo
      final bass = math.sin(twoPi * bassRoots[chordIdx] * wobble * t) * 0.22;

      // Melodia suave de sino a cada 2 tempos
      final melStep = (beatPos / 2).floor();
      final melFrac = (beatPos / 2) - melStep;
      final melFreq = melody[melStep % melody.length] * wobble;
      final bell = math.sin(twoPi * melFreq * t) * math.exp(-melFrac * 4.5) * 0.075;

      // Textura bem sutil de vinil
      final vinyl = (n - lpNoise) * 0.006;

      final fadeIn = math.min(1.0, t / 0.6);
      final fadeOut = math.min(1.0, math.max(0.0, (durationSeconds - t) / 1.6));
      final master = fadeIn * fadeOut * 0.9;

      final left = _softClip((epL + kick + snare + bass + bell * 1.15 + vinyl) * master);
      final right = _softClip((epR + kick + snare + bass + bell * 0.85 + vinyl) * master);

      buffer.setInt16(byteOffset, (left * 32767).round(), Endian.little);
      buffer.setInt16(byteOffset + 2, (right * 32767).round(), Endian.little);
      byteOffset += 4;
    }
  }

  static double _softClip(double x) {
    // Saturação suave (tanh-like) para evitar clipping digital duro.
    if (x > 1.0) return 1.0;
    if (x < -1.0) return -1.0;
    return x - (x * x * x) / 3.0 * 0.25;
  }

  static void _writeAscii(ByteData data, int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      data.setUint8(offset + i, value.codeUnitAt(i));
    }
  }
}

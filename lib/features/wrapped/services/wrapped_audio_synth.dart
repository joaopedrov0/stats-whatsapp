import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/wrapped_config.dart';

class _SynthRequest {
  const _SynthRequest({
    required this.preset,
    required this.durationSeconds,
    required this.seamlessLoop,
  });

  final WrappedAudioPreset preset;
  final double durationSeconds;
  final bool seamlessLoop;
}

/// Sintetizador de trilhas sonoras 100% offline em Dart puro (WAV PCM 16-bit estéreo, 44.1 kHz).
/// Suporta geração contínua sem cortes para toda a duração do MP4 e loop contínuo perfeito
/// (sem fade-out/silêncio nas emendas) para o Modo Stories.
class WrappedAudioSynth {
  WrappedAudioSynth._();

  static const int sampleRate = 44100;
  static const int numChannels = 2;

  /// Duração exata de um ciclo musical longo (64 tempos = 16 compassos) para loop contínuo.
  static double seamlessLoopDurationSeconds(WrappedAudioPreset preset) {
    final bpm = preset == WrappedAudioPreset.lofiChill ? 88.0 : 116.0;
    return (60.0 / bpm) * 64.0; // ~33.1s (Neon Pulse) ou ~43.6s (Lo-Fi Chill)
  }

  static Future<Uint8List> generateWavAsync({
    required WrappedAudioPreset preset,
    required double durationSeconds,
    bool seamlessLoop = false,
  }) {
    if (durationSeconds <= 6.0) {
      return SynchronousFuture(
        generateWavSync(
          preset: preset,
          durationSeconds: durationSeconds,
          seamlessLoop: seamlessLoop,
        ),
      );
    }
    return compute(
      _generateInIsolate,
      _SynthRequest(
        preset: preset,
        durationSeconds: durationSeconds,
        seamlessLoop: seamlessLoop,
      ),
    );
  }

  static Uint8List _generateInIsolate(_SynthRequest req) {
    return generateWavSync(
      preset: req.preset,
      durationSeconds: req.durationSeconds,
      seamlessLoop: req.seamlessLoop,
    );
  }

  static Uint8List generateWavSync({
    required WrappedAudioPreset preset,
    required double durationSeconds,
    bool seamlessLoop = false,
  }) {
    final totalSamples =
        (durationSeconds * sampleRate).round().clamp(1, sampleRate * 600);
    final pcmBytes = totalSamples * numChannels * 2;
    final buffer = ByteData(44 + pcmBytes);

    _writeAscii(buffer, 0, 'RIFF');
    buffer.setUint32(4, 36 + pcmBytes, Endian.little);
    _writeAscii(buffer, 8, 'WAVE');
    _writeAscii(buffer, 12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little);
    buffer.setUint16(20, 1, Endian.little);
    buffer.setUint16(22, numChannels, Endian.little);
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * numChannels * 2, Endian.little);
    buffer.setUint16(32, numChannels * 2, Endian.little);
    buffer.setUint16(34, 16, Endian.little);
    _writeAscii(buffer, 36, 'data');
    buffer.setUint32(40, pcmBytes, Endian.little);

    if (preset == WrappedAudioPreset.silent) {
      return buffer.buffer.asUint8List();
    }

    if (preset == WrappedAudioPreset.lofiChill) {
      _renderLofiChill(buffer, totalSamples, durationSeconds, seamlessLoop);
    } else {
      _renderNeonPulse(buffer, totalSamples, durationSeconds, seamlessLoop);
    }

    return buffer.buffer.asUint8List();
  }

  /// Trilha 1: "Neon Pulse" (116 BPM) — synth-pop contínuo sem cortes.
  static void _renderNeonPulse(
    ByteData buffer,
    int totalSamples,
    double durationSeconds,
    bool seamlessLoop,
  ) {
    const bpm = 116.0;
    const beatDur = 60.0 / bpm;
    const twoPi = 2.0 * math.pi;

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
      final section = (beatPos ~/ 16) % 4; // Variação musical sutil a cada 4 compassos

      final sidechain = 0.54 + 0.46 * math.min(1.0, beatFrac * 2.6);

      var kick = 0.0;
      if (beatFrac < 0.24) {
        final kEnv = math.exp(-beatFrac * 18.0);
        final kPhase = twoPi *
            (46.0 * beatFrac + 16.0 * (1.0 - math.exp(-beatFrac * 35.0)));
        kick = math.sin(kPhase) * kEnv * 0.40;
      }

      final rawNoise = nextNoise();
      lpNoise = lpNoise * 0.72 + rawNoise * 0.28;
      final hpNoise = rawNoise - lpNoise;
      var hat = 0.0;
      if (step16 % 2 == 1 && stepFrac < 0.35) {
        final hatAccent = (step16 % 4 == 2) ? 0.13 : 0.065;
        hat = hpNoise * math.exp(-stepFrac * 28.0) * hatAccent;
      }

      var snare = 0.0;
      final beatInBar = beatPos.floor() % 4;
      if ((beatInBar == 1 || beatInBar == 3) && beatFrac < 0.18) {
        snare = hpNoise * math.exp(-beatFrac * 22.0) * 0.15;
      }

      final bassFreq = bassRoots[chordIdx];
      final bassEnv = 0.76 + 0.24 * math.exp(-beatFrac * 6.0);
      final bass = (math.sin(twoPi * bassFreq * t) * 0.23 +
              math.sin(twoPi * bassFreq * 2 * t) * 0.055) *
          bassEnv *
          sidechain;

      var padL = 0.0;
      var padR = 0.0;
      final harmonicMix = (section == 1 || section == 3) ? 0.28 : 0.18;
      for (final f in chords[chordIdx]) {
        padL += math.sin(twoPi * (f * 0.9985) * t) +
            harmonicMix * math.sin(twoPi * f * 2 * t);
        padR += math.sin(twoPi * (f * 1.0015) * t) +
            harmonicMix * math.sin(twoPi * f * 2 * t);
      }
      padL *= 0.054 * sidechain;
      padR *= 0.054 * sidechain;

      var arp = 0.0;
      if (step16 % 2 == 0) {
        final noteIdx = (step16 ~/ 2 + chordIdx * 2 + section) % arpNotes.length;
        final noteFreq = arpNotes[noteIdx];
        final env = math.exp(-stepFrac * 8.0);
        final arpGain = (section == 2) ? 0.065 : 0.095;
        arp = (math.sin(twoPi * noteFreq * t) +
                0.32 * math.sin(twoPi * noteFreq * 2 * t)) *
            env *
            arpGain;
      }

      // Em loop contínuo (Stories): micro-rampa de 8ms nas pontas apenas para evitar clique,
      // SEM fade-out/silêncio! No MP4 completo: fade-in 0.5s e fade-out suave 2.0s no fim.
      final double envMaster;
      if (seamlessLoop) {
        final edgeIn = math.min(1.0, i / 360.0);
        final edgeOut = math.min(1.0, (totalSamples - 1 - i) / 360.0);
        envMaster = edgeIn * edgeOut * 0.90;
      } else {
        final fadeIn = math.min(1.0, t / 0.5);
        final fadeOut =
            math.min(1.0, math.max(0.0, (durationSeconds - t) / 2.0));
        envMaster = fadeIn * fadeOut * 0.90;
      }

      final left = _softClip((kick + hat + snare + bass + padL + arp * 0.85) * envMaster);
      final right = _softClip((kick + hat + snare + bass + padR + arp * 1.15) * envMaster);

      buffer.setInt16(byteOffset, (left * 32767).round(), Endian.little);
      buffer.setInt16(byteOffset + 2, (right * 32767).round(), Endian.little);
      byteOffset += 4;
    }
  }

  /// Trilha 2: "Lo-Fi Chill" (88 BPM) — acordes suaves e contínuos sem cortes.
  static void _renderLofiChill(
    ByteData buffer,
    int totalSamples,
    double durationSeconds,
    bool seamlessLoop,
  ) {
    const bpm = 88.0;
    const beatDur = 60.0 / bpm;
    const twoPi = 2.0 * math.pi;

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

      final wobble = 1.0 + 0.0016 * math.sin(twoPi * 0.45 * t);

      final chordEnv = math.min(1.0, barFrac * 24.0) * math.exp(-barFrac * 2.0);
      var epL = 0.0;
      var epR = 0.0;
      for (final f in chords[chordIdx]) {
        final fw = f * wobble;
        final mod = 0.42 * math.exp(-barFrac * 6.0) * math.sin(twoPi * fw * 2.0 * t);
        epL += math.sin(twoPi * (fw * 0.999) * t + mod);
        epR += math.sin(twoPi * (fw * 1.001) * t + mod);
      }
      epL *= 0.085 * chordEnv;
      epR *= 0.085 * chordEnv;

      var kick = 0.0;
      if ((beatInBar == 0 || beatInBar == 2) && beatFrac < 0.25) {
        final env = math.exp(-beatFrac * 15.0);
        kick = math.sin(twoPi *
                (44.0 * beatFrac + 11.0 * (1 - math.exp(-beatFrac * 28.0)))) *
            env *
            0.34;
      }

      final n = nextNoise();
      lpNoise = lpNoise * 0.85 + n * 0.15;
      var snare = 0.0;
      if ((beatInBar == 1 || beatInBar == 3) && beatFrac < 0.2) {
        snare = (n - lpNoise) * math.exp(-beatFrac * 20.0) * 0.12;
      }

      final bass = math.sin(twoPi * bassRoots[chordIdx] * wobble * t) * 0.22;

      final melStep = (beatPos / 2).floor();
      final melFrac = (beatPos / 2) - melStep;
      final melFreq = melody[melStep % melody.length] * wobble;
      final bell = math.sin(twoPi * melFreq * t) * math.exp(-melFrac * 4.5) * 0.075;

      final vinyl = (n - lpNoise) * 0.005;

      final double envMaster;
      if (seamlessLoop) {
        final edgeIn = math.min(1.0, i / 360.0);
        final edgeOut = math.min(1.0, (totalSamples - 1 - i) / 360.0);
        envMaster = edgeIn * edgeOut * 0.90;
      } else {
        final fadeIn = math.min(1.0, t / 0.6);
        final fadeOut =
            math.min(1.0, math.max(0.0, (durationSeconds - t) / 2.0));
        envMaster = fadeIn * fadeOut * 0.90;
      }

      final left = _softClip((epL + kick + snare + bass + bell * 1.15 + vinyl) * envMaster);
      final right = _softClip((epR + kick + snare + bass + bell * 0.85 + vinyl) * envMaster);

      buffer.setInt16(byteOffset, (left * 32767).round(), Endian.little);
      buffer.setInt16(byteOffset + 2, (right * 32767).round(), Endian.little);
      byteOffset += 4;
    }
  }

  static double _softClip(double x) {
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

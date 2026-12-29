import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/wrapped_config.dart';
import '../models/wrapped_story_data.dart';

/// Renderizador unificado de Motion Design (1080×1920 lógico) com:
/// - Uma ideia clara por story (arquitetura dinâmica de slides)
/// - Ícones vetoriais reais (`Icons.*`), emojis apenas no contador de emojis e 🔥 na ofensiva
/// - 5 temas visuais + sincronização ao BPM da trilha sonora contínua.
class WrappedCanvasRenderer {
  WrappedCanvasRenderer._();

  static const double designWidth = 1080.0;
  static const double designHeight = 1920.0;
  static const String watermarkText =
      'Unofficial private WhatsApp Wrapped 2026 by mastrien';

  static void paint({
    required Canvas canvas,
    required Size size,
    required WrappedStoryData data,
    required int slideIndex,
    required double slideProgress,
    required double globalSeconds,
    double bpm = 116.0,
    bool showStoryBars = true,
    WrappedVisualTheme theme = WrappedVisualTheme.neonPulse,
  }) {
    if (data.slides.isEmpty) return;
    final safeSlide = slideIndex.clamp(0, data.slides.length - 1);
    final spec = data.slides[safeSlide];
    final t = slideProgress.clamp(0.0, 1.0);

    final beatPos = globalSeconds * (bpm / 60.0);
    final beatFrac = beatPos - beatPos.floor();
    final beatPulse =
        math.pow(math.max(0.0, 1.0 - beatFrac * 2.4), 2.2).toDouble();

    final palette = _slidePalette(theme, safeSlide);

    canvas.save();
    canvas.scale(size.width / designWidth, size.height / designHeight);
    canvas.clipRect(const Rect.fromLTWH(0, 0, designWidth, designHeight));

    canvas.drawRect(
      const Rect.fromLTWH(0, 0, designWidth, designHeight),
      Paint()..color = palette.baseColor,
    );

    // Transições proporcionais em tempo real (~0.5s entrada/saída, independente se o slide dura 10s ou 25s)
    final fadeWindow = (0.55 / spec.durationSeconds).clamp(0.02, 0.08);
    final enterOpacity = _easeOutCubic(_mapRange(t, 0.0, fadeWindow));
    final exitOpacity = 1.0 - _easeInCubic(_mapRange(t, 1.0 - fadeWindow, 1.0));
    final opacity = math.min(enterOpacity, exitOpacity);

    final enterScale = 1.03 - 0.03 * _easeOutCubic(_mapRange(t, 0.0, fadeWindow * 1.4));
    final exitScale = 1.0 - 0.03 * _easeInCubic(_mapRange(t, 1.0 - fadeWindow, 1.0));
    final frameScale = enterScale * exitScale;

    canvas.saveLayer(
      const Rect.fromLTWH(0, 0, designWidth, designHeight),
      Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
    );

    _paintAtmosphere(
      canvas,
      palette: palette,
      globalSeconds: globalSeconds,
      beatPulse: beatPulse,
      slideIndex: safeSlide,
    );

    canvas.save();
    canvas.translate(designWidth / 2, designHeight / 2);
    canvas.scale(frameScale);
    canvas.translate(-designWidth / 2, -designHeight / 2);

    switch (spec.kind) {
      case WrappedSlideKind.intro:
        _paintIntro(canvas, data, palette, t, beatPulse);
      case WrappedSlideKind.bigNumbers:
        _paintBigNumbers(canvas, data, palette, t, beatPulse);
      case WrappedSlideKind.topParticipants:
        _paintTopParticipants(canvas, data, palette, t);
      case WrappedSlideKind.timeline:
        _paintTimeline(canvas, data, palette, t, beatPulse);
      case WrappedSlideKind.heatmap:
        _paintHeatmap(canvas, data, palette, t, beatPulse);
      case WrappedSlideKind.habits:
        _paintHabits(canvas, data, palette, t, beatPulse);
      case WrappedSlideKind.longestMessage:
        _paintLongestMessage(canvas, data, palette, t);
      case WrappedSlideKind.awards:
        _paintAwards(canvas, data, palette, t);
      case WrappedSlideKind.replyTimeRanking:
        _paintReplyTimeRanking(canvas, data, palette, t);
      case WrappedSlideKind.topPairsReveal:
        _paintTopPairsReveal(canvas, data, palette, spec, t, beatPulse);
      case WrappedSlideKind.laughRanking:
        _paintLaughRanking(canvas, data, palette, t, beatPulse);
      case WrappedSlideKind.monologueRanking:
        _paintMonologueRanking(canvas, data, palette, t);
      case WrappedSlideKind.uniqueVocabulary:
        _paintUniqueVocabulary(canvas, data, palette, spec, t);
      case WrappedSlideKind.topPhrasesPerUser:
        _paintTopPhrasesPerUser(canvas, data, palette, spec, t);
      case WrappedSlideKind.vocabAndSummary:
        _paintVocabSummary(canvas, data, palette, t, beatPulse);
    }

    canvas.restore();
    canvas.restore();

    if (showStoryBars) {
      _paintStoryProgressBars(canvas, palette, data.slides.length, safeSlide, t);
    }

    _drawText(
      canvas,
      watermarkText,
      offset: const Offset(36, designHeight - 74),
      maxWidth: designWidth - 72,
      align: TextAlign.center,
      style: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary.withValues(alpha: 0.48),
        letterSpacing: 0.4,
      ),
    );

    canvas.restore();
  }

  // ===========================================================================
  // Atmosfera viva + Barras de Stories adaptáveis
  // ===========================================================================

  static void _paintAtmosphere(
    Canvas canvas, {
    required _SlidePalette palette,
    required double globalSeconds,
    required double beatPulse,
    required int slideIndex,
  }) {
    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        const Offset(designWidth * 0.78, designHeight),
        palette.bgColors,
        const [0.0, 0.52, 1.0],
      );
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, designWidth, designHeight),
      bgPaint,
    );

    final driftX = math.sin(globalSeconds * 0.85 + slideIndex) * 75;
    final driftY = math.cos(globalSeconds * 0.7 + slideIndex * 1.4) * 60;
    final orbRadiusBoost = beatPulse * 24.0;
    final orbAlphaScale = palette.isLight ? 0.55 : 1.0;

    canvas.drawCircle(
      Offset(designWidth - 110 + driftX, 240 + driftY),
      350 + orbRadiusBoost,
      Paint()
        ..color =
            palette.orb1.withValues(alpha: (0.36 + beatPulse * 0.08) * orbAlphaScale)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 130),
    );
    canvas.drawCircle(
      Offset(130 - driftX, designHeight - 220 - driftY),
      340 + orbRadiusBoost,
      Paint()
        ..color =
            palette.orb2.withValues(alpha: (0.32 + beatPulse * 0.07) * orbAlphaScale)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 135),
    );

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = palette.textPrimary.withValues(alpha: 0.06 + beatPulse * 0.025);
    canvas.drawCircle(
      Offset(designWidth * 0.86, 360),
      260 + beatPulse * 12,
      ringPaint,
    );
    canvas.drawCircle(
      Offset(designWidth * 0.12, designHeight * 0.82),
      310 + beatPulse * 10,
      ringPaint,
    );

    for (var i = 0; i < 14; i++) {
      final seed = (i * 97 + slideIndex * 31) % 100;
      final baseX = (seed / 100.0) * designWidth;
      final speed = 28.0 + (i % 5) * 14.0;
      final y = designHeight +
          100 -
          ((globalSeconds * speed + i * 145) % (designHeight + 200));
      final x = baseX + math.sin(globalSeconds * 1.1 + i) * 28;
      final radius = 3.5 + (i % 4) * 2.2;
      final alpha = (0.08 + (i % 3) * 0.06 + beatPulse * 0.04) *
          (palette.isLight ? 0.6 : 1.0);
      canvas.drawCircle(
        Offset(x, y),
        radius,
        Paint()..color = palette.textPrimary.withValues(alpha: alpha),
      );
    }
  }

  static void _paintStoryProgressBars(
    Canvas canvas,
    _SlidePalette palette,
    int totalCount,
    int currentSlide,
    double progress,
  ) {
    const topY = 58.0;
    const pad = 36.0;
    final gap = totalCount > 14 ? 4.5 : 7.0;
    final barW = math.max(
      6.0,
      (designWidth - pad * 2 - gap * (totalCount - 1)) / totalCount,
    );

    for (var i = 0; i < totalCount; i++) {
      final x = pad + i * (barW + gap);
      final bg = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, topY, barW, 7.0),
        const Radius.circular(99),
      );
      canvas.drawRRect(
        bg,
        Paint()..color = palette.textPrimary.withValues(alpha: 0.22),
      );

      final fill = i < currentSlide
          ? 1.0
          : i > currentSlide
              ? 0.0
              : progress;
      if (fill > 0) {
        final fg = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, topY, barW * fill, 7.0),
          const Radius.circular(99),
        );
        canvas.drawRRect(fg, Paint()..color = palette.textPrimary);
      }
    }
  }

  // ===========================================================================
  // 1. INTRO
  // ===========================================================================

  static void _paintIntro(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    double t,
    double beatPulse,
  ) {
    final badgeS = _spring(_mapRange(t, 0.03, 0.18));
    final titleReveal = _easeOutQuart(_mapRange(t, 0.07, 0.25));
    final subReveal = _easeOutQuart(_mapRange(t, 0.13, 0.30));
    final cardS = _spring(_mapRange(t, 0.18, 0.38));
    final sheenPos = _mapRange(t, 0.40, 0.65);

    const centerOrb = Offset(designWidth / 2, 410);
    for (var r = 0; r < 3; r++) {
      final ringExpand = ((t * 2.2 + r * 0.33) % 1.0);
      final alpha = (1.0 - ringExpand) * 0.30;
      canvas.drawCircle(
        centerOrb,
        70 + ringExpand * 180,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = palette.accent.withValues(alpha: alpha),
      );
    }

    canvas.save();
    canvas.translate(centerOrb.dx, centerOrb.dy);
    canvas.scale((0.88 + 0.12 * badgeS) * (1.0 + beatPulse * 0.035));
    canvas.drawCircle(
      Offset.zero,
      78,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-78, -78),
          const Offset(78, 78),
          [palette.accent, palette.accentAlt],
        ),
    );
    _drawIconCentered(
      canvas,
      Icons.forum_rounded,
      center: Offset.zero,
      size: 74,
      color: palette.onAccentColor,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(designWidth / 2, 575);
    canvas.scale(badgeS);
    const pillW = 490.0;
    const pillH = 68.0;
    final pillRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-pillW / 2, -pillH / 2, pillW, pillH),
      const Radius.circular(999),
    );
    canvas.drawRRect(
      pillRect,
      Paint()..color = palette.accent.withValues(alpha: 0.16),
    );
    canvas.drawRRect(
      pillRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = palette.accent.withValues(alpha: 0.6),
    );
    _drawText(
      canvas,
      'RETROSPECTIVA ${data.yearLabel}',
      offset: const Offset(-pillW / 2, -19),
      maxWidth: pillW,
      align: TextAlign.center,
      style: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 3.0,
      ),
    );
    canvas.restore();

    _drawMaskedTextReveal(
      canvas,
      'WhatsApp',
      bounds: const Rect.fromLTWH(0, 645, designWidth, 128),
      reveal: titleReveal,
      align: TextAlign.center,
      style: TextStyle(
        fontSize: 112,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        letterSpacing: -2.0 + (1 - titleReveal) * 8,
        height: 1.02,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'Wrapped',
      bounds: const Rect.fromLTWH(0, 765, designWidth, 132),
      reveal: subReveal,
      align: TextAlign.center,
      style: TextStyle(
        fontSize: 116,
        fontWeight: FontWeight.w900,
        color: palette.accent,
        letterSpacing: -2.0 + (1 - subReveal) * 8,
        height: 1.02,
      ),
    );

    final cardDy = (1 - cardS) * 80;
    final cardRect = Rect.fromLTWH(68, 975 + cardDy, designWidth - 136, 360);
    _drawGlassCard(
      canvas,
      palette,
      cardRect,
      radius: 38,
      opacity: cardS,
      sheenProgress: sheenPos,
    );

    _drawText(
      canvas,
      'CONVERSA ANALISADA',
      offset: Offset(96, 1025 + cardDy),
      maxWidth: designWidth - 192,
      align: TextAlign.center,
      style: TextStyle(
        fontSize: 27,
        fontWeight: FontWeight.w700,
        color: palette.textSecondary.withValues(alpha: cardS),
        letterSpacing: 2.4,
      ),
    );
    _drawText(
      canvas,
      data.groupName,
      offset: Offset(96, 1078 + cardDy),
      maxWidth: designWidth - 192,
      align: TextAlign.center,
      maxLines: 2,
      style: TextStyle(
        fontSize: 56,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary.withValues(alpha: cardS),
        height: 1.12,
      ),
    );

    final datePill = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(designWidth / 2, 1255 + cardDy),
        width: 560,
        height: 62,
      ),
      const Radius.circular(999),
    );
    canvas.drawRRect(
      datePill,
      Paint()..color = palette.textPrimary.withValues(alpha: 0.10 * cardS),
    );
    _drawText(
      canvas,
      data.periodLabel,
      offset: Offset(96, 1236 + cardDy),
      maxWidth: designWidth - 192,
      align: TextAlign.center,
      style: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary.withValues(alpha: 0.85 * cardS),
      ),
    );
  }

  // ===========================================================================
  // 2. GRANDES NÚMEROS (🔥 na ofensiva)
  // ===========================================================================

  static void _paintBigNumbers(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    double t,
    double beatPulse,
  ) {
    final headerReveal = _easeOutQuart(_mapRange(t, 0.03, 0.16));
    final countEased = _easeOutExpo(_mapRange(t, 0.06, 0.42));
    final sheen = _mapRange(t, 0.46, 0.70);

    final msgs = (data.totalMessages * countEased).round();
    final words = (data.totalWords * countEased).round();
    final activeDays = (data.activeDays * countEased).round();
    final streak = (data.longestStreak * countEased).round();
    final avgPerDay = data.avgMessagesPerActiveDay * countEased;

    _drawMaskedTextReveal(
      canvas,
      'VOCÊS NÃO PARARAM DE FALAR',
      bounds: const Rect.fromLTWH(68, 250, designWidth - 136, 48),
      reveal: headerReveal,
      style: TextStyle(
        fontSize: 31,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.6,
      ),
    );

    canvas.drawCircle(
      const Offset(340, 410),
      190 + beatPulse * 20,
      Paint()
        ..color = palette.accent.withValues(
            alpha: (0.20 + beatPulse * 0.06) * (palette.isLight ? 0.5 : 1.0))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 95),
    );

    _drawText(
      canvas,
      _formatInt(msgs),
      offset: const Offset(64, 315),
      maxWidth: designWidth - 128,
      style: TextStyle(
        fontSize: 152,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        height: 1.0,
        letterSpacing: -5,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'mensagens trocadas no período',
      bounds: const Rect.fromLTWH(68, 488, designWidth - 136, 62),
      reveal: _easeOutQuart(_mapRange(t, 0.10, 0.26)),
      style: TextStyle(
        fontSize: 42,
        fontWeight: FontWeight.w700,
        color: palette.accentText,
      ),
    );

    final cards = <(IconData?, String?, String, String, Color)>[
      (Icons.notes_rounded, null, 'Palavras escritas', _formatInt(words), palette.accentAlt),
      (Icons.calendar_month_rounded, null, 'Dias ativos', '$activeDays de ${data.totalSpanDays}', palette.accent),
      (null, '🔥', 'Ofensiva (maior sequência)', '$streak ${streak == 1 ? 'dia' : 'dias'}', const Color(0xFFF59E0B)),
      (Icons.trending_up_rounded, null, 'Média por dia ativo', '${avgPerDay.toStringAsFixed(1)} msgs', const Color(0xFFEC4899)),
    ];

    for (var i = 0; i < cards.length; i++) {
      final s = _spring(_mapRange(t, 0.14 + i * 0.06, 0.34 + i * 0.06));
      final dx = (1 - s) * -90;
      final y = 635.0 + i * 212;
      final rect = Rect.fromLTWH(68 + dx, y, designWidth - 136, 182);
      final color = cards[i].$5;

      _drawGlassCard(
        canvas,
        palette,
        rect,
        radius: 32,
        opacity: s,
        accentBorder: color.withValues(alpha: 0.42 * s),
        sheenProgress: sheen,
      );

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(68 + dx, y + 36, 10, 110),
          const Radius.circular(99),
        ),
        Paint()..color = color.withValues(alpha: s),
      );

      final badgeCenter = Offset(146 + dx, y + 91);
      canvas.drawCircle(
        badgeCenter,
        42,
        Paint()..color = color.withValues(alpha: 0.16 * s),
      );
      if (cards[i].$1 != null) {
        _drawIconCentered(
          canvas,
          cards[i].$1!,
          center: badgeCenter,
          size: 44,
          color: color.withValues(alpha: s),
        );
      } else {
        _drawText(
          canvas,
          cards[i].$2!,
          offset: Offset(badgeCenter.dx - 38, badgeCenter.dy - 29),
          maxWidth: 76,
          align: TextAlign.center,
          style: TextStyle(fontSize: 48, color: palette.textPrimary.withValues(alpha: s)),
        );
      }

      _drawText(
        canvas,
        cards[i].$3,
        offset: Offset(214 + dx, y + 38),
        maxWidth: 520,
        style: TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w600,
          color: palette.textSecondary.withValues(alpha: s),
        ),
      );
      _drawText(
        canvas,
        cards[i].$4,
        offset: Offset(214 + dx, y + 84),
        maxWidth: designWidth - 310,
        style: TextStyle(
          fontSize: 52,
          fontWeight: FontWeight.w900,
          color: color.withValues(alpha: s),
        ),
      );
    }
  }

  // ===========================================================================
  // 3. TOP 5 PARTICIPANTES
  // ===========================================================================

  static void _paintTopParticipants(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    double t,
  ) {
    _drawMaskedTextReveal(
      canvas,
      'RANKING DO GRUPO',
      bounds: const Rect.fromLTWH(68, 225, designWidth - 136, 48),
      reveal: _easeOutQuart(_mapRange(t, 0.03, 0.18)),
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.6,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'Quem dominou\na conversa?',
      bounds: const Rect.fromLTWH(68, 280, designWidth - 136, 170),
      reveal: _easeOutQuart(_mapRange(t, 0.06, 0.24)),
      style: TextStyle(
        fontSize: 72,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        height: 1.08,
      ),
    );

    final participants = data.topParticipants;
    if (participants.isEmpty) return;
    final maxMsgs = math.max(1, participants.first.messages).toDouble();

    for (var i = 0; i < participants.length; i++) {
      final p = participants[i];
      final rowS = _spring(_mapRange(t, 0.10 + i * 0.06, 0.34 + i * 0.06));
      final barGrow = _easeOutQuart(_mapRange(t, 0.14 + i * 0.06, 0.46 + i * 0.06));
      final y = 505.0 + i * 192;

      final cardRect = Rect.fromLTWH(68, y, designWidth - 136, 166);
      _drawGlassCard(
        canvas,
        palette,
        cardRect,
        radius: 28,
        opacity: rowS,
        accentBorder: i == 0 ? palette.accent.withValues(alpha: 0.6 * rowS) : null,
      );

      if (i == 0) {
        _drawIconCentered(
          canvas,
          Icons.workspace_premium_rounded,
          center: Offset(118, y + 48),
          size: 42,
          color: const Color(0xFFFACC15).withValues(alpha: rowS),
        );
        _drawText(
          canvas,
          p.name,
          offset: Offset(148, y + 26),
          maxWidth: 430,
          maxLines: 1,
          style: TextStyle(
            fontSize: 40,
            fontWeight: FontWeight.w800,
            color: palette.textPrimary.withValues(alpha: rowS),
          ),
        );
      } else {
        _drawText(
          canvas,
          '${i + 1}. ${p.name}',
          offset: Offset(98, y + 26),
          maxWidth: 480,
          maxLines: 1,
          style: TextStyle(
            fontSize: 40,
            fontWeight: FontWeight.w800,
            color: palette.textPrimary.withValues(alpha: rowS),
          ),
        );
      }

      _drawText(
        canvas,
        '${_formatInt((p.messages * barGrow).round())} (${(p.sharePercentage * barGrow).toStringAsFixed(1)}%)',
        offset: Offset(designWidth - 520, y + 32),
        maxWidth: 422,
        align: TextAlign.right,
        style: TextStyle(
          fontSize: 33,
          fontWeight: FontWeight.w800,
          color: p.color.withValues(alpha: rowS),
        ),
      );

      const trackLeft = 98.0;
      final trackWidth = designWidth - 196;
      final trackY = y + 98;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(trackLeft, trackY, trackWidth, 34),
          const Radius.circular(99),
        ),
        Paint()..color = palette.textPrimary.withValues(alpha: 0.10 * rowS),
      );

      final barWidth = (trackWidth * (p.messages / maxMsgs) * barGrow).clamp(0.0, trackWidth);
      if (barWidth > 6) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(trackLeft, trackY, barWidth, 34),
            const Radius.circular(99),
          ),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(trackLeft, trackY),
              Offset(trackLeft + barWidth, trackY),
              [p.color.withValues(alpha: 0.85 * rowS), p.color.withValues(alpha: rowS)],
            ),
        );
        canvas.drawCircle(
          Offset(trackLeft + barWidth - 12, trackY + 17),
          14,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.65 * rowS)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
        );
      }
    }

    final champS = _spring(_mapRange(t, 0.48, 0.68));
    final champ = participants.first;
    final badgeRect = Rect.fromLTWH(68, 1515, designWidth - 136, 120);
    _drawGlassCard(
      canvas,
      palette,
      badgeRect,
      radius: 30,
      opacity: champS,
      accentBorder: palette.accent.withValues(alpha: 0.55 * champS),
      sheenProgress: _mapRange(t, 0.58, 0.82),
    );
    _drawIconLabel(
      canvas,
      icon: Icons.emoji_events_rounded,
      iconColor: palette.highlight.withValues(alpha: champS),
      text: '${champ.name} enviou ${champ.sharePercentage.toStringAsFixed(1)}% de todo o grupo!',
      origin: const Offset(104, 1554),
      maxWidth: designWidth - 208,
      iconSize: 36,
      style: TextStyle(
        fontSize: 31,
        fontWeight: FontWeight.w800,
        color: palette.accentText.withValues(alpha: champS),
      ),
    );
  }

  // ===========================================================================
  // 4. EVOLUÇÃO NO TEMPO
  // ===========================================================================

  static void _paintTimeline(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    double t,
    double beatPulse,
  ) {
    _drawMaskedTextReveal(
      canvas,
      'EVOLUÇÃO NO TEMPO',
      bounds: const Rect.fromLTWH(68, 225, designWidth - 136, 46),
      reveal: _easeOutQuart(_mapRange(t, 0.03, 0.18)),
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.6,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'O ritmo da\nsua conversa',
      bounds: const Rect.fromLTWH(68, 280, designWidth - 136, 170),
      reveal: _easeOutQuart(_mapRange(t, 0.06, 0.24)),
      style: TextStyle(
        fontSize: 72,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        height: 1.08,
      ),
    );

    const chartCard = Rect.fromLTWH(68, 490, designWidth - 136, 610);
    _drawGlassCard(canvas, palette, chartCard, radius: 34, opacity: 1.0);

    final points = data.timelinePoints;
    const plotLeft = 112.0;
    const plotRight = designWidth - 112.0;
    const plotTop = 570.0;
    const plotBottom = 990.0;
    const plotW = plotRight - plotLeft;
    const plotH = plotBottom - plotTop;

    final gridPaint = Paint()
      ..color = palette.textPrimary.withValues(alpha: 0.10)
      ..strokeWidth = 1.5;
    for (var g = 0; g <= 3; g++) {
      final gy = plotTop + plotH * (g / 3);
      canvas.drawLine(Offset(plotLeft, gy), Offset(plotRight, gy), gridPaint);
    }

    final drawProgress = _easeOutCubic(_mapRange(t, 0.10, 0.56));
    if (points.length >= 2) {
      final maxVal = math.max(1, points.map((p) => p.count).reduce(math.max)).toDouble();
      final coords = <Offset>[
        for (var i = 0; i < points.length; i++)
          Offset(
            plotLeft + plotW * (i / (points.length - 1)),
            plotBottom - (points[i].count / maxVal) * plotH * 0.92,
          ),
      ];

      final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
      for (var i = 0; i < coords.length - 1; i++) {
        final p0 = coords[i];
        final p1 = coords[i + 1];
        final midX = (p0.dx + p1.dx) / 2;
        linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
      }

      final areaPath = Path.from(linePath)
        ..lineTo(coords.last.dx, plotBottom)
        ..lineTo(coords.first.dx, plotBottom)
        ..close();

      canvas.save();
      canvas.clipRect(
        Rect.fromLTWH(plotLeft - 20, plotTop - 40, (plotW + 40) * drawProgress, plotH + 80),
      );
      canvas.drawPath(
        areaPath,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, plotTop),
            const Offset(0, plotBottom),
            [
              palette.accent.withValues(alpha: 0.40),
              palette.accent.withValues(alpha: 0.02),
            ],
          ),
      );
      canvas.drawPath(
        linePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7.0
          ..strokeCap = StrokeCap.round
          ..color = palette.accent,
      );
      canvas.restore();

      final peakIdx = data.peakTimelineIndex.clamp(0, coords.length - 1);
      final peakFraction = peakIdx / (coords.length - 1);
      if (drawProgress >= peakFraction) {
        final peakCoord = coords[peakIdx];
        final peakPop = _spring(_mapRange(t, 0.36, 0.56));
        canvas.drawCircle(
          peakCoord,
          (26 + beatPulse * 14) * peakPop,
          Paint()..color = palette.highlight.withValues(alpha: 0.30),
        );
        canvas.drawCircle(
          peakCoord,
          13 * peakPop,
          Paint()..color = palette.highlight,
        );
        canvas.drawCircle(
          peakCoord,
          6 * peakPop,
          Paint()..color = Colors.white,
        );
      }

      _drawText(
        canvas,
        points.first.label,
        offset: const Offset(plotLeft, 1020),
        maxWidth: 220,
        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600, color: palette.textSecondary),
      );
      _drawText(
        canvas,
        points.last.label,
        offset: const Offset(plotRight - 220, 1020),
        maxWidth: 220,
        align: TextAlign.right,
        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600, color: palette.textSecondary),
      );
    } else if (points.length == 1) {
      final barH = plotH * 0.72 * drawProgress;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(designWidth / 2 - 75, plotBottom - barH, 150, barH),
          const Radius.circular(22),
        ),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, plotTop),
            const Offset(0, plotBottom),
            [palette.accent, palette.accentAlt],
          ),
      );
      _drawText(
        canvas,
        '${points.first.label} • ${_formatInt(points.first.count)} msgs',
        offset: const Offset(plotLeft, 1020),
        maxWidth: plotW,
        align: TextAlign.center,
        style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: palette.accentText),
      );
    }

    final peakCardS = _spring(_mapRange(t, 0.36, 0.58));
    final dy = (1 - peakCardS) * 60;
    final peakRect = Rect.fromLTWH(68, 1170 + dy, designWidth - 136, 260);
    _drawGlassCard(
      canvas,
      palette,
      peakRect,
      radius: 34,
      opacity: peakCardS,
      accentBorder: palette.highlight.withValues(alpha: 0.5 * peakCardS),
      sheenProgress: _mapRange(t, 0.56, 0.80),
    );
    _drawIconLabel(
      canvas,
      icon: Icons.rocket_launch_rounded,
      iconColor: palette.highlight.withValues(alpha: peakCardS),
      text: 'DIA MAIS MOVIMENTADO',
      origin: Offset(104, 1212 + dy),
      maxWidth: designWidth - 208,
      iconSize: 32,
      style: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w800,
        color: palette.highlight.withValues(alpha: peakCardS),
        letterSpacing: 2.0,
      ),
    );
    _drawText(
      canvas,
      data.peakDayLabel,
      offset: Offset(104, 1258 + dy),
      maxWidth: designWidth - 208,
      style: TextStyle(
        fontSize: 64,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary.withValues(alpha: peakCardS),
      ),
    );
    _drawText(
      canvas,
      'Foram ${_formatInt(data.peakDayCount)} mensagens em um único dia!',
      offset: Offset(104, 1348 + dy),
      maxWidth: designWidth - 208,
      style: TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w600,
        color: palette.textSecondary.withValues(alpha: peakCardS),
      ),
    );
  }

  // ===========================================================================
  // 5. MAPA DE CALOR (NOVO STORY DEDICADO — DIA DA SEMANA × HORA DO DIA)
  // ===========================================================================

  static void _paintHeatmap(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    double t,
    double beatPulse,
  ) {
    _drawIconLabel(
      canvas,
      icon: Icons.grid_view_rounded,
      iconColor: palette.accentText,
      text: 'MAPA DE CALOR',
      origin: const Offset(68, 215),
      maxWidth: designWidth - 136,
      iconSize: 32,
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.4,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'Quando o grupo\nfica mais quente',
      bounds: const Rect.fromLTWH(68, 270, designWidth - 136, 170),
      reveal: _easeOutQuart(_mapRange(t, 0.06, 0.24)),
      style: TextStyle(
        fontSize: 68,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        height: 1.08,
      ),
    );

    const cardRect = Rect.fromLTWH(56, 480, designWidth - 112, 740);
    _drawGlassCard(canvas, palette, cardRect, radius: 34, opacity: 1.0);

    const dayLabels = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
    const gridLeft = 152.0;
    const gridRight = designWidth - 88.0;
    const gridTop = 580.0;
    const cellGap = 6.0;
    final cellW = (gridRight - gridLeft - cellGap * 23) / 24;
    const cellH = 74.0;
    const rowGap = 12.0;

    // Cabeçalho das horas (a cada 3h)
    for (var h = 0; h < 24; h += 3) {
      final x = gridLeft + h * (cellW + cellGap);
      _drawText(
        canvas,
        '${h}h',
        offset: Offset(x - 6, 534),
        maxWidth: 60,
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: palette.textSecondary,
        ),
      );
    }

    // Descobre a célula mais quente (dia + hora)
    var bestDay = 0;
    var bestHour = 0;
    var bestCount = 0;
    final maxVal = math.max(1, data.heatmapMaxValue);
    for (var d = 0; d < 7; d++) {
      for (var h = 0; h < 24; h++) {
        final v = data.weekdayHourHeatmap[d][h];
        if (v > bestCount) {
          bestCount = v;
          bestDay = d;
          bestHour = h;
        }
      }
    }

    for (var d = 0; d < 7; d++) {
      final y = gridTop + d * (cellH + rowGap);
      _drawText(
        canvas,
        dayLabels[d],
        offset: Offset(82, y + 22),
        maxWidth: 64,
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          color: palette.textSecondary,
        ),
      );

      for (var h = 0; h < 24; h++) {
        final colDelay = 0.10 + (h / 24.0) * 0.36;
        final cellReveal = _easeOutCubic(_mapRange(t, colDelay, colDelay + 0.14));
        if (cellReveal <= 0.001) continue;

        final count = data.weekdayHourHeatmap[d][h];
        final intensity = (count / maxVal).clamp(0.0, 1.0);
        final x = gridLeft + h * (cellW + cellGap);
        final rrect = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, cellW, cellH),
          const Radius.circular(7),
        );

        final isHottest = d == bestDay && h == bestHour && count > 0;
        final color = count == 0
            ? palette.textPrimary.withValues(alpha: 0.07 * cellReveal)
            : Color.lerp(
                palette.accent.withValues(alpha: 0.25),
                isHottest ? palette.highlight : palette.accent,
                intensity,
              )!
                .withValues(alpha: (0.25 + intensity * 0.75) * cellReveal);

        canvas.drawRRect(rrect, Paint()..color = color);

        if (isHottest && cellReveal > 0.7) {
          canvas.drawRRect(
            rrect,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3.0 + beatPulse * 1.5
              ..color = Colors.white,
          );
        }
      }
    }

    // Legenda de intensidade na base do card
    _drawText(
      canvas,
      'Menos atividade',
      offset: const Offset(152, 1170),
      maxWidth: 230,
      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: palette.textSecondary),
    );
    for (var i = 0; i < 5; i++) {
      final level = i / 4.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(385 + i * 38, 1170, 28, 28),
          const Radius.circular(6),
        ),
        Paint()
          ..color = i == 0
              ? palette.textPrimary.withValues(alpha: 0.08)
              : palette.accent.withValues(alpha: 0.25 + level * 0.75),
      );
    }
    _drawText(
      canvas,
      'Mais ($maxVal msgs)',
      offset: const Offset(590, 1170),
      maxWidth: 260,
      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: palette.textSecondary),
    );

    // Callout da célula mais quente
    final hotS = _spring(_mapRange(t, 0.45, 0.68));
    final dy = (1 - hotS) * 55;
    final hotCard = Rect.fromLTWH(68, 1275 + dy, designWidth - 136, 250);
    _drawGlassCard(
      canvas,
      palette,
      hotCard,
      radius: 34,
      opacity: hotS,
      accentBorder: palette.highlight.withValues(alpha: 0.50 * hotS),
      sheenProgress: _mapRange(t, 0.62, 0.86),
    );
    _drawIconLabel(
      canvas,
      icon: Icons.local_fire_department_rounded,
      iconColor: palette.highlight.withValues(alpha: hotS),
      text: 'ZONA MAIS QUENTE DA SEMANA',
      origin: Offset(104, 1318 + dy),
      maxWidth: designWidth - 208,
      iconSize: 32,
      style: TextStyle(
        fontSize: 27,
        fontWeight: FontWeight.w800,
        color: palette.highlight.withValues(alpha: hotS),
        letterSpacing: 1.8,
      ),
    );
    const fullDays = [
      'Segunda-feira',
      'Terça-feira',
      'Quarta-feira',
      'Quinta-feira',
      'Sexta-feira',
      'Sábado',
      'Domingo',
    ];
    _drawText(
      canvas,
      '${fullDays[bestDay]} às ${bestHour.toString().padLeft(2, '0')}h',
      offset: Offset(104, 1368 + dy),
      maxWidth: designWidth - 208,
      style: TextStyle(
        fontSize: 54,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary.withValues(alpha: hotS),
      ),
    );
    _drawText(
      canvas,
      '${_formatInt(bestCount)} mensagens concentradas nesse horário!',
      offset: Offset(104, 1450 + dy),
      maxWidth: designWidth - 208,
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w600,
        color: palette.textSecondary.withValues(alpha: hotS),
      ),
    );
  }

  // ===========================================================================
  // 6. HÁBITOS, CRONOTIPO & HORÁRIO DE PICO
  // ===========================================================================

  static void _paintHabits(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    double t,
    double beatPulse,
  ) {
    _drawMaskedTextReveal(
      canvas,
      'HÁBITOS DO GRUPO',
      bounds: const Rect.fromLTWH(68, 220, designWidth - 136, 46),
      reveal: _easeOutQuart(_mapRange(t, 0.03, 0.18)),
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.6,
      ),
    );

    final chronoS = _spring(_mapRange(t, 0.06, 0.25));
    final chronoRect = Rect.fromLTWH(68, 290, designWidth - 136, 230);
    _drawGlassCard(
      canvas,
      palette,
      chronoRect,
      radius: 34,
      opacity: chronoS,
      accentBorder: palette.highlight.withValues(alpha: 0.45 * chronoS),
      sheenProgress: _mapRange(t, 0.30, 0.56),
    );

    const chronoCenter = Offset(152, 405);
    canvas.drawCircle(
      chronoCenter,
      54,
      Paint()..color = palette.highlight.withValues(alpha: 0.18 * chronoS),
    );
    _drawIconCentered(
      canvas,
      data.groupChronotypeIcon,
      center: chronoCenter,
      size: 56,
      color: palette.highlight.withValues(alpha: chronoS),
    );

    _drawText(
      canvas,
      data.groupChronotypeTitle,
      offset: const Offset(232, 336),
      maxWidth: designWidth - 324,
      maxLines: 2,
      style: TextStyle(
        fontSize: 48,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary.withValues(alpha: chronoS),
        height: 1.1,
      ),
    );
    _drawText(
      canvas,
      data.groupChronotypeSubtitle,
      offset: const Offset(232, 446),
      maxWidth: designWidth - 324,
      style: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w600,
        color: palette.accentText.withValues(alpha: chronoS),
      ),
    );

    const chartCard = Rect.fromLTWH(68, 565, designWidth - 136, 515);
    _drawGlassCard(canvas, palette, chartCard, radius: 34, opacity: 1.0);

    _drawText(
      canvas,
      'ATIVIDADE POR HORA (0h – 23h)',
      offset: const Offset(104, 605),
      maxWidth: designWidth - 208,
      style: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        color: palette.textSecondary,
        letterSpacing: 1.8,
      ),
    );

    final hourly = data.hourlyActivity;
    final maxH = math.max(1, hourly.reduce(math.max)).toDouble();
    const innerLeft = 102.0;
    const innerRight = designWidth - 102.0;
    const totalW = innerRight - innerLeft;
    const barGap = 10.0;
    final barW = (totalW - barGap * 23) / 24;
    const chartBottom = 985.0;
    const maxBarH = 295.0;

    for (var h = 0; h < 24; h++) {
      final delay = 0.12 + (h / 24.0) * 0.24;
      final grow = _spring(_mapRange(t, delay, delay + 0.18));
      final isPeak = h == data.peakHour;
      final heightPulse = isPeak ? (1.0 + beatPulse * 0.05) : 1.0;
      final barH = math.max(10.0, (hourly[h] / maxH) * maxBarH * grow * heightPulse);
      final x = innerLeft + h * (barW + barGap);

      final rrect = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, chartBottom - barH, barW, barH),
        topLeft: const Radius.circular(10),
        topRight: const Radius.circular(10),
        bottomLeft: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      );

      if (isPeak) {
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = palette.highlight.withValues(alpha: 0.45)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
        );
        canvas.drawRRect(
          rrect,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(x, chartBottom - barH),
              Offset(x, chartBottom),
              [palette.highlight, palette.accent],
            ),
        );
      } else {
        canvas.drawRRect(
          rrect,
          Paint()..color = palette.textPrimary.withValues(alpha: 0.28),
        );
      }
    }

    const hourMarks = ['00h', '06h', '12h', '18h', '23h'];
    for (var i = 0; i < hourMarks.length; i++) {
      final x = innerLeft + (totalW - 60) * (i / 4);
      _drawText(
        canvas,
        hourMarks[i],
        offset: Offset(x, 1008),
        maxWidth: 66,
        style: TextStyle(fontSize: 25, fontWeight: FontWeight.w600, color: palette.textSecondary),
      );
    }

    final bottomS = _spring(_mapRange(t, 0.38, 0.60));
    final dy = (1 - bottomS) * 50;
    const halfGap = 24.0;
    final halfW = (designWidth - 136 - halfGap) / 2;

    final leftCard = Rect.fromLTWH(68, 1140 + dy, halfW, 270);
    final rightCard = Rect.fromLTWH(68 + halfW + halfGap, 1140 + dy, halfW, 270);

    _drawGlassCard(canvas, palette, leftCard, radius: 32, opacity: bottomS);
    _drawGlassCard(canvas, palette, rightCard, radius: 32, opacity: bottomS);

    _drawIconLabel(
      canvas,
      icon: Icons.schedule_rounded,
      iconColor: palette.highlight.withValues(alpha: bottomS),
      text: 'HORÁRIO DE PICO',
      origin: Offset(96, 1182 + dy),
      maxWidth: halfW - 56,
      iconSize: 28,
      style: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w800,
        color: palette.highlight.withValues(alpha: bottomS),
        letterSpacing: 1.4,
      ),
    );
    _drawText(
      canvas,
      '${data.peakHour.toString().padLeft(2, '0')}h',
      offset: Offset(96, 1230 + dy),
      maxWidth: halfW - 56,
      style: TextStyle(
        fontSize: 82,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary.withValues(alpha: bottomS),
      ),
    );
    _drawText(
      canvas,
      '${_formatInt(data.peakHourCount)} msgs nessa hora',
      offset: Offset(96, 1340 + dy),
      maxWidth: halfW - 56,
      style: TextStyle(fontSize: 25, color: palette.textSecondary.withValues(alpha: bottomS)),
    );

    _drawIconLabel(
      canvas,
      icon: Icons.event_rounded,
      iconColor: palette.accentAlt.withValues(alpha: bottomS),
      text: 'DIA FAVORITO',
      origin: Offset(96 + halfW + halfGap, 1182 + dy),
      maxWidth: halfW - 56,
      iconSize: 28,
      style: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w800,
        color: palette.accentAlt.withValues(alpha: bottomS),
        letterSpacing: 1.4,
      ),
    );
    _drawText(
      canvas,
      data.peakWeekdayName.split('-').first,
      offset: Offset(96 + halfW + halfGap, 1244 + dy),
      maxWidth: halfW - 56,
      maxLines: 1,
      style: TextStyle(
        fontSize: 56,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary.withValues(alpha: bottomS),
      ),
    );
    _drawText(
      canvas,
      'Dia mais agitado da semana',
      offset: Offset(96 + halfW + halfGap, 1340 + dy),
      maxWidth: halfW - 56,
      style: TextStyle(fontSize: 25, color: palette.textSecondary.withValues(alpha: bottomS)),
    );
  }

  // ===========================================================================
  // 7. A MAIOR MENSAGEM (NOVO STORY DEDICADO COM QUEBRA DE LINHA!)
  // ===========================================================================

  static void _paintLongestMessage(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    double t,
  ) {
    _drawIconLabel(
      canvas,
      icon: Icons.article_rounded,
      iconColor: palette.accentText,
      text: 'TEXTÃO DO ANO',
      origin: const Offset(68, 210),
      maxWidth: designWidth - 136,
      iconSize: 32,
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.4,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'A maior mensagem\nenviada no grupo',
      bounds: const Rect.fromLTWH(68, 265, designWidth - 136, 170),
      reveal: _easeOutQuart(_mapRange(t, 0.06, 0.24)),
      style: TextStyle(
        fontSize: 66,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        height: 1.08,
      ),
    );

    // Card do autor & estatísticas do textão
    final metaS = _spring(_mapRange(t, 0.12, 0.32));
    const metaRect = Rect.fromLTWH(68, 465, designWidth - 136, 150);
    _drawGlassCard(
      canvas,
      palette,
      metaRect,
      radius: 30,
      opacity: metaS,
      accentBorder: palette.highlight.withValues(alpha: 0.50 * metaS),
    );
    _drawText(
      canvas,
      data.longestMessageSender ?? 'Participante',
      offset: const Offset(104, 496),
      maxWidth: 520,
      maxLines: 1,
      style: TextStyle(
        fontSize: 42,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary.withValues(alpha: metaS),
      ),
    );
    _drawText(
      canvas,
      '${_formatInt(data.longestMessageLength)} caracteres • '
      '${_formatInt(data.longestMessageWords)} palavras'
      '${data.longestMessageDateLabel != null ? ' • ${data.longestMessageDateLabel}' : ''}',
      offset: const Offset(104, 554),
      maxWidth: designWidth - 208,
      maxLines: 1,
      style: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        color: palette.highlight.withValues(alpha: metaS),
      ),
    );

    // Card alto exibindo a mensagem real com quebra de linha até onde couber na tela!
    final bodyS = _spring(_mapRange(t, 0.20, 0.44));
    final dy = (1 - bodyS) * 55;
    final bodyRect = Rect.fromLTWH(68, 650 + dy, designWidth - 136, 1070);
    _drawGlassCard(
      canvas,
      palette,
      bodyRect,
      radius: 34,
      opacity: bodyS,
      sheenProgress: _mapRange(t, 0.48, 0.74),
    );

    final rawText = (data.longestMessageText ?? '').trim();
    // Ajusta o tamanho da fonte de forma inteligente conforme o tamanho da mensagem para máxima leitura
    final fontSize = rawText.length > 900
        ? 27.0
        : rawText.length > 450
            ? 32.0
            : 38.0;
    final lineHeight = fontSize * 1.42;
    const innerPad = 42.0;
    const usableHeight = 1070.0 - innerPad * 2 - 44;
    final maxLines = (usableHeight / lineHeight).floor().clamp(4, 24);

    _drawIconCentered(
      canvas,
      Icons.format_quote_rounded,
      center: Offset(126, 702 + dy),
      size: 46,
      color: palette.accent.withValues(alpha: 0.75 * bodyS),
    );

    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(
        bodyRect.left + innerPad,
        bodyRect.top + 86,
        bodyRect.width - innerPad * 2,
        usableHeight,
      ),
    );
    _drawText(
      canvas,
      rawText,
      offset: Offset(bodyRect.left + innerPad, bodyRect.top + 88),
      maxWidth: bodyRect.width - innerPad * 2,
      maxLines: maxLines,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w500,
        color: palette.textPrimary.withValues(alpha: 0.92 * bodyS),
        height: 1.42,
      ),
    );
    canvas.restore();
  }

  // ===========================================================================
  // 8. PRÊMIOS & PERSONALIDADES
  // ===========================================================================

  static void _paintAwards(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    double t,
  ) {
    _drawMaskedTextReveal(
      canvas,
      'TROFÉUS DO GRUPO',
      bounds: const Rect.fromLTWH(68, 220, designWidth - 136, 46),
      reveal: _easeOutQuart(_mapRange(t, 0.03, 0.18)),
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.6,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'Destaques &\nPersonalidades',
      bounds: const Rect.fromLTWH(68, 276, designWidth - 136, 170),
      reveal: _easeOutQuart(_mapRange(t, 0.06, 0.24)),
      style: TextStyle(
        fontSize: 72,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        height: 1.08,
      ),
    );

    final awards = data.awards;
    for (var i = 0; i < awards.length; i++) {
      final award = awards[i];
      final s = _spring(_mapRange(t, 0.12 + i * 0.08, 0.34 + i * 0.08));
      final dy = (1 - s) * 65;
      final y = 500.0 + i * 265 + dy;
      final rect = Rect.fromLTWH(68, y, designWidth - 136, 232);

      _drawGlassCard(
        canvas,
        palette,
        rect,
        radius: 32,
        opacity: s,
        accentBorder: award.accentColor.withValues(alpha: 0.45 * s),
        sheenProgress: _mapRange(t, 0.46 + i * 0.06, 0.70 + i * 0.06),
      );

      canvas.save();
      canvas.translate(154, y + 116);
      canvas.rotate((1 - s) * -0.30);
      canvas.scale(s);
      canvas.drawCircle(
        Offset.zero,
        56,
        Paint()..color = award.accentColor.withValues(alpha: 0.20),
      );
      _drawIconCentered(
        canvas,
        award.icon,
        center: Offset.zero,
        size: 56,
        color: award.accentColor,
      );
      canvas.restore();

      _drawText(
        canvas,
        award.title.toUpperCase(),
        offset: Offset(240, y + 36),
        maxWidth: designWidth - 335,
        maxLines: 1,
        style: TextStyle(
          fontSize: 25,
          fontWeight: FontWeight.w800,
          color: award.accentColor.withValues(alpha: s),
          letterSpacing: 1.5,
        ),
      );
      _drawText(
        canvas,
        award.winner,
        offset: Offset(240, y + 76),
        maxWidth: designWidth - 335,
        maxLines: 1,
        style: TextStyle(
          fontSize: 48,
          fontWeight: FontWeight.w900,
          color: palette.textPrimary.withValues(alpha: s),
        ),
      );
      _drawText(
        canvas,
        award.detail,
        offset: Offset(240, y + 146),
        maxWidth: designWidth - 335,
        maxLines: 2,
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w500,
          color: palette.textSecondary.withValues(alpha: s),
        ),
      );
    }
  }

  // ===========================================================================
  // 9. RANKING DE TEMPO MÉDIO DE RESPOSTA (ATÉ 10 USUÁRIOS NA TELA!)
  // ===========================================================================

  static void _paintReplyTimeRanking(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    double t,
  ) {
    _drawIconLabel(
      canvas,
      icon: Icons.speed_rounded,
      iconColor: palette.accentText,
      text: 'TEMPO MÉDIO DE RESPOSTA',
      origin: const Offset(68, 200),
      maxWidth: designWidth - 136,
      iconSize: 32,
      style: TextStyle(
        fontSize: 29,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.2,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'Quem responde\nmais rápido?',
      bounds: const Rect.fromLTWH(68, 255, designWidth - 136, 165),
      reveal: _easeOutQuart(_mapRange(t, 0.05, 0.22)),
      style: TextStyle(
        fontSize: 66,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        height: 1.08,
      ),
    );

    final items = data.replyRanking;
    if (items.isEmpty) return;

    final maxMinutes = math.max(0.5, items.last.avgMinutes);
    // Comporta confortavelmente até 10 usuários (cada linha = 122px -> 1220px total de y=450..1670)
    const startY = 452.0;
    const rowStep = 124.0;
    const rowH = 108.0;

    for (var i = 0; i < items.length && i < 10; i++) {
      final entry = items[i];
      final s = _spring(_mapRange(t, 0.08 + i * 0.04, 0.26 + i * 0.04));
      final barGrow = _easeOutQuart(_mapRange(t, 0.12 + i * 0.04, 0.36 + i * 0.04));
      final y = startY + i * rowStep;

      _drawGlassCard(
        canvas,
        palette,
        Rect.fromLTWH(68, y, designWidth - 136, rowH),
        radius: 22,
        opacity: s,
        accentBorder: i == 0 ? palette.accent.withValues(alpha: 0.55 * s) : null,
      );

      // Posição + Nome
      if (i == 0) {
        _drawIconCentered(
          canvas,
          Icons.bolt_rounded,
          center: Offset(108, y + 36),
          size: 32,
          color: palette.highlight.withValues(alpha: s),
        );
        _drawText(
          canvas,
          entry.name,
          offset: Offset(132, y + 18),
          maxWidth: 480,
          maxLines: 1,
          style: TextStyle(
            fontSize: 31,
            fontWeight: FontWeight.w900,
            color: palette.textPrimary.withValues(alpha: s),
          ),
        );
      } else {
        _drawText(
          canvas,
          '${i + 1}. ${entry.name}',
          offset: Offset(94, y + 18),
          maxWidth: 520,
          maxLines: 1,
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: palette.textPrimary.withValues(alpha: s),
          ),
        );
      }

      // Tempo formatado à direita
      _drawText(
        canvas,
        _formatDurationMinutes(entry.avgMinutes),
        offset: Offset(designWidth - 360, y + 20),
        maxWidth: 264,
        align: TextAlign.right,
        style: TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w900,
          color: (i == 0 ? palette.accentText : entry.color).withValues(alpha: s),
        ),
      );

      // Barra proporcional ao tempo de resposta (menor = mais rápido)
      const trackLeft = 94.0;
      final trackW = designWidth - 188;
      final trackY = y + 68;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(trackLeft, trackY, trackW, 20),
          const Radius.circular(99),
        ),
        Paint()..color = palette.textPrimary.withValues(alpha: 0.10 * s),
      );
      final frac = (entry.avgMinutes / maxMinutes).clamp(0.06, 1.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(trackLeft, trackY, trackW * frac * barGrow, 20),
          const Radius.circular(99),
        ),
        Paint()..color = entry.color.withValues(alpha: 0.9 * s),
      );
    }
  }

  // ===========================================================================
  // 10. TOP 5 DUPLAS INSEPARÁVEIS — REVELAÇÃO DRAMÁTICA 5º -> 1º (5s CADA!)
  // ===========================================================================

  static void _paintTopPairsReveal(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    WrappedSlideSpec spec,
    double t,
    double beatPulse,
  ) {
    final pairs = data.topPairs;
    if (pairs.isEmpty) return;

    final localSeconds = t * spec.durationSeconds;
    const secPerReveal = 5.0;
    final count = pairs.length; // até 5 (índice 0 = 1º lugar, índice count-1 = último lugar)

    _drawIconLabel(
      canvas,
      icon: Icons.handshake_rounded,
      iconColor: palette.accentText,
      text: 'TOP $count DUPLAS INSEPARÁVEIS',
      origin: const Offset(68, 210),
      maxWidth: designWidth - 136,
      iconSize: 32,
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.2,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'Quem mais conversa\nentre si no grupo',
      bounds: const Rect.fromLTWH(68, 265, designWidth - 136, 168),
      reveal: _easeOutQuart(_mapRange(localSeconds, 0.2, 1.2)),
      style: TextStyle(
        fontSize: 66,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        height: 1.08,
      ),
    );

    final maxInteractions = math.max(1, pairs.first.interactions).toDouble();

    // Ordem de revelação: 5º lugar (step 0: 0..5s), 4º (step 1: 5..10s), ..., 1º lugar (últimos 5s!)
    for (var rankIdx = 0; rankIdx < count; rankIdx++) {
      final pair = pairs[rankIdx]; // 0 = #1, 4 = #5
      final revealStep = (count - 1) - rankIdx; // #5 -> step 0, #1 -> step count-1
      final revealStartSec = revealStep * secPerReveal + 0.35;
      final stepElapsed = localSeconds - revealStartSec;

      if (stepElapsed < 0) continue;

      final enter = _spring((stepElapsed / 0.85).clamp(0.0, 1.0));
      final barGrow = _easeOutQuart((stepElapsed / 1.4).clamp(0.0, 1.0));
      final isCurrentlyRevealing =
          localSeconds >= revealStep * secPerReveal &&
          localSeconds < (revealStep + 1) * secPerReveal;
      final isFirstPlace = rankIdx == 0;

      // Posição vertical fixa no ranking (#1 no topo, #5 embaixo)
      final y = 490.0 + rankIdx * 238;
      final dx = (1 - enter) * (isFirstPlace ? 0.0 : 90.0);
      final scale = isFirstPlace
          ? (0.85 + 0.15 * enter) * (1.0 + (isCurrentlyRevealing ? beatPulse * 0.025 : 0.0))
          : 1.0;

      canvas.save();
      canvas.translate(designWidth / 2 + dx, y + 104);
      canvas.scale(scale);
      canvas.translate(-designWidth / 2, -(y + 104));

      final cardRect = Rect.fromLTWH(68, y, designWidth - 136, 208);
      final accent = isFirstPlace
          ? palette.highlight
          : (isCurrentlyRevealing ? palette.accent : palette.accentAlt);

      _drawGlassCard(
        canvas,
        palette,
        cardRect,
        radius: 30,
        opacity: enter,
        accentBorder: (isFirstPlace || isCurrentlyRevealing)
            ? accent.withValues(alpha: 0.72 * enter)
            : null,
        sheenProgress: _mapRange(stepElapsed, 0.4, 1.8),
      );

      // Badge da posição (#1 com troféu, #2..#5 com número)
      final badgeCenter = Offset(132, y + 72);
      canvas.drawCircle(
        badgeCenter,
        36,
        Paint()..color = accent.withValues(alpha: (isFirstPlace ? 0.28 : 0.18) * enter),
      );
      if (isFirstPlace) {
        _drawIconCentered(
          canvas,
          Icons.emoji_events_rounded,
          center: badgeCenter,
          size: 40,
          color: palette.highlight.withValues(alpha: enter),
        );
      } else {
        _drawText(
          canvas,
          '${rankIdx + 1}º',
          offset: Offset(badgeCenter.dx - 34, badgeCenter.dy - 21),
          maxWidth: 68,
          align: TextAlign.center,
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            color: accent.withValues(alpha: enter),
          ),
        );
      }

      // Nomes da dupla
      _drawText(
        canvas,
        '${pair.userA}  ↔  ${pair.userB}',
        offset: Offset(190, y + 34),
        maxWidth: designWidth - 285,
        maxLines: 1,
        style: TextStyle(
          fontSize: isFirstPlace ? 44 : 38,
          fontWeight: FontWeight.w900,
          color: palette.textPrimary.withValues(alpha: enter),
        ),
      );

      _drawText(
        canvas,
        '${_formatInt((pair.interactions * barGrow).round())} interações diretas '
        '(${pair.aToB} / ${pair.bToA})',
        offset: Offset(190, y + 92),
        maxWidth: designWidth - 285,
        maxLines: 1,
        style: TextStyle(
          fontSize: 27,
          fontWeight: FontWeight.w600,
          color: palette.textSecondary.withValues(alpha: enter),
        ),
      );

      // Barra de intensidade
      const trackLeft = 104.0;
      final trackW = designWidth - 208;
      final trackY = y + 150;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(trackLeft, trackY, trackW, 26),
          const Radius.circular(99),
        ),
        Paint()..color = palette.textPrimary.withValues(alpha: 0.10 * enter),
      );
      final barW = trackW * (pair.interactions / maxInteractions) * barGrow;
      if (barW > 4) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(trackLeft, trackY, barW, 26),
            const Radius.circular(99),
          ),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(trackLeft, trackY),
              Offset(trackLeft + barW, trackY),
              [accent.withValues(alpha: 0.78 * enter), accent.withValues(alpha: enter)],
            ),
        );
      }

      canvas.restore();
    }
  }

  // ===========================================================================
  // 11. RANKING DE RISÔMETROS (STORY DEDICADO!)
  // ===========================================================================

  static void _paintLaughRanking(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    double t,
    double beatPulse,
  ) {
    _drawIconLabel(
      canvas,
      icon: Icons.sentiment_very_satisfied_rounded,
      iconColor: palette.highlight,
      text: 'RISÔMETRO DO GRUPO',
      origin: const Offset(68, 210),
      maxWidth: designWidth - 136,
      iconSize: 34,
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: palette.highlight,
        letterSpacing: 2.2,
      ),
    );

    final countEased = _easeOutExpo(_mapRange(t, 0.05, 0.42));
    _drawText(
      canvas,
      '${_formatInt((data.totalLaughs * countEased).round())} risadas',
      offset: const Offset(68, 265),
      maxWidth: designWidth - 136,
      style: TextStyle(
        fontSize: 82 * (1.0 + beatPulse * 0.012),
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
      ),
    );
    if (data.mostLaughsDayLabel != null) {
      _drawText(
        canvas,
        'Dia mais engraçado: ${data.mostLaughsDayLabel} (${data.mostLaughsDayCount} risadas)',
        offset: const Offset(68, 372),
        maxWidth: designWidth - 136,
        style: TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w600,
          color: palette.textSecondary,
        ),
      );
    }

    final items = data.laughRanking;
    if (items.isEmpty) return;
    final maxVal = math.max(1, items.first.value).toDouble();

    for (var i = 0; i < items.length && i < 7; i++) {
      final entry = items[i];
      final s = _spring(_mapRange(t, 0.12 + i * 0.05, 0.34 + i * 0.05));
      final barGrow = _easeOutQuart(_mapRange(t, 0.16 + i * 0.05, 0.44 + i * 0.05));
      final y = 460.0 + i * 172;

      _drawGlassCard(
        canvas,
        palette,
        Rect.fromLTWH(68, y, designWidth - 136, 148),
        radius: 26,
        opacity: s,
        accentBorder: i == 0 ? palette.highlight.withValues(alpha: 0.55 * s) : null,
      );

      _drawText(
        canvas,
        '${i + 1}. ${entry.name}',
        offset: Offset(98, y + 24),
        maxWidth: 500,
        maxLines: 1,
        style: TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.w800,
          color: palette.textPrimary.withValues(alpha: s),
        ),
      );
      _drawText(
        canvas,
        '${_formatInt((entry.value * barGrow).round())} risadas',
        offset: Offset(designWidth - 420, y + 28),
        maxWidth: 322,
        align: TextAlign.right,
        style: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w900,
          color: palette.highlight.withValues(alpha: s),
        ),
      );

      const trackLeft = 98.0;
      final trackW = designWidth - 196;
      final trackY = y + 88;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(trackLeft, trackY, trackW, 28),
          const Radius.circular(99),
        ),
        Paint()..color = palette.textPrimary.withValues(alpha: 0.10 * s),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(trackLeft, trackY, trackW * (entry.value / maxVal) * barGrow, 28),
          const Radius.circular(99),
        ),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(trackLeft, trackY),
            Offset(trackLeft + trackW, trackY),
            [palette.highlight.withValues(alpha: 0.85 * s), palette.accent.withValues(alpha: s)],
          ),
      );
    }
  }

  // ===========================================================================
  // 12. RANKING DE MONÓLOGOS (STORY DEDICADO!)
  // ===========================================================================

  static void _paintMonologueRanking(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    double t,
  ) {
    _drawIconLabel(
      canvas,
      icon: Icons.record_voice_over_rounded,
      iconColor: palette.accentText,
      text: 'DETECTOR DE MONÓLOGOS',
      origin: const Offset(68, 210),
      maxWidth: designWidth - 136,
      iconSize: 34,
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.2,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'Quem manda mais\nmsgs seguidas no vácuo',
      bounds: const Rect.fromLTWH(68, 265, designWidth - 136, 170),
      reveal: _easeOutQuart(_mapRange(t, 0.05, 0.22)),
      style: TextStyle(
        fontSize: 64,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        height: 1.08,
      ),
    );

    final items = data.monologueRanking;
    if (items.isEmpty) return;
    final maxVal = math.max(1, items.first.value).toDouble();

    for (var i = 0; i < items.length && i < 7; i++) {
      final entry = items[i];
      final s = _spring(_mapRange(t, 0.12 + i * 0.05, 0.34 + i * 0.05));
      final barGrow = _easeOutQuart(_mapRange(t, 0.16 + i * 0.05, 0.44 + i * 0.05));
      final y = 472.0 + i * 172;

      _drawGlassCard(
        canvas,
        palette,
        Rect.fromLTWH(68, y, designWidth - 136, 148),
        radius: 26,
        opacity: s,
        accentBorder: i == 0 ? palette.accentAlt.withValues(alpha: 0.55 * s) : null,
      );

      _drawText(
        canvas,
        '${i + 1}. ${entry.name}',
        offset: Offset(98, y + 24),
        maxWidth: 480,
        maxLines: 1,
        style: TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.w800,
          color: palette.textPrimary.withValues(alpha: s),
        ),
      );
      _drawText(
        canvas,
        '${entry.value} seguidas'
        '${entry.secondaryValue > 0 ? ' (${entry.secondaryValue}x 4+)' : ''}',
        offset: Offset(designWidth - 460, y + 28),
        maxWidth: 362,
        align: TextAlign.right,
        style: TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w900,
          color: entry.color.withValues(alpha: s),
        ),
      );

      const trackLeft = 98.0;
      final trackW = designWidth - 196;
      final trackY = y + 88;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(trackLeft, trackY, trackW, 28),
          const Radius.circular(99),
        ),
        Paint()..color = palette.textPrimary.withValues(alpha: 0.10 * s),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(trackLeft, trackY, trackW * (entry.value / maxVal) * barGrow, 28),
          const Radius.circular(99),
        ),
        Paint()..color = entry.color.withValues(alpha: 0.92 * s),
      );
    }
  }

  // ===========================================================================
  // 13. VOCABULÁRIO ÚNICO (ATÉ 5 TERMOS EXCLUSIVOS POR USUÁRIO — SEM #!)
  // ===========================================================================

  static void _paintUniqueVocabulary(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    WrappedSlideSpec spec,
    double t,
  ) {
    final pageSuffix =
        spec.totalPages > 1 ? ' (${spec.pageIndex + 1}/${spec.totalPages})' : '';
    _drawIconLabel(
      canvas,
      icon: Icons.fingerprint_rounded,
      iconColor: palette.accentText,
      text: 'VOCABULÁRIO ÚNICO$pageSuffix',
      origin: const Offset(68, 210),
      maxWidth: designWidth - 136,
      iconSize: 34,
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.2,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'Termos que só cada\npessoa usa no grupo',
      bounds: const Rect.fromLTWH(68, 265, designWidth - 136, 168),
      reveal: _easeOutQuart(_mapRange(t, 0.05, 0.22)),
      style: TextStyle(
        fontSize: 64,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        height: 1.08,
      ),
    );

    final start = spec.pageIndex * WrappedStoryData.usersPerPaginatedSlide;
    final pageUsers = data.uniqueVocabUsers
        .skip(start)
        .take(WrappedStoryData.usersPerPaginatedSlide)
        .toList();

    const cardGap = 26.0;
    const cardH = 380.0;

    for (var i = 0; i < pageUsers.length; i++) {
      final user = pageUsers[i];
      final s = _spring(_mapRange(t, 0.12 + i * 0.10, 0.36 + i * 0.10));
      final dy = (1 - s) * 60;
      final y = 472.0 + i * (cardH + cardGap) + dy;

      _drawGlassCard(
        canvas,
        palette,
        Rect.fromLTWH(68, y, designWidth - 136, cardH),
        radius: 30,
        opacity: s,
        accentBorder: user.color.withValues(alpha: 0.45 * s),
        sheenProgress: _mapRange(t, 0.46 + i * 0.08, 0.72 + i * 0.08),
      );

      canvas.drawCircle(
        Offset(112, y + 48),
        12,
        Paint()..color = user.color.withValues(alpha: s),
      );
      _drawText(
        canvas,
        user.participant,
        offset: Offset(138, y + 26),
        maxWidth: designWidth - 240,
        maxLines: 1,
        style: TextStyle(
          fontSize: 38,
          fontWeight: FontWeight.w900,
          color: palette.textPrimary.withValues(alpha: s),
        ),
      );

      // Até 5 termos exclusivos em pills limpas (sem #!)
      var cursorX = 100.0;
      var cursorY = y + 104;
      for (var w = 0; w < user.items.length && w < 5; w++) {
        final item = user.items[w];
        final pillS = _spring(
          _mapRange(t, 0.20 + i * 0.08 + w * 0.04, 0.38 + i * 0.08 + w * 0.04),
        );
        final label = '${item.label} (${item.count}x)';
        final tp = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              fontSize: 31,
              fontWeight: FontWeight.w800,
              color: w == 0 ? palette.onAccentColor : palette.textPrimary,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        final pillW = math.min(designWidth - 200, tp.width + 54);
        const pillH = 68.0;
        if (cursorX + pillW > designWidth - 96) {
          cursorX = 100.0;
          cursorY += pillH + 16;
          if (cursorY + pillH > y + cardH - 18) break;
        }

        canvas.save();
        canvas.translate(cursorX + pillW / 2, cursorY + pillH / 2);
        canvas.scale(pillS);
        final rrect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: pillW, height: pillH),
          const Radius.circular(999),
        );
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = w == 0
                ? user.color.withValues(alpha: pillS)
                : palette.textPrimary.withValues(alpha: 0.12 * pillS),
        );
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();

        cursorX += pillW + 14;
      }
    }
  }

  // ===========================================================================
  // 14. TOP 5 FALAS MAIS FREQUENTES (PARA TODOS OS USUÁRIOS, PAGINADO!)
  // ===========================================================================

  static void _paintTopPhrasesPerUser(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    WrappedSlideSpec spec,
    double t,
  ) {
    final pageSuffix =
        spec.totalPages > 1 ? ' (${spec.pageIndex + 1}/${spec.totalPages})' : '';
    _drawIconLabel(
      canvas,
      icon: Icons.format_quote_rounded,
      iconColor: palette.accentText,
      text: 'TOP 5 FALAS POR USUÁRIO$pageSuffix',
      origin: const Offset(68, 210),
      maxWidth: designWidth - 136,
      iconSize: 34,
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.2,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'Falas mais frequentes\nde cada pessoa',
      bounds: const Rect.fromLTWH(68, 265, designWidth - 136, 168),
      reveal: _easeOutQuart(_mapRange(t, 0.05, 0.22)),
      style: TextStyle(
        fontSize: 64,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        height: 1.08,
      ),
    );

    final start = spec.pageIndex * WrappedStoryData.usersPerPaginatedSlide;
    final users = data.allUsersTopPhrases
        .skip(start)
        .take(WrappedStoryData.usersPerPaginatedSlide)
        .toList();

    const cardGap = 24.0;
    const cardH = 385.0;

    for (var i = 0; i < users.length; i++) {
      final user = users[i];
      final s = _spring(_mapRange(t, 0.12 + i * 0.10, 0.36 + i * 0.10));
      final dy = (1 - s) * 60;
      final y = 468.0 + i * (cardH + cardGap) + dy;

      _drawGlassCard(
        canvas,
        palette,
        Rect.fromLTWH(68, y, designWidth - 136, cardH),
        radius: 30,
        opacity: s,
        accentBorder: user.color.withValues(alpha: 0.45 * s),
        sheenProgress: _mapRange(t, 0.46 + i * 0.08, 0.72 + i * 0.08),
      );

      canvas.drawCircle(
        Offset(112, y + 46),
        12,
        Paint()..color = user.color.withValues(alpha: s),
      );
      _drawText(
        canvas,
        user.participant,
        offset: Offset(138, y + 24),
        maxWidth: designWidth - 240,
        maxLines: 1,
        style: TextStyle(
          fontSize: 38,
          fontWeight: FontWeight.w900,
          color: palette.textPrimary.withValues(alpha: s),
        ),
      );

      for (var pIdx = 0; pIdx < user.items.length && pIdx < 5; pIdx++) {
        final phrase = user.items[pIdx];
        final rowY = y + 86 + pIdx * 56;
        final rowS = _easeOutCubic(
          _mapRange(t, 0.18 + i * 0.08 + pIdx * 0.03, 0.36 + i * 0.08 + pIdx * 0.03),
        );

        _drawText(
          canvas,
          '${pIdx + 1}.',
          offset: Offset(102, rowY),
          maxWidth: 44,
          style: TextStyle(
            fontSize: 27,
            fontWeight: FontWeight.w800,
            color: user.color.withValues(alpha: rowS * s),
          ),
        );
        _drawText(
          canvas,
          '"${phrase.label}"',
          offset: Offset(146, rowY),
          maxWidth: designWidth - 360,
          maxLines: 1,
          style: TextStyle(
            fontSize: 28,
            fontWeight: pIdx == 0 ? FontWeight.w800 : FontWeight.w600,
            color: palette.textPrimary.withValues(
              alpha: (pIdx == 0 ? 1.0 : 0.86) * rowS * s,
            ),
          ),
        );
        _drawText(
          canvas,
          '${phrase.count}x',
          offset: Offset(designWidth - 200, rowY + 2),
          maxWidth: 100,
          align: TextAlign.right,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: user.color.withValues(alpha: rowS * s),
          ),
        );
      }
    }
  }

  // ===========================================================================
  // 15. EMOJIS (REAIS), PALAVRAS (SEM #) & CARTÃO RESUMO FINAL (🔥 NA OFENSIVA)
  // ===========================================================================

  static void _paintVocabSummary(
    Canvas canvas,
    WrappedStoryData data,
    _SlidePalette palette,
    double t,
    double beatPulse,
  ) {
    _drawMaskedTextReveal(
      canvas,
      'A CARA DO GRUPO',
      bounds: const Rect.fromLTWH(68, 215, designWidth - 136, 46),
      reveal: _easeOutQuart(_mapRange(t, 0.03, 0.18)),
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: palette.accentText,
        letterSpacing: 2.6,
      ),
    );
    _drawMaskedTextReveal(
      canvas,
      'Emojis & Palavras\nque marcaram',
      bounds: const Rect.fromLTWH(68, 270, designWidth - 136, 170),
      reveal: _easeOutQuart(_mapRange(t, 0.06, 0.24)),
      style: TextStyle(
        fontSize: 70,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary,
        height: 1.08,
      ),
    );

    var nextY = 490.0;
    if (data.topEmojis.isNotEmpty) {
      const gap = 16.0;
      final count = data.topEmojis.length;
      final cardW = (designWidth - 136 - gap * (count - 1)) / count;

      for (var i = 0; i < count; i++) {
        final item = data.topEmojis[i];
        final s = _spring(_mapRange(t, 0.10 + i * 0.05, 0.30 + i * 0.05));
        final cx = 68 + i * (cardW + gap) + cardW / 2;
        final cy = nextY + 100;

        canvas.save();
        canvas.translate(cx, cy);
        canvas.scale(s * (i == 0 ? 1.0 + beatPulse * 0.05 : 1.0));
        _drawGlassCard(
          canvas,
          palette,
          Rect.fromCenter(center: Offset.zero, width: cardW, height: 196),
          radius: 28,
          opacity: s,
          accentBorder: i == 0 ? palette.highlight.withValues(alpha: 0.55 * s) : null,
        );
        _drawText(
          canvas,
          item.label,
          offset: Offset(-cardW / 2, -68),
          maxWidth: cardW,
          align: TextAlign.center,
          style: const TextStyle(fontSize: 64),
        );
        _drawText(
          canvas,
          _formatInt(item.count),
          offset: Offset(-cardW / 2, 26),
          maxWidth: cardW,
          align: TextAlign.center,
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: palette.highlight,
          ),
        );
        canvas.restore();
      }
      nextY += 250;
    }

    if (data.topWords.isNotEmpty) {
      _drawText(
        canvas,
        'PALAVRAS MAIS FREQUENTES',
        offset: Offset(68, nextY),
        maxWidth: designWidth - 136,
        style: TextStyle(
          fontSize: 27,
          fontWeight: FontWeight.w700,
          color: palette.textSecondary,
          letterSpacing: 1.8,
        ),
      );
      nextY += 54;

      var cursorX = 68.0;
      var cursorY = nextY;
      for (var i = 0; i < data.topWords.length; i++) {
        final item = data.topWords[i];
        final s = _spring(_mapRange(t, 0.24 + i * 0.04, 0.42 + i * 0.04));
        final text = '${item.label} (${item.count})';
        final tp = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              color: i == 0 ? palette.onAccentColor : palette.textPrimary,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        final pillW = tp.width + 58;
        const pillH = 74.0;
        if (cursorX + pillW > designWidth - 68) {
          cursorX = 68.0;
          cursorY += pillH + 16;
          if (cursorY > 1160) break;
        }

        canvas.save();
        canvas.translate(cursorX + pillW / 2, cursorY + pillH / 2);
        canvas.scale(s);
        final rrect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: pillW, height: pillH),
          const Radius.circular(999),
        );
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = i == 0
                ? palette.accent.withValues(alpha: s)
                : palette.textPrimary.withValues(alpha: 0.12 * s),
        );
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();

        cursorX += pillW + 16;
      }
    }

    final summaryS = _spring(_mapRange(t, 0.40, 0.62));
    final dy = (1 - summaryS) * 70;
    final summaryRect = Rect.fromLTWH(68, 1265 + dy, designWidth - 136, 420);
    _drawGlassCard(
      canvas,
      palette,
      summaryRect,
      radius: 36,
      opacity: summaryS,
      accentBorder: palette.accent.withValues(alpha: 0.55 * summaryS),
      sheenProgress: _mapRange(t, 0.58, 0.84),
    );

    _drawText(
      canvas,
      'RESUMO ${data.yearLabel}',
      offset: Offset(104, 1306 + dy),
      maxWidth: designWidth - 208,
      style: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        color: palette.accentText.withValues(alpha: summaryS),
        letterSpacing: 2.2,
      ),
    );
    _drawText(
      canvas,
      data.groupName,
      offset: Offset(104, 1346 + dy),
      maxWidth: designWidth - 208,
      maxLines: 1,
      style: TextStyle(
        fontSize: 48,
        fontWeight: FontWeight.w900,
        color: palette.textPrimary.withValues(alpha: summaryS),
      ),
    );

    final topPerson =
        data.topParticipants.isNotEmpty ? data.topParticipants.first.name : '-';
    final summaryPairs = [
      ('Mensagens', _formatInt(data.totalMessages)),
      ('Top #1', topPerson),
      ('Horário pico', '${data.peakHour.toString().padLeft(2, '0')}h'),
      ('Ofensiva', '${data.longestStreak}d 🔥'),
    ];

    final colW = (designWidth - 208) / 2;
    for (var i = 0; i < summaryPairs.length; i++) {
      final col = i % 2;
      final row = i ~/ 2;
      final x = 104 + col * colW;
      final y = 1435 + row * 114 + dy;
      _drawText(
        canvas,
        summaryPairs[i].$1.toUpperCase(),
        offset: Offset(x, y),
        maxWidth: colW - 20,
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: palette.textSecondary.withValues(alpha: summaryS),
          letterSpacing: 1.2,
        ),
      );
      _drawText(
        canvas,
        summaryPairs[i].$2,
        offset: Offset(x, y + 32),
        maxWidth: colW - 20,
        maxLines: 1,
        style: TextStyle(
          fontSize: 40,
          fontWeight: FontWeight.w900,
          color: palette.textPrimary.withValues(alpha: summaryS),
        ),
      );
    }
  }

  // ===========================================================================
  // Primitivas + Paletas dos 5 Temas
  // ===========================================================================

  static void _drawIconCentered(
    Canvas canvas,
    IconData icon, {
    required Offset center,
    required double size,
    required Color color,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: size,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  static void _drawIconLabel(
    Canvas canvas, {
    required IconData icon,
    required Color iconColor,
    required String text,
    required Offset origin,
    required double maxWidth,
    required double iconSize,
    required TextStyle style,
  }) {
    final textHeight = (style.fontSize ?? 26) * 1.18;
    _drawIconCentered(
      canvas,
      icon,
      center: Offset(origin.dx + iconSize / 2, origin.dy + textHeight / 2),
      size: iconSize,
      color: iconColor,
    );
    final gap = iconSize + 14;
    _drawText(
      canvas,
      text,
      offset: Offset(origin.dx + gap, origin.dy),
      maxWidth: math.max(10, maxWidth - gap),
      maxLines: 1,
      style: style,
    );
  }

  static void _drawGlassCard(
    Canvas canvas,
    _SlidePalette palette,
    Rect rect, {
    required double radius,
    required double opacity,
    Color? accentBorder,
    double sheenProgress = 0.0,
  }) {
    if (opacity <= 0.001) return;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    canvas.drawRRect(
      rrect,
      Paint()
        ..color =
            palette.cardFill.withValues(alpha: palette.cardFillOpacity * opacity),
    );

    if (sheenProgress > 0.0 && sheenProgress < 1.0) {
      canvas.save();
      canvas.clipRRect(rrect);
      final sweepX =
          rect.left - rect.width * 0.4 + sheenProgress * rect.width * 1.8;
      final sheenPaint = Paint()
        ..shader = ui.Gradient.linear(
          Offset(sweepX - 110, rect.top),
          Offset(sweepX + 110, rect.bottom),
          [
            Colors.white.withValues(alpha: 0.0),
            Colors.white
                .withValues(alpha: (palette.isLight ? 0.45 : 0.16) * opacity),
            Colors.white.withValues(alpha: 0.0),
          ],
          const [0.0, 0.5, 1.0],
        );
      canvas.drawRect(rect, sheenPaint);
      canvas.restore();
    }

    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = accentBorder ??
            palette.cardBorder.withValues(alpha: palette.cardBorder.a * opacity),
    );
  }

  static void _drawMaskedTextReveal(
    Canvas canvas,
    String text, {
    required Rect bounds,
    required double reveal,
    required TextStyle style,
    TextAlign align = TextAlign.left,
  }) {
    if (reveal <= 0.001) return;
    canvas.save();
    canvas.clipRect(bounds.inflate(8));
    final dy = (1.0 - reveal) * (bounds.height * 0.55);
    _drawText(
      canvas,
      text,
      offset: Offset(bounds.left, bounds.top + dy),
      maxWidth: bounds.width,
      align: align,
      style: style.copyWith(
        color:
            (style.color ?? Colors.white).withValues(alpha: reveal.clamp(0.0, 1.0)),
      ),
    );
    canvas.restore();
  }

  static void _drawText(
    Canvas canvas,
    String text, {
    required Offset offset,
    required double maxWidth,
    required TextStyle style,
    TextAlign align = TextAlign.left,
    int? maxLines,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: maxLines,
      ellipsis: maxLines != null ? '…' : null,
    )..layout(minWidth: maxWidth, maxWidth: maxWidth);
    tp.paint(canvas, offset);
  }

  static _SlidePalette _slidePalette(WrappedVisualTheme theme, int slideIndex) {
    switch (theme) {
      case WrappedVisualTheme.vaporwave:
        final bgs = [
          const [Color(0xFF2B0A3D), Color(0xFF120A2A), Color(0xFF0A2444)],
          const [Color(0xFF3A0A35), Color(0xFF180C32), Color(0xFF0A2942)],
          const [Color(0xFF190B3A), Color(0xFF0D1433), Color(0xFF2E0B3D)],
        ];
        return _SlidePalette(
          bgColors: bgs[slideIndex % bgs.length],
          orb1: const Color(0xFFE879F9),
          orb2: const Color(0xFF22D3EE),
          accent: const Color(0xFFF472B6),
          accentAlt: const Color(0xFF22D3EE),
          accentText: const Color(0xFFF5D0FE),
          highlight: const Color(0xFFFDE047),
          onAccentColor: const Color(0xFF1E052B),
        );

      case WrappedVisualTheme.whatsappClassic:
        final bgs = [
          const [Color(0xFF073B33), Color(0xFF0B141A), Color(0xFF0B352D)],
          const [Color(0xFF0A473A), Color(0xFF0D1B21), Color(0xFF09382E)],
        ];
        return _SlidePalette(
          bgColors: bgs[slideIndex % bgs.length],
          orb1: const Color(0xFF25D366),
          orb2: const Color(0xFF00A884),
          accent: const Color(0xFF25D366),
          accentAlt: const Color(0xFF34D399),
          accentText: const Color(0xFFA7F3D0),
          highlight: const Color(0xFFFBBF24),
          onAccentColor: const Color(0xFF042217),
        );

      case WrappedVisualTheme.minimalLight:
        final bgs = [
          const [Color(0xFFF4FBF8), Color(0xFFF8FAFC), Color(0xFFF2F5FE)],
          const [Color(0xFFFDF7F4), Color(0xFFF8FAFC), Color(0xFFF3FBF8)],
          const [Color(0xFFF4F6FE), Color(0xFFF9FAFB), Color(0xFFF7F4FD)],
        ];
        return _SlidePalette(
          isLight: true,
          baseColor: const Color(0xFFF8FAFC),
          bgColors: bgs[slideIndex % bgs.length],
          orb1: const Color(0xFF34D399),
          orb2: const Color(0xFF818CF8),
          accent: const Color(0xFF059669),
          accentAlt: const Color(0xFF2563EB),
          accentText: const Color(0xFF047857),
          highlight: const Color(0xFFD97706),
          textPrimary: const Color(0xFF0F172A),
          textSecondary: const Color(0xFF475569),
          cardFill: Colors.white,
          cardFillOpacity: 0.78,
          cardBorder: const Color(0x330F172A),
          onAccentColor: Colors.white,
        );

      case WrappedVisualTheme.cyberpunk:
        final bgs = [
          const [Color(0xFF09090D), Color(0xFF0D0A14), Color(0xFF190A15)],
          const [Color(0xFF080A0F), Color(0xFF120B17), Color(0xFF0A141A)],
        ];
        return _SlidePalette(
          baseColor: const Color(0xFF060609),
          bgColors: bgs[slideIndex % bgs.length],
          orb1: const Color(0xFFFACC15),
          orb2: const Color(0xFFF43F5E),
          accent: const Color(0xFFFACC15),
          accentAlt: const Color(0xFF22D3EE),
          accentText: const Color(0xFFFEF08A),
          highlight: const Color(0xFFF43F5E),
          onAccentColor: const Color(0xFF0A0A0D),
        );

      case WrappedVisualTheme.neonPulse:
        const neonPalettes = [
          _SlidePalette(
            bgColors: [Color(0xFF052420), Color(0xFF08121B), Color(0xFF0B2B25)],
            orb1: Color(0xFF00E5A8),
            orb2: Color(0xFF2563EB),
          ),
          _SlidePalette(
            bgColors: [Color(0xFF170B35), Color(0xFF0C1528), Color(0xFF0A2A3B)],
            orb1: Color(0xFF8B5CF6),
            orb2: Color(0xFF00D6A3),
          ),
          _SlidePalette(
            bgColors: [Color(0xFF061E30), Color(0xFF09131F), Color(0xFF062923)],
            orb1: Color(0xFF38BDF8),
            orb2: Color(0xFF00E5A8),
          ),
          _SlidePalette(
            bgColors: [Color(0xFF062426), Color(0xFF0A1424), Color(0xFF161C38)],
            orb1: Color(0xFF00E5A8),
            orb2: Color(0xFFFACC15),
          ),
          _SlidePalette(
            bgColors: [Color(0xFF2B0B24), Color(0xFF160E2A), Color(0xFF2C1410)],
            orb1: Color(0xFFF43F5E),
            orb2: Color(0xFFF59E0B),
          ),
          _SlidePalette(
            bgColors: [Color(0xFF260B2E), Color(0xFF12102B), Color(0xFF092536)],
            orb1: Color(0xFFEC4899),
            orb2: Color(0xFF38BDF8),
          ),
          _SlidePalette(
            bgColors: [Color(0xFF1A1038), Color(0xFF0C1829), Color(0xFF092B28)],
            orb1: Color(0xFF38BDF8),
            orb2: Color(0xFFF472B6),
          ),
          _SlidePalette(
            bgColors: [Color(0xFF05271D), Color(0xFF09161C), Color(0xFF1D240B)],
            orb1: Color(0xFF00E5A8),
            orb2: Color(0xFFFACC15),
          ),
        ];
        return neonPalettes[slideIndex % neonPalettes.length];
    }
  }

  static double _mapRange(double value, double start, double end) {
    if (end <= start) return value >= end ? 1.0 : 0.0;
    return ((value - start) / (end - start)).clamp(0.0, 1.0);
  }

  static double _easeOutCubic(double t) => 1.0 - math.pow(1.0 - t, 3).toDouble();
  static double _easeInCubic(double t) => math.pow(t, 3).toDouble();
  static double _easeOutQuart(double t) => 1.0 - math.pow(1.0 - t, 4).toDouble();
  static double _easeOutExpo(double t) =>
      t >= 1.0 ? 1.0 : 1.0 - math.pow(2.0, -10.0 * t).toDouble();

  static double _spring(double t) {
    if (t <= 0.0) return 0.0;
    if (t >= 1.0) return 1.0;
    return (1.0 - math.exp(-6.2 * t) * math.cos(4.8 * t)).clamp(0.0, 1.12);
  }

  static String _formatInt(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final rem = s.length - i;
      if (i > 0 && rem % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  static String _formatDurationMinutes(double minutes) {
    if (minutes < 1) {
      return '${(minutes * 60).round()}s';
    }
    if (minutes < 60) {
      return '${minutes.toStringAsFixed(1)} min';
    }
    final h = minutes ~/ 60;
    final m = (minutes % 60).round();
    return '${h}h ${m}min';
  }
}

class _SlidePalette {
  const _SlidePalette({
    required this.bgColors,
    required this.orb1,
    required this.orb2,
    this.isLight = false,
    this.baseColor = const Color(0xFF050B0E),
    this.accent = const Color(0xFF00E5A8),
    this.accentAlt = const Color(0xFF38BDF8),
    this.accentText = const Color(0xFF5EEAD4),
    this.highlight = const Color(0xFFFACC15),
    this.textPrimary = Colors.white,
    this.textSecondary = const Color(0xCCFFFFFF),
    this.cardFill = Colors.white,
    this.cardFillOpacity = 0.085,
    this.cardBorder = const Color(0x29FFFFFF),
    this.onAccentColor = const Color(0xFF04201A),
  });

  final List<Color> bgColors;
  final Color orb1;
  final Color orb2;
  final bool isLight;
  final Color baseColor;
  final Color accent;
  final Color accentAlt;
  final Color accentText;
  final Color highlight;
  final Color textPrimary;
  final Color textSecondary;
  final Color cardFill;
  final double cardFillOpacity;
  final Color cardBorder;
  final Color onAccentColor;
}

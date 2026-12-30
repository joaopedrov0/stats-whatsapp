enum TimeGranularity {
  day,
  week,
  month,
}

class AnalyticsFilter {
  const AnalyticsFilter({
    this.startDate,
    this.endDate,
    this.selectedParticipants = const {},
    this.ignoredParticipants = const {},
    this.participantAliases = const {},
    this.includeMediaInLength = false,
  });

  final DateTime? startDate;
  final DateTime? endDate;

  /// Conjunto vazio significa "todos os participantes" (exceto [ignoredParticipants]).
  final Set<String> selectedParticipants;

  /// Participantes explicitamente ignorados (ex.: bots como "Meta AI").
  final Set<String> ignoredParticipants;

  /// Mapa de renomeação (nome original do WhatsApp -> nome de exibição personalizado).
  /// Renomear dois contatos originais para o mesmo nome unifica suas estatísticas.
  final Map<String, String> participantAliases;

  /// Se `true`, mensagens de mídia entram no cálculo de tamanho médio.
  final bool includeMediaInLength;

  String resolveParticipantName(String rawName) {
    final alias = participantAliases[rawName]?.trim();
    return (alias != null && alias.isNotEmpty) ? alias : rawName;
  }

  bool get hasActiveFilters =>
      startDate != null ||
      endDate != null ||
      selectedParticipants.isNotEmpty ||
      ignoredParticipants.isNotEmpty ||
      includeMediaInLength;

  AnalyticsFilter copyWith({
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? endDate,
    bool clearEndDate = false,
    Set<String>? selectedParticipants,
    Set<String>? ignoredParticipants,
    Map<String, String>? participantAliases,
    bool? includeMediaInLength,
  }) {
    return AnalyticsFilter(
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      selectedParticipants: selectedParticipants ?? this.selectedParticipants,
      ignoredParticipants: ignoredParticipants ?? this.ignoredParticipants,
      participantAliases: participantAliases ?? this.participantAliases,
      includeMediaInLength: includeMediaInLength ?? this.includeMediaInLength,
    );
  }
}

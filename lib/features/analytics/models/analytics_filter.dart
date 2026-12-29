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
    this.includeMediaInLength = false,
  });

  final DateTime? startDate;
  final DateTime? endDate;

  /// Conjunto vazio significa "todos os participantes" (exceto [ignoredParticipants]).
  final Set<String> selectedParticipants;

  /// Participantes explicitamente ignorados (ex.: bots como "Meta AI").
  final Set<String> ignoredParticipants;

  /// Se `true`, mensagens de mídia entram no cálculo de tamanho médio.
  final bool includeMediaInLength;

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
    bool? includeMediaInLength,
  }) {
    return AnalyticsFilter(
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      selectedParticipants: selectedParticipants ?? this.selectedParticipants,
      ignoredParticipants: ignoredParticipants ?? this.ignoredParticipants,
      includeMediaInLength: includeMediaInLength ?? this.includeMediaInLength,
    );
  }
}

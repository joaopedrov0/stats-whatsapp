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
    this.includeMediaInLength = false,
  });

  final DateTime? startDate;
  final DateTime? endDate;

  /// Conjunto vazio significa "todos os participantes".
  final Set<String> selectedParticipants;

  /// Se `true`, mensagens de mídia entram no cálculo de tamanho médio.
  /// Por padrão `false`, medindo apenas mensagens de texto reais.
  final bool includeMediaInLength;

  bool get hasActiveFilters =>
      startDate != null ||
      endDate != null ||
      selectedParticipants.isNotEmpty ||
      includeMediaInLength;

  AnalyticsFilter copyWith({
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? endDate,
    bool clearEndDate = false,
    Set<String>? selectedParticipants,
    bool? includeMediaInLength,
  }) {
    return AnalyticsFilter(
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      selectedParticipants: selectedParticipants ?? this.selectedParticipants,
      includeMediaInLength: includeMediaInLength ?? this.includeMediaInLength,
    );
  }
}

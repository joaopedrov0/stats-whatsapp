import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../analytics/models/analytics_filter.dart';
import '../../parser/models/parsed_chat.dart';
import 'rename_participants_dialog.dart';

class FilterBar extends StatelessWidget {
  const FilterBar({
    super.key,
    required this.chat,
    required this.filter,
    required this.onFilterChanged,
    required this.onReset,
  });

  final ParsedChat chat;
  final AnalyticsFilter filter;
  final ValueChanged<AnalyticsFilter> onFilterChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dateFmt = DateFormat('dd/MM/yyyy');

    final periodLabel = (filter.startDate == null && filter.endDate == null)
        ? 'Todo o período'
        : '${filter.startDate != null ? dateFmt.format(filter.startDate!) : '...'} – '
            '${filter.endDate != null ? dateFmt.format(filter.endDate!) : '...'}';

    final allParticipants = chat.participants.toList()..sort();
    final participantsLabel = filter.selectedParticipants.isEmpty
        ? 'Todos (${allParticipants.length})'
        : '${filter.selectedParticipants.length} de ${allParticipants.length} pessoas';

    final availableYears = _extractAvailableYears();
    final selectedYear = _detectSelectedFullYear();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Filtro de período
          ActionChip(
            avatar: const Icon(Icons.date_range_rounded, size: 18),
            label: Text(periodLabel),
            onPressed: () => _pickDateRange(context),
          ),
          // Seletor rápido de ano (1 clique) quando a conversa abrange 2+ anos
          if (availableYears.length >= 2)
            PopupMenuButton<int>(
              tooltip: 'Filtrar por ano',
              onSelected: _applyYearFilter,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 0,
                  child: Row(
                    children: [
                      Icon(
                        selectedYear == null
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
                for (final year in availableYears)
                  PopupMenuItem(
                    value: year,
                    child: Row(
                      children: [
                        Icon(
                          selectedYear == year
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
              child: IgnorePointer(
                child: ActionChip(
                  avatar: Icon(
                    Icons.calendar_month_rounded,
                    size: 18,
                    color: selectedYear != null ? colorScheme.primary : null,
                  ),
                  label: Text(
                    selectedYear != null ? 'Ano: $selectedYear' : 'Ano: Todos',
                  ),
                  onPressed: () {},
                ),
              ),
            ),
          // Atalhos rápidos de período
          PopupMenuButton<int>(
            tooltip: 'Atalhos de período',
            onSelected: (days) => _applyQuickRange(days == 0 ? null : days),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 0, child: Text('Todo o período')),
              PopupMenuItem(value: 7, child: Text('Últimos 7 dias da conversa')),
              PopupMenuItem(value: 30, child: Text('Últimos 30 dias da conversa')),
              PopupMenuItem(value: 90, child: Text('Últimos 90 dias da conversa')),
              PopupMenuItem(value: 365, child: Text('Último ano da conversa')),
            ],
            child: IgnorePointer(
              child: ActionChip(
                avatar: const Icon(Icons.bolt_rounded, size: 18),
                label: const Text('Atalho'),
                onPressed: () {},
              ),
            ),
          ),
          // Filtro de participantes
          ActionChip(
            avatar: const Icon(Icons.people_alt_outlined, size: 18),
            label: Text(participantsLabel),
            onPressed: () => _pickParticipants(context, allParticipants),
          ),
          // Ignorar usuários (ex.: Meta AI / bots)
          ActionChip(
            avatar: Icon(
              Icons.person_off_outlined,
              size: 18,
              color: filter.ignoredParticipants.isNotEmpty
                  ? colorScheme.error
                  : null,
            ),
            label: Text(
              filter.ignoredParticipants.isEmpty
                  ? 'Ignorar usuários'
                  : 'Ignorados (${filter.ignoredParticipants.length})',
            ),
            onPressed: () => _pickIgnoredParticipants(context, allParticipants),
          ),
          // Renomear usuários (ex.: substituir números por nomes)
          ActionChip(
            avatar: Icon(
              Icons.drive_file_rename_outline_rounded,
              size: 18,
              color: filter.participantAliases.isNotEmpty
                  ? colorScheme.primary
                  : null,
            ),
            label: Text(
              filter.participantAliases.isEmpty
                  ? 'Renomear usuários'
                  : 'Renomeados (${filter.participantAliases.length})',
            ),
            onPressed: () => _renameParticipants(context, allParticipants),
          ),
          // Toggle mídia no tamanho médio
          FilterChip(
            label: const Text('Incluir mídia no tamanho médio'),
            selected: filter.includeMediaInLength,
            onSelected: (selected) {
              onFilterChanged(filter.copyWith(includeMediaInLength: selected));
            },
          ),
          if (filter.hasActiveFilters)
            TextButton.icon(
              onPressed: onReset,
              icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
              label: const Text('Limpar filtros'),
            ),
        ],
      ),
    );
  }

  Future<void> _pickDateRange(BuildContext context) async {
    final first = chat.firstMessageAt ?? DateTime(2015);
    final last = chat.lastMessageAt ?? DateTime.now();
    final safeFirst = DateTime(first.year, first.month, first.day);
    final safeLast = DateTime(last.year, last.month, last.day);

    final initialStart = filter.startDate ?? safeFirst;
    final initialEnd = filter.endDate ?? safeLast;

    final picked = await showDateRangePicker(
      context: context,
      firstDate: safeFirst,
      lastDate: safeLast.isBefore(safeFirst) ? safeFirst : safeLast,
      initialDateRange: DateTimeRange(
        start: initialStart.isBefore(safeFirst) ? safeFirst : initialStart,
        end: initialEnd.isAfter(safeLast) ? safeLast : initialEnd,
      ),
      helpText: 'Filtrar período da conversa',
      saveText: 'Aplicar',
      cancelText: 'Cancelar',
    );

    if (picked != null) {
      onFilterChanged(
        filter.copyWith(startDate: picked.start, endDate: picked.end),
      );
    }
  }

  void _applyQuickRange(int? days) {
    if (days == null) {
      onFilterChanged(
        filter.copyWith(clearStartDate: true, clearEndDate: true),
      );
      return;
    }
    final last = chat.lastMessageAt;
    if (last == null) return;
    final end = DateTime(last.year, last.month, last.day);
    final start = end.subtract(Duration(days: days - 1));
    onFilterChanged(filter.copyWith(startDate: start, endDate: end));
  }

  List<int> _extractAvailableYears() {
    final years = <int>{};
    for (final msg in chat.messages) {
      if (!msg.isSystem) years.add(msg.timestamp.year);
    }
    final list = years.toList()..sort((a, b) => b.compareTo(a));
    return list;
  }

  int? _detectSelectedFullYear() {
    final s = filter.startDate;
    final e = filter.endDate;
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

  void _applyYearFilter(int year) {
    if (year == 0) {
      onFilterChanged(
        filter.copyWith(clearStartDate: true, clearEndDate: true),
      );
      return;
    }
    onFilterChanged(
      filter.copyWith(
        startDate: DateTime(year, 1, 1),
        endDate: DateTime(year, 12, 31),
      ),
    );
  }

  Future<void> _pickParticipants(
    BuildContext context,
    List<String> allParticipants,
  ) async {
    final current = Set<String>.from(filter.selectedParticipants);
    var search = '';

    final result = await showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            final filtered = search.isEmpty
                ? allParticipants
                : allParticipants
                    .where((p) => p.toLowerCase().contains(search.toLowerCase()))
                    .toList();

            return AlertDialog(
              title: const Text('Filtrar participantes'),
              content: SizedBox(
                width: 380,
                height: 400,
                child: Column(
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Buscar participante...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => search = v),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => setState(() => current.clear()),
                          child: const Text('Todos'),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            current
                              ..clear()
                              ..addAll(filtered);
                          }),
                          child: const Text('Selecionar visíveis'),
                        ),
                      ],
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, idx) {
                          final name = filtered[idx];
                          final displayName = filter.resolveParticipantName(name);
                          final isSelected = current.contains(name);
                          return CheckboxListTile(
                            dense: true,
                            value: isSelected,
                            title: Text(displayName, overflow: TextOverflow.ellipsis),
                            subtitle: displayName != name
                                ? Text(name, overflow: TextOverflow.ellipsis)
                                : null,
                            onChanged: (checked) {
                              setState(() {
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
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () {
                    // Se selecionou todos, normaliza para conjunto vazio (= todos).
                    final normalized = current.length == allParticipants.length
                        ? <String>{}
                        : current;
                    Navigator.of(dialogContext).pop(normalized);
                  },
                  child: const Text('Aplicar'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result != null) {
      onFilterChanged(filter.copyWith(selectedParticipants: result));
    }
  }

  Future<void> _pickIgnoredParticipants(
    BuildContext context,
    List<String> allParticipants,
  ) async {
    final current = Set<String>.from(filter.ignoredParticipants);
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
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            final filtered = search.isEmpty
                ? allParticipants
                : allParticipants
                    .where((p) => p.toLowerCase().contains(search.toLowerCase()))
                    .toList();

            return AlertDialog(
              title: const Text('Ignorar usuários / bots'),
              content: SizedBox(
                width: 400,
                height: 410,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Usuários marcados aqui são excluídos de todas as estatísticas e do WhatsApp Wrapped.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Buscar usuário ou bot (ex: Meta AI)...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => search = v),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: () => setState(() {
                            for (final p in allParticipants) {
                              if (looksLikeBot(p)) current.add(p);
                            }
                          }),
                          child: const Text('Marcar bots (Meta AI)'),
                        ),
                        TextButton(
                          onPressed: () => setState(() => current.clear()),
                          child: const Text('Limpar ignorados'),
                        ),
                      ],
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, idx) {
                          final name = filtered[idx];
                          final displayName = filter.resolveParticipantName(name);
                          final isIgnored = current.contains(name);
                          return CheckboxListTile(
                            dense: true,
                            value: isIgnored,
                            title: Text(displayName, overflow: TextOverflow.ellipsis),
                            subtitle: displayName != name
                                ? Text(
                                    looksLikeBot(name)
                                        ? '$name • Possível bot'
                                        : name,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : (looksLikeBot(name)
                                    ? const Text('Possível bot')
                                    : null),
                            onChanged: (checked) {
                              setState(() {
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
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(current),
                  child: const Text('Aplicar'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result != null) {
      onFilterChanged(filter.copyWith(ignoredParticipants: result));
    }
  }

  Future<void> _renameParticipants(
    BuildContext context,
    List<String> allParticipants,
  ) async {
    final result = await showRenameParticipantsDialog(
      context: context,
      allParticipants: allParticipants,
      initialAliases: filter.participantAliases,
    );
    if (result != null) {
      onFilterChanged(filter.copyWith(participantAliases: result));
    }
  }
}

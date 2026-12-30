import 'package:flutter/material.dart';

/// Diálogo reutilizável para renomear participantes de uma conversa
/// (ex.: trocar números de telefone por nomes ou unificar contatos duplicados).
Future<Map<String, String>?> showRenameParticipantsDialog({
  required BuildContext context,
  required List<String> allParticipants,
  required Map<String, String> initialAliases,
}) {
  return showDialog<Map<String, String>>(
    context: context,
    builder: (_) => _RenameParticipantsDialog(
      allParticipants: allParticipants,
      initialAliases: initialAliases,
    ),
  );
}

class _RenameParticipantsDialog extends StatefulWidget {
  const _RenameParticipantsDialog({
    required this.allParticipants,
    required this.initialAliases,
  });

  final List<String> allParticipants;
  final Map<String, String> initialAliases;

  @override
  State<_RenameParticipantsDialog> createState() =>
      _RenameParticipantsDialogState();
}

class _RenameParticipantsDialogState extends State<_RenameParticipantsDialog> {
  late final Map<String, TextEditingController> _controllers;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final name in widget.allParticipants)
        name: TextEditingController(text: widget.initialAliases[name] ?? ''),
    };
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> _collectAliases() {
    final result = <String, String>{};
    for (final entry in _controllers.entries) {
      final trimmed = entry.value.text.trim();
      if (trimmed.isNotEmpty && trimmed != entry.key) {
        result[entry.key] = trimmed;
      }
    }
    return result;
  }

  void _clearAll() {
    for (final c in _controllers.values) {
      c.clear();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _search.trim().toLowerCase();
    final filtered = query.isEmpty
        ? widget.allParticipants
        : widget.allParticipants.where((original) {
            final alias = _controllers[original]?.text.toLowerCase() ?? '';
            return original.toLowerCase().contains(query) ||
                alias.contains(query);
          }).toList();

    final renamedCount = _collectAliases().length;

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.drive_file_rename_outline_rounded),
          SizedBox(width: 10),
          Expanded(child: Text('Renomear usuários')),
        ],
      ),
      content: SizedBox(
        width: 460,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Substitua números ou apelidos em todos os gráficos e no Wrapped. '
              'Dar o mesmo nome a dois contatos unifica as estatísticas deles.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Buscar nome ou número...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  renamedCount == 0
                      ? '${widget.allParticipants.length} participantes'
                      : '$renamedCount renomeado${renamedCount == 1 ? '' : 's'}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                const Spacer(),
                if (renamedCount > 0)
                  TextButton(
                    onPressed: _clearAll,
                    child: const Text('Restaurar originais'),
                  ),
              ],
            ),
            const Divider(height: 1),
            const SizedBox(height: 6),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text('Nenhum participante encontrado.'),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final original = filtered[idx];
                        final controller = _controllers[original]!;
                        final hasAlias = controller.text.trim().isNotEmpty &&
                            controller.text.trim() != original;

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    original,
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: hasAlias
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (hasAlias)
                                  Text(
                                    'renomeado',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            TextField(
                              controller: controller,
                              decoration: InputDecoration(
                                hintText: original,
                                isDense: true,
                                border: const OutlineInputBorder(),
                                suffixIcon: controller.text.isNotEmpty
                                    ? IconButton(
                                        tooltip: 'Restaurar original',
                                        icon: const Icon(Icons.close_rounded,
                                            size: 18),
                                        onPressed: () {
                                          controller.clear();
                                          setState(() {});
                                        },
                                      )
                                    : null,
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_collectAliases()),
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}

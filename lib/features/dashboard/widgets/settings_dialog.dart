import 'package:flutter/material.dart';

import '../../parser/models/chat_message.dart';
import '../../updates/services/github_update_service.dart';
import '../controllers/chat_controller.dart';

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({
    super.key,
    required this.controller,
  });

  final ChatController controller;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late final TextEditingController _repoController;
  late ThemeMode _themeMode;
  late DateOrderPreference _dateOrder;
  String? _repoError;

  @override
  void initState() {
    super.initState();
    _repoController = TextEditingController(
      text: widget.controller.githubRepository,
    );
    _themeMode = widget.controller.themeMode;
    _dateOrder = widget.controller.dateOrderPreference;
  }

  @override
  void dispose() {
    _repoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Configurações'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Aparência',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text('Sistema'),
                    icon: Icon(Icons.brightness_auto_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text('Claro'),
                    icon: Icon(Icons.light_mode_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text('Escuro'),
                    icon: Icon(Icons.dark_mode_rounded, size: 18),
                  ),
                ],
                selected: {_themeMode},
                onSelectionChanged: (set) => setState(() => _themeMode = set.first),
              ),
              const SizedBox(height: 20),
              Text(
                'Formato de data na importação',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Text(
                'Por padrão, o app detecta automaticamente DD/MM ou MM/DD analisando toda a conversa.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<DateOrderPreference>(
                initialValue: _dateOrder,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(
                    value: DateOrderPreference.auto,
                    child: Text('Automático (Recomendado)'),
                  ),
                  DropdownMenuItem(
                    value: DateOrderPreference.dmy,
                    child: Text('DD/MM/AAAA (Brasil / Europa)'),
                  ),
                  DropdownMenuItem(
                    value: DateOrderPreference.mdy,
                    child: Text('MM/DD/AAAA (EUA / Inglês)'),
                  ),
                  DropdownMenuItem(
                    value: DateOrderPreference.ymd,
                    child: Text('AAAA-MM-DD (ISO)'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _dateOrder = v);
                },
              ),
              const SizedBox(height: 20),
              Text(
                'Atualizações via GitHub Releases',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Text(
                'Único recurso do app que usa internet. Informe o repositório no formato usuario/repositorio.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _repoController,
                decoration: InputDecoration(
                  labelText: 'Repositório GitHub',
                  hintText: 'usuario/stats-whatsapp',
                  prefixIcon: const Icon(Icons.code_rounded),
                  border: const OutlineInputBorder(),
                  errorText: _repoError,
                  isDense: true,
                ),
                onChanged: (_) {
                  if (_repoError != null) setState(() => _repoError = null);
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Salvar'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final repo = _repoController.text.trim();
    if (repo.isNotEmpty && !GitHubUpdateService.isValidRepository(repo)) {
      setState(() {
        _repoError = 'Use o formato "usuario/repositorio".';
      });
      return;
    }

    await widget.controller.setThemeMode(_themeMode);
    await widget.controller.setGithubRepository(repo);
    await widget.controller.setDateOrderPreference(_dateOrder);

    if (mounted) {
      Navigator.of(context).pop();
    }
  }
}

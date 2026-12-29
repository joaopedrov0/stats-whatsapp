import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../storage/saved_chat_repository.dart';
import '../controllers/chat_controller.dart';
import '../widgets/settings_dialog.dart';
import '../widgets/update_dialog.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.controller,
  });

  final ChatController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.analytics_rounded, color: AppTheme.whatsappTeal),
            SizedBox(width: 10),
            Text(
              'WhatsApp Stats',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Verificar atualizações no GitHub',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => UpdateDialog(controller: controller),
            ),
            icon: Badge(
              isLabelVisible: controller.lastUpdateCheck?.hasUpdate == true,
              child: const Icon(Icons.system_update_alt_rounded),
            ),
          ),
          IconButton(
            tooltip: 'Configurações',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => SettingsDialog(controller: controller),
            ),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Banner de atualização disponível (com confirmação do usuário)
                if (controller.lastUpdateCheck?.hasUpdate == true) ...[
                  _UpdateAvailableBanner(
                    tagName: controller.lastUpdateCheck!.latestRelease!.tagName,
                    onUpdate: () => showDialog<void>(
                      context: context,
                      builder: (_) => UpdateDialog(
                        controller: controller,
                        autoCheck: false,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Hero Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 34,
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.whatsappTeal.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.offline_bolt_rounded,
                                size: 16,
                                color: AppTheme.whatsappTeal,
                              ),
                              SizedBox(width: 6),
                              Text(
                                '100% Offline • Seus dados nunca saem do dispositivo',
                                style: TextStyle(
                                  color: AppTheme.whatsappTeal,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Analise suas conversas do WhatsApp',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Importe um arquivo .zip ou .txt exportado do WhatsApp (Android ou iOS) '
                          'para explorar gráficos de frequência por dia, comparação entre pessoas, '
                          'tamanho médio das mensagens, mapa de calor de horários, palavras e emojis.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 28),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          alignment: WrapAlignment.center,
                          children: [
                            FilledButton.icon(
                              onPressed: controller.isLoading
                                  ? null
                                  : () => controller.pickAndLoadFile(),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 16,
                                ),
                              ),
                              icon: const Icon(Icons.upload_file_rounded),
                              label: const Text(
                                'Importar conversa (.zip ou .txt)',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: controller.isLoading
                                  ? null
                                  : () => controller.loadDemoChat(),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 16,
                                ),
                              ),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text('Ver demonstração offline'),
                            ),
                          ],
                        ),
                        if (controller.isLoading) ...[
                          const SizedBox(height: 24),
                          const LinearProgressIndicator(),
                          if (controller.loadingMessage != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              controller.loadingMessage!,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ],
                        if (controller.errorMessage != null) ...[
                          const SizedBox(height: 20),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: colorScheme.errorContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.error_outline_rounded,
                                  color: colorScheme.onErrorContainer,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    controller.errorMessage!,
                                    style: TextStyle(
                                      color: colorScheme.onErrorContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Análises salvas localmente (100% offline)
                if (controller.savedChats.isNotEmpty) ...[
                  _SavedChatsCard(
                    savedChats: controller.savedChats,
                    isLoading: controller.isLoading,
                    onOpen: (id) => controller.openSavedChat(id),
                    onDelete: (id) => controller.deleteSavedChat(id),
                  ),
                  const SizedBox(height: 16),
                ],

                // Guia de como exportar
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.help_outline_rounded,
                              size: 20,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Como exportar uma conversa do WhatsApp',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const _GuideStep(
                          platform: 'Android',
                          text:
                              'Abra a conversa → Menu (⋮) → Mais → Exportar conversa → '
                              'escolha "Sem mídia" (mais rápido) ou "Incluir mídia" → salve o .zip ou .txt.',
                        ),
                        const SizedBox(height: 8),
                        const _GuideStep(
                          platform: 'iOS (iPhone)',
                          text:
                              'Abra a conversa → toque no nome do contato/grupo → '
                              'Exportar conversa → "Sem mídia" → salve o arquivo .zip (contendo _chat.txt).',
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Versão ${controller.currentAppVersion} • '
                          'Internet usada apenas para verificar atualizações nas GitHub Releases.',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UpdateAvailableBanner extends StatelessWidget {
  const _UpdateAvailableBanner({
    required this.tagName,
    required this.onUpdate,
  });

  final String tagName;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      color: colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Icon(
              Icons.new_releases_rounded,
              color: colorScheme.onPrimaryContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Nova atualização disponível ($tagName). Deseja baixar e instalar agora?',
                style: TextStyle(
                  color: colorScheme.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              onPressed: onUpdate,
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('Atualizar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedChatsCard extends StatelessWidget {
  const _SavedChatsCard({
    required this.savedChats,
    required this.isLoading,
    required this.onOpen,
    required this.onDelete,
  });

  final List<SavedChatSummary> savedChats;
  final bool isLoading;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateFmt = DateFormat('dd/MM/yyyy');
    final intFmt = NumberFormat.decimalPattern('pt_BR');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Análises Salvas no Dispositivo (${savedChats.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  'Reabra offline em 1 clique',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < savedChats.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                leading: CircleAvatar(
                  backgroundColor: AppTheme.whatsappTeal.withValues(alpha: 0.14),
                  foregroundColor: AppTheme.whatsappTeal,
                  child: const Icon(Icons.forum_outlined, size: 20),
                ),
                title: Text(
                  savedChats[i].chatName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${intFmt.format(savedChats[i].messageCount)} msgs • '
                  '${savedChats[i].participantCount} pessoas'
                  '${savedChats[i].firstMessageAt != null && savedChats[i].lastMessageAt != null ? ' • ${dateFmt.format(savedChats[i].firstMessageAt!)} – ${dateFmt.format(savedChats[i].lastMessageAt!)}' : ''}',
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Remover análise salva',
                      onPressed: isLoading ? null : () => onDelete(savedChats[i].id),
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    ),
                    FilledButton.tonal(
                      onPressed: isLoading ? null : () => onOpen(savedChats[i].id),
                      child: const Text('Abrir'),
                    ),
                  ],
                ),
                onTap: isLoading ? null : () => onOpen(savedChats[i].id),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GuideStep extends StatelessWidget {
  const _GuideStep({
    required this.platform,
    required this.text,
  });

  final String platform;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            platform,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

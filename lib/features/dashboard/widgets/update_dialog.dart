import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../updates/models/release_info.dart';
import '../../updates/services/app_updater_service.dart';
import '../controllers/chat_controller.dart';
import 'settings_dialog.dart';

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({
    super.key,
    required this.controller,
    this.autoCheck = true,
  });

  final ChatController controller;
  final bool autoCheck;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _isInstalling = false;
  bool _cancelRequested = false;
  AppUpdateProgress? _downloadProgress;
  String? _installError;

  @override
  void initState() {
    super.initState();
    if (widget.autoCheck) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.controller.checkForUpdates();
      });
    }
  }

  Future<void> _startUpdate(ReleaseInfo release) async {
    setState(() {
      _isInstalling = true;
      _cancelRequested = false;
      _installError = null;
      _downloadProgress = const AppUpdateProgress(
        downloadedBytes: 0,
        totalBytes: 0,
        stageLabel: 'Iniciando download...',
      );
    });

    try {
      await AppUpdaterService.downloadAndInstall(
        release: release,
        isCancelled: () => _cancelRequested,
        onProgress: (p) {
          if (mounted) {
            setState(() => _downloadProgress = p);
          }
        },
      );
      if (mounted && !_cancelRequested) {
        setState(() => _isInstalling = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInstalling = false;
          _installError = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final checking = widget.controller.isCheckingUpdate;
        final result = widget.controller.lastUpdateCheck;

        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.system_update_alt_rounded),
              SizedBox(width: 10),
              Text('Atualizações (GitHub)'),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: checking
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('Consultando GitHub Releases...'),
                      ],
                    ),
                  )
                : _isInstalling
                    ? _buildDownloadProgress(context)
                    : _buildResultBody(context, result),
          ),
          actions: [
            if (_isInstalling)
              TextButton(
                onPressed: () => setState(() => _cancelRequested = true),
                child: const Text('Cancelar download'),
              )
            else ...[
              if (!checking)
                TextButton.icon(
                  onPressed: () => widget.controller.checkForUpdates(),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Verificar novamente'),
                ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Fechar'),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildDownloadProgress(BuildContext context) {
    final p = _downloadProgress;
    final downloadedMb = ((p?.downloadedBytes ?? 0) / (1024 * 1024)).toStringAsFixed(1);
    final totalMb = ((p?.totalBytes ?? 0) / (1024 * 1024)).toStringAsFixed(1);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(value: p?.fraction),
          const SizedBox(height: 14),
          Text(
            p?.stageLabel ?? 'Baixando atualização...',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if ((p?.totalBytes ?? 0) > 0) ...[
            const SizedBox(height: 4),
            Text(
              '$downloadedMb MB / $totalMb MB',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResultBody(BuildContext context, UpdateCheckResult? result) {
    if (result == null) {
      return const Text(
        'Clique em "Verificar novamente" para checar novas releases.',
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    final dateFmt = DateFormat('dd/MM/yyyy');

    switch (result.status) {
      case UpdateStatus.updateAvailable:
        final release = result.latestRelease!;
        final platformAsset = AppUpdaterService.findPlatformAsset(release);
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.new_releases_rounded,
                      color: colorScheme.onPrimaryContainer,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Nova versão disponível: ${release.tagName}',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  color: colorScheme.onPrimaryContainer,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          Text(
                            'Versão instalada: v${result.currentVersion}',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onPrimaryContainer,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (release.publishedAt != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Publicada em ${dateFmt.format(release.publishedAt!.toLocal())}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (release.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Novidades:', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 180),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      release.notes,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
              ],
              if (_installError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _installError!,
                  style: TextStyle(color: colorScheme.error, fontSize: 12),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (platformAsset != null)
                    FilledButton.icon(
                      onPressed: () => _startUpdate(release),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Baixar e atualizar agora'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _openUrl(release.htmlUrl),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Abrir no GitHub'),
                  ),
                ],
              ),
            ],
          ),
        );

      case UpdateStatus.upToDate:
        final release = result.latestRelease;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.check_circle_rounded, color: colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Você já está na versão mais recente (v${result.currentVersion}).',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Repositório: ${result.repository}'
              '${release != null ? ' • Última release: ${release.tagName}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );

      case UpdateStatus.notConfigured:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result.errorMessage ??
                  'Configure o repositório GitHub nas Configurações.',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                showDialog<void>(
                  context: context,
                  builder: (_) => SettingsDialog(controller: widget.controller),
                );
              },
              icon: const Icon(Icons.settings_rounded, size: 18),
              label: const Text('Abrir Configurações'),
            ),
          ],
        );

      case UpdateStatus.noReleases:
      case UpdateStatus.offlineOrError:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.wifi_off_rounded, color: colorScheme.error),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    result.errorMessage ??
                        'Não foi possível verificar atualizações.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Versão atual: v${result.currentVersion} • Repositório: ${result.repository}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

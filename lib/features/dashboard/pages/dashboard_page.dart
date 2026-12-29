import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../controllers/chat_controller.dart';
import '../../wrapped/models/wrapped_story_data.dart';
import '../../wrapped/pages/wrapped_stories_page.dart';
import '../widgets/content_tab.dart';
import '../widgets/filter_bar.dart';
import '../widgets/overview_tab.dart';
import '../widgets/participants_tab.dart';
import '../widgets/patterns_tab.dart';
import '../widgets/settings_dialog.dart';
import '../widgets/timeline_tab.dart';
import '../widgets/update_dialog.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.controller,
  });

  final ChatController controller;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedIndex = 0;

  static const _destinations = [
    (icon: Icons.dashboard_outlined, activeIcon: Icons.dashboard_rounded, label: 'Visão Geral'),
    (icon: Icons.show_chart_outlined, activeIcon: Icons.show_chart_rounded, label: 'Frequência'),
    (icon: Icons.people_outline_rounded, activeIcon: Icons.people_rounded, label: 'Participantes'),
    (icon: Icons.schedule_outlined, activeIcon: Icons.schedule_rounded, label: 'Padrões'),
    (icon: Icons.text_snippet_outlined, activeIcon: Icons.text_snippet_rounded, label: 'Conteúdo'),
  ];

  @override
  Widget build(BuildContext context) {
    final chat = widget.controller.parsedChat!;
    final stats = widget.controller.statistics!;
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    void openWrapped() {
      if (stats.totalMessages == 0) return;
      final wrappedData = WrappedStoryData.fromStatistics(chat, stats);
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => WrappedStoriesPage(
            data: wrappedData,
            sourceChat: chat,
            initialFilter: widget.controller.filter,
            onFilterUpdated: widget.controller.updateFilter,
          ),
        ),
      );
    }

    final currentTab = switch (_selectedIndex) {
      0 => OverviewTab(
          chat: chat,
          stats: stats,
          onOpenWrapped: stats.totalMessages > 0 ? openWrapped : null,
        ),
      1 => TimelineTab(
          stats: stats,
          granularity: widget.controller.granularity,
          onGranularityChanged: widget.controller.setGranularity,
        ),
      2 => ParticipantsTab(stats: stats),
      3 => PatternsTab(stats: stats),
      _ => ContentTab(stats: stats),
    };

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Voltar / Fechar conversa',
          onPressed: widget.controller.closeChat,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              chat.chatName,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              '${stats.totalMessages} mensagens • ${stats.participants.length} participantes (100% offline)',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          if (stats.totalMessages > 0)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: FilledButton.tonalIcon(
                onPressed: openWrapped,
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(isWide ? 'WhatsApp Wrapped' : 'Wrapped'),
              ),
            ),
          IconButton(
            tooltip: 'Importar outra conversa',
            onPressed: widget.controller.isLoading
                ? null
                : () => widget.controller.pickAndLoadFile(),
            icon: const Icon(Icons.folder_open_rounded),
          ),
          IconButton(
            tooltip: 'Verificar atualizações no GitHub',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => UpdateDialog(controller: widget.controller),
            ),
            icon: Badge(
              isLabelVisible:
                  widget.controller.lastUpdateCheck?.hasUpdate == true,
              child: const Icon(Icons.system_update_alt_rounded),
            ),
          ),
          IconButton(
            tooltip: 'Configurações',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => SettingsDialog(controller: widget.controller),
            ),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          FilterBar(
            chat: chat,
            filter: widget.controller.filter,
            onFilterChanged: widget.controller.updateFilter,
            onReset: widget.controller.resetFilters,
          ),
          if (widget.controller.isLoading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: Row(
              children: [
                if (isWide)
                  NavigationRail(
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: (i) =>
                        setState(() => _selectedIndex = i),
                    labelType: NavigationRailLabelType.all,
                    indicatorColor: AppTheme.whatsappTeal.withValues(alpha: 0.16),
                    destinations: [
                      for (final d in _destinations)
                        NavigationRailDestination(
                          icon: Icon(d.icon),
                          selectedIcon: Icon(d.activeIcon, color: AppTheme.whatsappTeal),
                          label: Text(d.label),
                        ),
                    ],
                  ),
                if (isWide) const VerticalDivider(width: 1),
                Expanded(child: currentTab),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (i) => setState(() => _selectedIndex = i),
              destinations: [
                for (final d in _destinations)
                  NavigationDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.activeIcon),
                    label: d.label,
                  ),
              ],
            ),
    );
  }
}

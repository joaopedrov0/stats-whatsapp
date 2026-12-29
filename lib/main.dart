import 'package:flutter/material.dart';

import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'features/dashboard/controllers/chat_controller.dart';
import 'features/dashboard/pages/dashboard_page.dart';
import 'features/dashboard/pages/home_page.dart';
import 'features/dashboard/widgets/update_dialog.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StatsWhatsAppApp());
}

class StatsWhatsAppApp extends StatefulWidget {
  const StatsWhatsAppApp({
    super.key,
    this.controller,
  });

  final ChatController? controller;

  @override
  State<StatsWhatsAppApp> createState() => _StatsWhatsAppAppState();
}

class _StatsWhatsAppAppState extends State<StatsWhatsAppApp> {
  late final ChatController _controller;
  late final bool _ownsController;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? ChatController();
    _controller.addListener(_onControllerChanged);
    _controller.initialize();
  }

  void _onControllerChanged() {
    if (_controller.shouldShowUpdatePrompt) {
      _controller.markUpdatePromptShown();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _navigatorKey.currentContext;
        if (ctx != null && mounted) {
          showDialog<void>(
            context: ctx,
            builder: (_) => UpdateDialog(
              controller: _controller,
              autoCheck: false,
            ),
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return MaterialApp(
          navigatorKey: _navigatorKey,
          title: AppConfig.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: _controller.themeMode,
          home: _controller.hasChat
              ? DashboardPage(controller: _controller)
              : HomePage(controller: _controller),
        );
      },
    );
  }
}

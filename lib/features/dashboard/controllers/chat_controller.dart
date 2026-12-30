import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';
import '../../analytics/models/analytics_filter.dart';
import '../../analytics/models/chat_statistics.dart';
import '../../analytics/services/chat_statistics_engine.dart';
import '../../parser/models/chat_message.dart';
import '../../parser/models/parsed_chat.dart';
import '../../parser/services/chat_file_loader.dart';
import '../../storage/saved_chat_repository.dart';
import '../../updates/models/release_info.dart';
import '../../updates/services/github_update_service.dart';

class ChatController extends ChangeNotifier {
  ChatController({
    GitHubUpdateService? updateService,
    SavedChatRepository? savedChatRepository,
  })  : _updateService = updateService ?? GitHubUpdateService(),
        _savedChatRepository = savedChatRepository ?? SavedChatRepository();

  final GitHubUpdateService _updateService;
  final SavedChatRepository _savedChatRepository;

  ParsedChat? _parsedChat;
  ChatStatistics? _statistics;
  AnalyticsFilter _filter = const AnalyticsFilter();
  TimeGranularity _granularity = TimeGranularity.day;
  List<SavedChatSummary> _savedChats = const [];

  Uint8List? _lastRawBytes;
  String? _lastFileName;

  bool _isLoading = false;
  String? _loadingMessage;
  String? _errorMessage;

  ThemeMode _themeMode = ThemeMode.system;
  DateOrderPreference _dateOrderPreference = DateOrderPreference.auto;
  String _githubRepository = AppConfig.defaultGithubRepo;
  String _currentAppVersion = '0.3.3';
  bool _updatePromptShown = false;

  bool _isCheckingUpdate = false;
  UpdateCheckResult? _lastUpdateCheck;

  ParsedChat? get parsedChat => _parsedChat;
  ChatStatistics? get statistics => _statistics;
  AnalyticsFilter get filter => _filter;
  TimeGranularity get granularity => _granularity;
  List<SavedChatSummary> get savedChats => _savedChats;

  bool get isLoading => _isLoading;
  String? get loadingMessage => _loadingMessage;
  String? get errorMessage => _errorMessage;
  bool get hasChat => _parsedChat != null && _statistics != null;

  ThemeMode get themeMode => _themeMode;
  DateOrderPreference get dateOrderPreference => _dateOrderPreference;
  String get githubRepository => _githubRepository;
  String get currentAppVersion => _currentAppVersion;

  bool get isCheckingUpdate => _isCheckingUpdate;
  UpdateCheckResult? get lastUpdateCheck => _lastUpdateCheck;
  bool get shouldShowUpdatePrompt =>
      !_updatePromptShown && _lastUpdateCheck?.hasUpdate == true;

  void markUpdatePromptShown() {
    _updatePromptShown = true;
  }

  Future<void> initialize() async {
    _currentAppVersion = await _updateService.getCurrentVersion();
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedRepo = prefs.getString(AppConfig.prefGithubRepoKey);
      if (savedRepo != null && savedRepo.trim().isNotEmpty) {
        _githubRepository = savedRepo.trim();
      }

      final savedTheme = prefs.getString(AppConfig.prefThemeModeKey);
      if (savedTheme != null) {
        _themeMode = ThemeMode.values.firstWhere(
          (m) => m.name == savedTheme,
          orElse: () => ThemeMode.system,
        );
      }

      final savedDateOrder = prefs.getString(AppConfig.prefDateOrderKey);
      if (savedDateOrder != null) {
        _dateOrderPreference = DateOrderPreference.values.firstWhere(
          (d) => d.name == savedDateOrder,
          orElse: () => DateOrderPreference.auto,
        );
      }
    } catch (_) {
      // Ignora falhas de SharedPreferences em ambientes sem storage (ex: testes).
    }
    await refreshSavedChats();
    notifyListeners();

    // Verifica silenciosamente novas releases no GitHub em segundo plano (sem atrapalhar uso offline).
    checkForUpdates();
  }

  Future<void> refreshSavedChats() async {
    try {
      _savedChats = await _savedChatRepository.listSaved();
    } catch (_) {
      _savedChats = const [];
    }
    notifyListeners();
  }

  Future<void> pickAndLoadFile() async {
    _errorMessage = null;
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Selecionar exportação do WhatsApp (.zip ou .txt)',
        type: FileType.custom,
        allowedExtensions: const ['zip', 'txt'],
      );
      if (file == null) return;

      if (file.path != null && file.path!.isNotEmpty) {
        await loadFromFilePath(file.path!);
      } else {
        final bytes = await file.readAsBytes();
        await loadFromBytes(bytes, fileName: file.name);
      }
    } catch (e) {
      _errorMessage = 'Erro ao selecionar arquivo: $e';
      notifyListeners();
    }
  }

  Future<void> loadFromFilePath(String path) async {
    _setLoading(true, 'Lendo e analisando conversa offline...');
    try {
      final parsed = await ChatFileLoader.loadFromFilePath(
        path,
        dateOrderPreference: _dateOrderPreference,
      );
      _lastRawBytes = null;
      _lastFileName = path;
      await _applyParsedChat(parsed, persistLocally: true);
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
    }
  }

  Future<void> loadFromBytes(
    Uint8List bytes, {
    required String fileName,
    bool persistLocally = true,
  }) async {
    _setLoading(true, 'Descompactando e analisando conversa offline...');
    try {
      final parsed = await ChatFileLoader.loadFromBytes(
        bytes,
        fileName: fileName,
        dateOrderPreference: _dateOrderPreference,
      );
      _lastRawBytes = bytes;
      _lastFileName = fileName;
      await _applyParsedChat(parsed, persistLocally: persistLocally);
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
    }
  }

  /// Carrega uma conversa fictícia em memória (100% offline) para demonstração.
  Future<void> loadDemoChat() async {
    final demoText = _generateDemoChatText();
    final bytes = Uint8List.fromList(utf8.encode(demoText));
    await loadFromBytes(
      bytes,
      fileName: 'WhatsApp Chat with Grupo Demo (Offline).txt',
      persistLocally: false,
    );
  }

  /// Reabre uma análise salva localmente sem precisar importar o arquivo novamente.
  Future<void> openSavedChat(String id) async {
    _setLoading(true, 'Reabrindo análise salva offline...');
    try {
      final parsed = await _savedChatRepository.loadChat(id);
      if (parsed == null) {
        _errorMessage = 'Análise salva não encontrada no dispositivo.';
        _setLoading(false);
        return;
      }
      _lastRawBytes = null;
      _lastFileName = null;
      await _applyParsedChat(parsed, persistLocally: false);
    } catch (e) {
      _errorMessage = 'Erro ao reabrir análise salva: $e';
      _setLoading(false);
    }
  }

  Future<void> deleteSavedChat(String id) async {
    try {
      await _savedChatRepository.deleteChat(id);
      await refreshSavedChats();
    } catch (_) {}
  }

  Future<void> saveCurrentChat() async {
    final chat = _parsedChat;
    if (chat == null) return;
    try {
      await _savedChatRepository.saveChat(chat);
      await refreshSavedChats();
    } catch (_) {}
  }

  void closeChat() {
    _parsedChat = null;
    _statistics = null;
    _filter = const AnalyticsFilter();
    _errorMessage = null;
    _lastRawBytes = null;
    _lastFileName = null;
    notifyListeners();
  }

  Future<void> updateFilter(AnalyticsFilter newFilter) async {
    final aliasesChanged =
        !_mapsEqual(_filter.participantAliases, newFilter.participantAliases);
    _filter = newFilter;
    final chat = _parsedChat;
    if (chat == null) {
      notifyListeners();
      return;
    }
    if (aliasesChanged) {
      await _persistAliases(chat.chatName, newFilter.participantAliases);
    }
    _setLoading(true, 'Recalculando estatísticas...');
    try {
      _statistics = await ChatStatisticsEngine.computeStatistics(
        chat.messages,
        filter: _filter,
      );
    } finally {
      _setLoading(false);
    }
  }

  /// Limpa filtros de período/participantes preservando os nomes personalizados.
  Future<void> resetFilters() => updateFilter(
        AnalyticsFilter(participantAliases: _filter.participantAliases),
      );

  void setGranularity(TimeGranularity value) {
    if (_granularity == value) return;
    _granularity = value;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppConfig.prefThemeModeKey, mode.name);
    } catch (_) {}
  }

  Future<void> setGithubRepository(String repo) async {
    final trimmed = repo.trim();
    _githubRepository =
        trimmed.isEmpty ? AppConfig.defaultGithubRepo : trimmed;
    _lastUpdateCheck = null;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppConfig.prefGithubRepoKey, _githubRepository);
    } catch (_) {}
  }

  Future<void> setDateOrderPreference(DateOrderPreference pref) async {
    if (_dateOrderPreference == pref) return;
    _dateOrderPreference = pref;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppConfig.prefDateOrderKey, pref.name);
    } catch (_) {}

    // Se já houver uma conversa carregada, reprocessa com a nova preferência.
    if (_lastRawBytes != null && _lastFileName != null) {
      await loadFromBytes(_lastRawBytes!, fileName: _lastFileName!);
    } else if (_lastFileName != null && _parsedChat != null) {
      await loadFromFilePath(_lastFileName!);
    }
  }

  Future<UpdateCheckResult> checkForUpdates() async {
    _isCheckingUpdate = true;
    notifyListeners();
    try {
      final result = await _updateService.checkForUpdates(
        repository: _githubRepository,
        currentVersionOverride: _currentAppVersion,
      );
      _lastUpdateCheck = result;
      return result;
    } finally {
      _isCheckingUpdate = false;
      notifyListeners();
    }
  }

  Future<void> _applyParsedChat(
    ParsedChat parsed, {
    required bool persistLocally,
  }) async {
    _parsedChat = parsed;
    final savedAliases = await _loadAliases(parsed.chatName);
    _filter = AnalyticsFilter(participantAliases: savedAliases);
    _errorMessage = null;

    final stats = await ChatStatisticsEngine.computeStatistics(
      parsed.messages,
      filter: _filter,
    );
    _statistics = stats;

    if (stats.totalSpanDays > 540) {
      _granularity = TimeGranularity.month;
    } else if (stats.totalSpanDays > 120) {
      _granularity = TimeGranularity.week;
    } else {
      _granularity = TimeGranularity.day;
    }

    if (persistLocally && parsed.userMessages.isNotEmpty) {
      try {
        await _savedChatRepository.saveChat(parsed);
        _savedChats = await _savedChatRepository.listSaved();
      } catch (_) {
        // Em ambientes sem filesystem persistente (ex: testes), segue sem erro.
      }
    }

    _setLoading(false);
  }

  void _setLoading(bool loading, [String? message]) {
    _isLoading = loading;
    _loadingMessage = loading ? message : null;
    notifyListeners();
  }

  static String _aliasesPrefKey(String chatName) =>
      'participant_aliases_v1_${chatName.trim().toLowerCase()}';

  Future<Map<String, String>> _loadAliases(String chatName) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_aliasesPrefKey(chatName));
      if (raw == null || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return {
        for (final entry in decoded.entries)
          if (entry.key is String &&
              entry.value is String &&
              (entry.value as String).trim().isNotEmpty)
            entry.key as String: (entry.value as String).trim(),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> _persistAliases(
    String chatName,
    Map<String, String> aliases,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _aliasesPrefKey(chatName);
      if (aliases.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, jsonEncode(aliases));
      }
    } catch (_) {}
  }

  static bool _mapsEqual(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  static String _generateDemoChatText() {
    final buffer = StringBuffer();
    buffer.writeln(
      '01/11/2026, 09:00 - As mensagens e as chamadas são protegidas com a criptografia de ponta a ponta.',
    );
    buffer.writeln('01/11/2026, 09:01 - Ana criou o grupo "Grupo Demo"');

    final users = ['Ana', 'Bruno', 'Carla', 'Diego'];
    final sampleLines = [
      'Bom dia pessoal! Como estão os planos do projeto hoje? 🚀',
      'Por aqui tudo certo, terminei os gráficos e o parser offline! 😄',
      'Acabei de subir uma atualização lá em https://github.com/flutter/flutter',
      'Show demais!! 🔥👏',
      '<Mídia oculta>',
      'Alguém consegue revisar a documentação técnica antes da reunião das 15h? Queria alinhar os detalhes de performance e testes automatizados.',
      'Consigo sim! Já estou olhando agora mesmo <Mensagem editada>',
      'Beleza, fechou então 👍',
      'Almoço hoje no restaurante da esquina? 🍝',
      'Bora!! Só me dá 10 minutinhos para finalizar essa entrega 😂',
      'Mensagem apagada',
      'Olha esse artigo incrível sobre visualização de dados: https://docs.flutter.dev/ui',
      'Concordo totalmente! Manter tudo 100% offline garante privacidade total para quem analisa conversas pessoais.',
      'Boa noite galera, até amanhã! 🌙',
    ];

    var seed = 42;
    int nextRand(int max) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      return seed % max;
    }

    final startDay = DateTime(2026, 11, 1);
    for (var dayOffset = 0; dayOffset < 35; dayOffset++) {
      final date = DateTime(startDay.year, startDay.month, startDay.day + dayOffset);
      // Alguns dias têm mais atividade (picos no meio da semana / fins de semana).
      final baseMsgs = (dayOffset % 7 == 2 || dayOffset % 7 == 5) ? 16 : 8;
      final count = baseMsgs + nextRand(9);

      var currentMinute = 8 * 60 + nextRand(90);
      for (var i = 0; i < count; i++) {
        currentMinute += 12 + nextRand(55);
        if (currentMinute >= 23 * 60 + 50) break;

        final hh = (currentMinute ~/ 60).toString().padLeft(2, '0');
        final mm = (currentMinute % 60).toString().padLeft(2, '0');
        final dd = date.day.toString().padLeft(2, '0');
        final mo = date.month.toString().padLeft(2, '0');
        final yyyy = date.year.toString();

        // Distribuição desigual entre participantes para gráficos interessantes.
        final pick = nextRand(100);
        final sender = pick < 36
            ? users[0]
            : pick < 64
                ? users[1]
                : pick < 84
                    ? users[2]
                    : users[3];

        final text = sampleLines[nextRand(sampleLines.length)];
        buffer.writeln('$dd/$mo/$yyyy, $hh:$mm - $sender: $text');
      }
    }

    return buffer.toString();
  }

  @override
  void dispose() {
    _updateService.dispose();
    super.dispose();
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../models/release_info.dart';

/// Serviço responsável pela ÚNICA comunicação de rede do aplicativo:
/// consultar a API pública de Releases do GitHub para verificar novas versões.
class GitHubUpdateService {
  GitHubUpdateService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null;

  final http.Client _httpClient;
  final bool _ownsClient;

  static final RegExp _repoRegex = RegExp(r'^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$');

  static bool isValidRepository(String repo) => _repoRegex.hasMatch(repo.trim());

  Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return '0.1.0';
    }
  }

  /// Verifica se existe uma release mais recente no repositório GitHub informado (`owner/repo`).
  Future<UpdateCheckResult> checkForUpdates({
    required String repository,
    String? currentVersionOverride,
  }) async {
    final cleanRepo = repository.trim();
    final currentVersion = currentVersionOverride ?? await getCurrentVersion();

    if (cleanRepo.isEmpty || !isValidRepository(cleanRepo)) {
      return UpdateCheckResult(
        status: UpdateStatus.notConfigured,
        currentVersion: currentVersion,
        repository: cleanRepo,
        errorMessage:
            'Formato de repositório inválido. Use "usuario/repositorio".',
      );
    }

    final uri = Uri.https(
      'api.github.com',
      '/repos/$cleanRepo/releases/latest',
    );

    try {
      final response = await _httpClient.get(
        uri,
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'stats-whatsapp-flutter-app',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 404) {
        return UpdateCheckResult(
          status: UpdateStatus.noReleases,
          currentVersion: currentVersion,
          repository: cleanRepo,
          errorMessage:
              'Nenhuma release publicada encontrada em "$cleanRepo".',
        );
      }

      if (response.statusCode == 403) {
        return UpdateCheckResult(
          status: UpdateStatus.offlineOrError,
          currentVersion: currentVersion,
          repository: cleanRepo,
          errorMessage:
              'Limite de requisições da API do GitHub atingido. Tente novamente mais tarde.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return UpdateCheckResult(
          status: UpdateStatus.offlineOrError,
          currentVersion: currentVersion,
          repository: cleanRepo,
          errorMessage:
              'Erro ao consultar o GitHub (HTTP ${response.statusCode}).',
        );
      }

      final jsonMap = jsonDecode(response.body) as Map<String, dynamic>;
      final tagName = (jsonMap['tag_name'] as String? ?? '').trim();
      final normalizedVersion = normalizeVersion(tagName);
      final title = (jsonMap['name'] as String? ?? tagName).trim();
      final notes = (jsonMap['body'] as String? ?? '').trim();
      final htmlUrl = (jsonMap['html_url'] as String? ??
              'https://github.com/$cleanRepo/releases')
          .trim();
      final publishedAtRaw = jsonMap['published_at'] as String?;
      final publishedAt =
          publishedAtRaw != null ? DateTime.tryParse(publishedAtRaw) : null;

      final rawAssets = (jsonMap['assets'] as List<dynamic>? ?? const []);
      final assets = rawAssets.whereType<Map<String, dynamic>>().map((a) {
        return ReleaseAsset(
          name: (a['name'] as String? ?? '').trim(),
          downloadUrl: (a['browser_download_url'] as String? ?? '').trim(),
          sizeBytes: (a['size'] as num? ?? 0).toInt(),
        );
      }).toList(growable: false);

      final release = ReleaseInfo(
        tagName: tagName,
        version: normalizedVersion,
        title: title.isEmpty ? tagName : title,
        notes: notes,
        htmlUrl: htmlUrl,
        publishedAt: publishedAt,
        assets: assets,
      );

      final comparison = compareVersions(normalizedVersion, currentVersion);
      return UpdateCheckResult(
        status:
            comparison > 0 ? UpdateStatus.updateAvailable : UpdateStatus.upToDate,
        currentVersion: currentVersion,
        repository: cleanRepo,
        latestRelease: release,
      );
    } on SocketException {
      return UpdateCheckResult(
        status: UpdateStatus.offlineOrError,
        currentVersion: currentVersion,
        repository: cleanRepo,
        errorMessage:
            'Sem conexão com a internet. O aplicativo continua funcionando 100% offline.',
      );
    } catch (e) {
      return UpdateCheckResult(
        status: UpdateStatus.offlineOrError,
        currentVersion: currentVersion,
        repository: cleanRepo,
        errorMessage: 'Não foi possível verificar atualizações agora ($e).',
      );
    }
  }

  /// Normaliza tags como `v1.2.3+4` -> `1.2.3`.
  static String normalizeVersion(String raw) {
    var v = raw.trim();
    if (v.startsWith('v') || v.startsWith('V')) {
      v = v.substring(1);
    }
    final plusIdx = v.indexOf('+');
    if (plusIdx != -1) {
      v = v.substring(0, plusIdx);
    }
    return v.trim();
  }

  /// Compara duas versões semânticas (`a` vs `b`).
  /// Retorna `> 0` se `a > b`, `< 0` se `a < b`, e `0` se forem equivalentes.
  static int compareVersions(String a, String b) {
    final normA = normalizeVersion(a);
    final normB = normalizeVersion(b);

    final partsA = normA.split('-');
    final partsB = normB.split('-');

    final numsA = partsA.first
        .split('.')
        .map((s) => int.tryParse(s) ?? 0)
        .toList();
    final numsB = partsB.first
        .split('.')
        .map((s) => int.tryParse(s) ?? 0)
        .toList();

    final maxLen = numsA.length > numsB.length ? numsA.length : numsB.length;
    for (var i = 0; i < maxLen; i++) {
      final va = i < numsA.length ? numsA[i] : 0;
      final vb = i < numsB.length ? numsB[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }

    // Versão estável (sem sufixo pre-release) é maior que pre-release (ex: 1.2.0 > 1.2.0-beta.1).
    final hasPreA = partsA.length > 1;
    final hasPreB = partsB.length > 1;
    if (!hasPreA && hasPreB) return 1;
    if (hasPreA && !hasPreB) return -1;
    if (hasPreA && hasPreB) {
      return partsA.sublist(1).join('-').compareTo(partsB.sublist(1).join('-'));
    }

    return 0;
  }

  void dispose() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:stats_whatsapp/features/updates/models/release_info.dart';
import 'package:stats_whatsapp/features/updates/services/app_updater_service.dart';
import 'package:stats_whatsapp/features/updates/services/github_update_service.dart';

void main() {
  group('GitHubUpdateService', () {
    test('compares semantic versions correctly', () {
      expect(GitHubUpdateService.compareVersions('v1.2.0', '1.0.0'), greaterThan(0));
      expect(GitHubUpdateService.compareVersions('1.10.0', '1.2.0'), greaterThan(0));
      expect(GitHubUpdateService.compareVersions('v1.0.0', '1.0.0+1'), 0);
      expect(GitHubUpdateService.compareVersions('1.0.0', '1.2.0'), lessThan(0));
      expect(GitHubUpdateService.compareVersions('1.2.0', '1.2.0-beta.1'), greaterThan(0));
    });

    test('detects update available from mocked GitHub Releases API', () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), 'https://api.github.com/repos/acme/wa-stats/releases/latest');
        return http.Response(
          jsonEncode({
            'tag_name': 'v1.4.0',
            'name': 'v1.4.0 - Novos gráficos',
            'body': '- Adicionado mapa de calor\n- Melhorias no parser iOS',
            'html_url': 'https://github.com/acme/wa-stats/releases/tag/v1.4.0',
            'published_at': '2026-12-20T12:00:00Z',
            'assets': [
              {
                'name': 'stats-whatsapp-windows.zip',
                'browser_download_url': 'https://github.com/acme/wa-stats/releases/download/v1.4.0/stats-whatsapp-windows.zip',
                'size': 1024000,
              }
            ],
          }),
          200,
        );
      });

      final service = GitHubUpdateService(httpClient: client);
      final result = await service.checkForUpdates(
        repository: 'acme/wa-stats',
        currentVersionOverride: '1.0.0',
      );

      expect(result.status, UpdateStatus.updateAvailable);
      expect(result.hasUpdate, isTrue);
      expect(result.latestRelease?.tagName, 'v1.4.0');
      expect(result.latestRelease?.assets.length, 1);
    });

    test('reports up to date when remote version <= current', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'tag_name': 'v1.0.0',
            'name': 'v1.0.0',
            'body': '',
            'html_url': 'https://github.com/acme/wa-stats/releases/tag/v1.0.0',
          }),
          200,
        );
      });

      final service = GitHubUpdateService(httpClient: client);
      final result = await service.checkForUpdates(
        repository: 'acme/wa-stats',
        currentVersionOverride: '1.0.0',
      );

      expect(result.status, UpdateStatus.upToDate);
      expect(result.hasUpdate, isFalse);
    });

    test('handles offline SocketException cleanly without throwing', () async {
      final client = MockClient((_) async {
        throw const SocketException('No internet');
      });

      final service = GitHubUpdateService(httpClient: client);
      final result = await service.checkForUpdates(
        repository: 'acme/wa-stats',
        currentVersionOverride: '1.0.0',
      );

      expect(result.status, UpdateStatus.offlineOrError);
      expect(result.errorMessage, contains('100% offline'));
    });

    test('validates repository format and empty repo', () async {
      final service = GitHubUpdateService(
        httpClient: MockClient((_) async => http.Response('', 500)),
      );

      final invalid = await service.checkForUpdates(
        repository: 'invalid-repo',
        currentVersionOverride: '0.1.0',
      );
      expect(invalid.status, UpdateStatus.notConfigured);

      final empty = await service.checkForUpdates(
        repository: '   ',
        currentVersionOverride: '0.1.0',
      );
      expect(empty.status, UpdateStatus.notConfigured);
      expect(GitHubUpdateService.isValidRepository('joaopedrov0/stats-whatsapp'), isTrue);
    });

    test('AppUpdaterService.findPlatformAsset selects matching asset for current OS', () {
      const release = ReleaseInfo(
        tagName: 'v0.3.0',
        version: '0.3.0',
        title: 'v0.3.0',
        notes: 'Notas',
        htmlUrl: 'https://github.com/joaopedrov0/stats-whatsapp/releases/tag/v0.3.0',
        publishedAt: null,
        assets: [
          ReleaseAsset(
            name: 'stats-whatsapp-android-v0.3.0.apk',
            downloadUrl: 'https://example.com/app.apk',
            sizeBytes: 25000000,
          ),
          ReleaseAsset(
            name: 'stats-whatsapp-windows-v0.3.0.zip',
            downloadUrl: 'https://example.com/win.zip',
            sizeBytes: 18000000,
          ),
        ],
      );

      final asset = AppUpdaterService.findPlatformAsset(release);
      if (Platform.isWindows) {
        expect(asset?.name, 'stats-whatsapp-windows-v0.3.0.zip');
      } else if (Platform.isAndroid) {
        expect(asset?.name, 'stats-whatsapp-android-v0.3.0.apk');
      }
    });
  });
}

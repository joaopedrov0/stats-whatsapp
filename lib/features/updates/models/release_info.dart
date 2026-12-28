enum UpdateStatus {
  upToDate,
  updateAvailable,
  noReleases,
  notConfigured,
  offlineOrError,
}

class ReleaseAsset {
  const ReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
  });

  final String name;
  final String downloadUrl;
  final int sizeBytes;
}

class ReleaseInfo {
  const ReleaseInfo({
    required this.tagName,
    required this.version,
    required this.title,
    required this.notes,
    required this.htmlUrl,
    required this.publishedAt,
    required this.assets,
  });

  final String tagName;
  final String version;
  final String title;
  final String notes;
  final String htmlUrl;
  final DateTime? publishedAt;
  final List<ReleaseAsset> assets;
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    required this.currentVersion,
    required this.repository,
    this.latestRelease,
    this.errorMessage,
  });

  final UpdateStatus status;
  final String currentVersion;
  final String repository;
  final ReleaseInfo? latestRelease;
  final String? errorMessage;

  bool get hasUpdate => status == UpdateStatus.updateAvailable;
}

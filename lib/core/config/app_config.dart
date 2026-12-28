/// Configurações centrais do aplicativo.
///
/// O aplicativo opera 100% offline. A única chamada de rede permitida
/// é a verificação de novas versões via API pública de Releases do GitHub.
class AppConfig {
  AppConfig._();

  static const String appName = 'WhatsApp Stats';

  /// Repositório padrão no GitHub no formato `owner/repo` usado para verificar
  /// atualizações em `https://api.github.com/repos/{owner}/{repo}/releases/latest`.
  /// Pode ser sobrescrito pelo usuário nas Configurações do aplicativo.
  static const String defaultGithubRepo = 'joaopedrov0/stats-whatsapp';

  static const String prefGithubRepoKey = 'github_releases_repo';
  static const String prefThemeModeKey = 'theme_mode';
  static const String prefDateOrderKey = 'date_order_override';
  static const String prefAutoCheckUpdatesKey = 'auto_check_updates';
}

/// Configuração em tempo de build:
///   flutter run --dart-define=API_BASE=https://api.seudominio.com.br \
///               --dart-define=GOOGLE_SERVER_CLIENT_ID=xxx.apps.googleusercontent.com
class Config {
  static const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://10.0.2.2:3000');
  static const googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
  /// Login falso para desenvolvimento (backend precisa de ALLOW_DEV_LOGIN=true).
  static const devLogin = bool.fromEnvironment('DEV_LOGIN');
  static const appName = 'Pé-Frio';
  static const privacyUrl = String.fromEnvironment('PRIVACY_URL', defaultValue: 'https://pefrio.app/privacidade');
  static const shareLink = String.fromEnvironment('SHARE_LINK', defaultValue: 'https://pefrio.app');
}

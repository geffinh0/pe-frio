import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'api.dart';
import 'config.dart';

/// Estado de login: null = deslogado; Json = o perfil de /me (inclui needs_onboarding).
class AuthNotifier extends AsyncNotifier<Json?> {
  ApiClient get _api => ref.read(apiProvider);

  @override
  Future<Json?> build() async {
    if (await _api.loadToken() == null) return null;
    try {
      return Map<String, dynamic>.from(await _api.get('/me') as Map);
    } on ApiException catch (e) {
      if (e.status == 401) {
        await _api.setToken(null);
        return null;
      }
      rethrow;
    }
  }

  Future<void> _complete(dynamic res) async {
    await _api.setToken((res as Map)['token'] as String);
    // O código de recuperação só vem uma vez (cadastro ou recuperação): guardamos para a tela mostrar.
    final code = res['recovery_code'] as String?;
    if (code != null) ref.read(pendingRecoveryCodeProvider.notifier).state = code;
    state = AsyncData(Map<String, dynamic>.from(await _api.get('/me') as Map));
  }

  /// Entra (ou cria a conta, se [create]) com e-mail e senha.
  Future<void> signInEmail(String email, String password, {required bool create}) async =>
      _complete(await _api.post(create ? '/auth/register' : '/auth/login', {'email': email.trim(), 'password': password}));

  /// "Esqueci a senha" sem e-mail: usa o código de recuperação guardado no cadastro.
  Future<void> recover(String email, String code, String newPassword) async =>
      _complete(await _api.post('/auth/recover', {'email': email.trim(), 'recovery_code': code.trim(), 'new_password': newPassword}));

  /// Troca a senha logado. Outras sessões caem; esta recebe um token novo.
  Future<void> changePassword(String current, String next) async {
    final res = await _api.post('/me/password', {'current_password': current, 'new_password': next}) as Map;
    await _api.setToken(res['token'] as String);
  }

  /// Gera um código de recuperação novo (o antigo deixa de valer) e o exibe.
  Future<void> newRecoveryCode(String password) async {
    final res = await _api.post('/me/recovery-code', {'password': password}) as Map;
    ref.read(pendingRecoveryCodeProvider.notifier).state = res['recovery_code'] as String;
  }

  Future<void> signInGoogle() async {
    final google = GoogleSignIn(
      scopes: const ['email'],
      serverClientId: Config.googleServerClientId.isEmpty ? null : Config.googleServerClientId,
    );
    final account = await google.signIn();
    if (account == null) return; // usuário cancelou
    final idToken = (await account.authentication).idToken;
    if (idToken == null) throw ApiException('Não foi possível entrar com o Google.');
    await _complete(await _api.post('/auth/google', {'idToken': idToken}));
  }

  Future<void> signInApple() async {
    final cred = await SignInWithApple.getAppleIDCredential(scopes: [AppleIDAuthorizationScopes.email]);
    final idToken = cred.identityToken;
    if (idToken == null) throw ApiException('Não foi possível entrar com a Apple.');
    await _complete(await _api.post('/auth/apple', {'idToken': idToken}));
  }

  Future<void> signInDev(String name) async => _complete(await _api.post('/auth/dev', {'name': name}));

  Future<void> reload() async {
    state = AsyncData(Map<String, dynamic>.from(await _api.get('/me') as Map));
  }

  Future<void> signOut() async {
    await _api.setToken(null);
    state = const AsyncData(null);
  }

  static bool get appleAvailable => !kIsWeb && (Platform.isIOS || Platform.isMacOS);
}

final authProvider = AsyncNotifierProvider<AuthNotifier, Json?>(AuthNotifier.new);

/// Código de recuperação recém-gerado, à espera de o usuário confirmar que anotou.
final pendingRecoveryCodeProvider = StateProvider<String?>((ref) => null);

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/auth.dart';
import 'screens/games_screen.dart';
import 'screens/home_screen.dart';
import 'screens/log_screen.dart';
import 'screens/login_screen.dart';
import 'screens/match_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/recover_screen.dart';
import 'screens/rankings_screen.dart';
import 'screens/register.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/user_list_screen.dart';

/// Avisa o go_router quando o login muda, para reavaliar o redirect.
class _AuthListenable extends ChangeNotifier {
  _AuthListenable(Ref ref) {
    ref.listen(authProvider, (_, __) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final listenable = _AuthListenable(ref);
  return GoRouter(
    initialLocation: '/home',
    refreshListenable: listenable,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      if (auth.isLoading) return null;
      final user = auth.value;
      final loc = state.matchedLocation;
      if (user == null) return (loc == '/login' || loc == '/recover') ? null : '/login';
      if (user['needs_onboarding'] == true) return loc == '/onboarding' ? null : '/onboarding';
      if (loc == '/login' || loc == '/recover' || loc == '/onboarding') return '/home';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/recover', builder: (_, __) => const RecoverScreen()),
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _Shell(shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, __) => const HomeScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/games', builder: (_, __) => const GamesScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/rankings', builder: (_, __) => const RankingsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/me', builder: (_, __) => const ProfileScreen())]),
        ],
      ),
      GoRoute(path: '/match/:id', builder: (_, s) => MatchScreen(int.parse(s.pathParameters['id']!))),
      GoRoute(path: '/log/:id', builder: (_, s) => LogScreen(s.pathParameters['id']!)),
      GoRoute(path: '/u/:username', builder: (_, s) => ProfileScreen(username: s.pathParameters['username'])),
      GoRoute(path: '/u/:username/:kind', builder: (_, s) => UserListScreen(username: s.pathParameters['username']!, kind: s.pathParameters['kind']!)),
      GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen()),
      GoRoute(path: '/search', builder: (_, __) => const SearchScreen()),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
    ],
  );
});

/// Cinco abas: Início, Jogos, Registrar (botão central), Rankings, Perfil.
class _Shell extends StatelessWidget {
  const _Shell(this.shell);
  final StatefulNavigationShell shell;

  // índice da barra (0..4) -> ramo (0..3); o 2 é o botão Registrar
  static const _branchOf = [0, 1, -1, 2, 3];

  @override
  Widget build(BuildContext context) {
    final current = shell.currentIndex;
    final barIndex = _branchOf.indexOf(current);
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: barIndex,
        onDestinationSelected: (i) {
          if (i == 2) {
            showRegisterSheet(context);
            return;
          }
          final b = _branchOf[i];
          shell.goBranch(b, initialLocation: b == current);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Início'),
          NavigationDestination(icon: Icon(Icons.sports_soccer_outlined), selectedIcon: Icon(Icons.sports_soccer), label: 'Jogos'),
          NavigationDestination(icon: CircleAvatar(radius: 16, child: Icon(Icons.add)), label: 'Registrar'),
          NavigationDestination(icon: Icon(Icons.leaderboard_outlined), selectedIcon: Icon(Icons.leaderboard), label: 'Rankings'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Perfil'),
        ],
      ),
    );
  }
}

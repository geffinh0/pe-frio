import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/models.dart';
import '../widgets/common.dart';

class UserListScreen extends ConsumerWidget {
  const UserListScreen({super.key, required this.username, required this.kind});
  final String username, kind; // kind: followers | following
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = '/users/$username/$kind?limit=50';
    return Scaffold(
      appBar: AppBar(title: Text(kind == 'followers' ? 'Seguidores' : 'Seguindo')),
      body: AsyncView<dynamic>(ref.watch(getProvider(path)), onRetry: () => ref.invalidate(getProvider(path)), builder: (d) {
        final us = (d as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (us.isEmpty) return const EmptyState('Ninguém por aqui ainda.', icon: Icons.group_outlined);
        return ListView(children: [
          for (final u in us) ListTile(leading: Avatar(UserLite.from(u)), title: Text(UserLite.from(u).name), subtitle: Text('@${u['username']}'), onTap: () => context.push('/u/${u['username']}')),
        ]);
      }),
    );
  }
}

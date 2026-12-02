import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pe_frio/core/api.dart';
import 'package:pe_frio/screens/login_screen.dart';

Widget _app() => ProviderScope(
      overrides: [apiProvider.overrideWithValue(ApiClient())],
      child: const MaterialApp(home: LoginScreen()),
    );

void main() {
  testWidgets('login valida e-mail e senha antes de chamar a API', (tester) async {
    await tester.pumpWidget(_app());
    expect(find.text('Entrar'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pump();
    expect(find.text('Digite um e-mail válido.'), findsOneWidget);
    expect(find.text('A senha precisa ter pelo menos 8 caracteres.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'zeca@exemplo.com');
    await tester.enterText(find.byType(TextFormField).last, 'curta');
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pump();
    expect(find.text('Digite um e-mail válido.'), findsNothing);
    expect(find.text('A senha precisa ter pelo menos 8 caracteres.'), findsOneWidget);
  });

  testWidgets('alterna entre entrar e criar conta', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('Ainda não tenho conta. Criar'));
    await tester.pump();
    expect(find.widgetWithText(FilledButton, 'Criar conta'), findsOneWidget);
    expect(find.text('Mínimo de 8 caracteres.'), findsOneWidget);
    await tester.tap(find.text('Já tenho conta. Entrar'));
    await tester.pump();
    expect(find.widgetWithText(FilledButton, 'Entrar'), findsOneWidget);
  });
}

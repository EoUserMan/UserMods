import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usermods/main.dart';
import 'package:usermods/panel_page.dart';
import 'package:usermods/settings_page.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('UserMods opens with the panel and existing navigation', (tester) async {
    await tester.pumpWidget(const UserModsApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('USERMODS'), findsOneWidget);
    expect(find.text('Painel UserMods'), findsWidgets);
    expect(find.text('Perfis'), findsWidgets);
    expect(find.text('Mods'), findsWidgets);
    expect(find.text('Jogar'), findsWidgets);
    expect(find.text('Optimizar'), findsWidgets);
    expect(find.text('Logs'), findsWidgets);
    expect(find.text('Início'), findsNothing);
  });

  testWidgets('settings page displays 50 preferences and Jogar Comigo shortcut', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pumpAndSettle();

    expect(find.text('50 ajustes + sala'), findsOneWidget);
    expect(find.text('Notificar quando EoUser abrir sala'), findsOneWidget);
    expect(find.text('JOGAR COMIGO'), findsOneWidget);
  });

  testWidgets('game control panel starts in automatic keyboard and mouse mode', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: UserModsPanelPage()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('TECLADO E MOUSE'), findsOneWidget);
    expect(find.text('Auto'), findsOneWidget);
  });
}

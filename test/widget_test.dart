import 'package:flutter_test/flutter_test.dart';
import 'package:usermods/main.dart';

void main() {
  testWidgets('UserMods opens with the redesigned main navigation', (tester) async {
    await tester.pumpWidget(const UserModsApp());

    expect(find.text('USERMODS'), findsOneWidget);
    expect(find.text('Perfis'), findsWidgets);
    expect(find.text('Mods'), findsOneWidget);
    expect(find.text('Optimizar'), findsOneWidget);
    expect(find.text('Logs'), findsOneWidget);
    expect(find.text('Início'), findsNothing);
  });
}

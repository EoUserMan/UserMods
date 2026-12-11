import 'package:flutter_test/flutter_test.dart';
import 'package:usermods/main.dart';

void main() {
  testWidgets('UserMods opens its home screen', (tester) async {
    await tester.pumpWidget(const UserModsApp());
    expect(find.text('SUA CENTRAL DE MODS'), findsOneWidget);
    expect(find.text('OnePlayer'), findsOneWidget);
    expect(find.text('Color'), findsOneWidget);
  });
}

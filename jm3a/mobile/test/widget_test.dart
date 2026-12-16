// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jm3a/api.dart';
import 'package:jm3a/customer.dart';
import 'package:jm3a/design.dart';
import 'package:jm3a/main.dart';
import 'package:jm3a/operations.dart';

class DemoApi extends Api {
  @override
  Future<void> login(String user, String password) async {
    if (password != 'test') throw const ApiError('Refusé');
    profile = {
      'given_name': user == 'admin' ? 'Opérations' : 'Nadia',
      'realm_access': {
        'roles': [user == 'admin' ? 'ADMIN' : 'CUSTOMER'],
      },
    };
  }
}

void main() {
  test('Montants et saisie en centimes', () {
    expect(cash(501), '5,01 DH');
    expect(cash(1500), '15 DH');
    expect(toCents('15,01'), 1501);
    expect(toCents('15,003'), -1);
    expect(toCents('-1'), -1);
  });

  testWidgets('Connexion de démonstration par rôle', (tester) async {
    final api = DemoApi();
    bool signedIn = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: jmTheme(),
        home: Login(api: api, onLogin: () => signedIn = true),
      ),
    );
    expect(find.text('Admin'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'admin');
    await tester.enterText(find.byType(TextField).last, 'test');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(signedIn, isTrue);
    expect(api.role, 'ADMIN');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Un créneau affiche le minimum et le plafond', (tester) async {
    bool opened = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: jmTheme(),
        home: Scaffold(
          body: SlotTile(
            slot: {
              'merchant_name': 'Épicerie Amal',
              'point': 'Entrée de la résidence',
              'joined': 2,
              'minimum': 3,
              'max_fee': 501,
              'handoff_at': '2026-12-09T18:00:00Z',
            },
            onOpen: () => opened = true,
          ),
        ),
      ),
    );
    expect(find.text('Encore 1 panier pour confirmer'), findsOneWidget);
    expect(find.text('5,01 DH / panier'), findsOneWidget);
    await tester.tap(find.text('Voir le créneau'));
    expect(opened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Le marqueur suit la simulation sans débordement', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(340, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: RouteVisual(progress: 0, simulated: true)),
      ),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: RouteVisual(progress: 100, simulated: true)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Simulation · trajet indicatif'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

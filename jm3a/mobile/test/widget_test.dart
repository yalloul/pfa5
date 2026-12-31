// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jm3a/api.dart';
import 'package:jm3a/geo.dart';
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
  testWidgets('Quartier sur grand écran et ancienne remise Amal', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1680, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: jmTheme(),
        home: Scaffold(
          body: ListView(
            children: [
              const FeatureHero(name: 'Nadia'),
              Locate(changed: (_) {}),
              const DeliveryMap(
                tiles: false,
                data: {
                  'point': 'Entrée de la résidence Amal · Tabriquet, Salé',
                  'state': 'ASSIGNED',
                  'prepared': false,
                },
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Détecter mon quartier'), findsOneWidget);
    expect(find.textContaining('Repère approximatif'), findsOneWidget);
    expect(find.textContaining('préparer les sacs'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Quartier et coordonnées invalides', () {
    expect(district({'city': 'Salé', 'suburb': 'Tabriquet'}), 'Tabriquet');
    expect(district({}), 'Quartier inconnu');
    expect(destination({'drop_lat': 91, 'drop_lon': 0}), isNull);
    expect(destination({'drop_lat': 34}), isNull);
  });
  test('OSRM utilise longitude puis latitude', () {
    final r = parseRoad({
      'routes': [
        {
          'geometry': {
            'coordinates': [
              [-6.81, 34.04],
              [-6.82, 34.05],
            ],
          },
          'distance': 1900,
          'duration': 360,
        },
      ],
    });
    expect(r.points.first.latitude, 34.04);
    expect(r.points.last.longitude, -6.82);
    expect(distanceLabel(r.meters), '1.9 km');
    expect(r.seconds, 360);
  });
  test('Bilan livreur hors simulations et remises partielles', () {
    final job = <String, dynamic>{
      'state': 'FINISHED',
      'bags': 3,
      'delivered': 3,
      'elapsed_seconds': 125,
      'simulated': false,
      'trip_fee': 1500,
    };
    final result = courierSummary([
      job,
      {...job, 'simulated': true},
      {...job, 'delivered': 1},
      {...job, 'state': 'ASSIGNED'},
    ]);
    expect(result, contains('15 DH'));
    expect(result, contains('2 min 5 s'));
    expect(result, contains('Paniers remis · 3'));
  });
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
        home: Scaffold(
          body: DeliveryMap(
            tiles: false,
            data: {
              'simulated': true,
              'planned_route': [
                {'point_lat': 34.0, 'point_lon': -6.8},
                {'point_lat': 34.1, 'point_lon': -6.8},
              ],
              'latitude': 34.0,
              'longitude': -6.8,
              'drop_lat': 34.1,
              'drop_lon': -6.8,
            },
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DeliveryMap(
            tiles: false,
            data: {
              'simulated': true,
              'planned_route': [
                {'point_lat': 34.0, 'point_lon': -6.8},
                {'point_lat': 34.1, 'point_lon': -6.8},
              ],
              'latitude': 34.1,
              'longitude': -6.8,
              'drop_lat': 34.1,
              'drop_lon': -6.8,
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Simulation · trajet indicatif'), findsOneWidget);
    expect(find.text('🏍️'), findsOneWidget);
    expect(find.text('Bleu · parcours de la simulation'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

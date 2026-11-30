import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rx_care/api.dart';
import 'package:rx_care/models.dart';
import 'package:rx_care/screens/patient/resultats_ordonnance_screen.dart';
import 'package:rx_care/session.dart';
import 'package:rx_care/theme.dart';
import 'package:rx_care/widgets/connexion.dart';

/// Écrans clés des diagrammes de séquence, avec un serveur simulé.

http.Response _json(Object corps, [int statut = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(corps)),
  statut,
  headers: {'content-type': 'application/json'},
);

void _serveur(Map<String, http.Response Function(http.Request)> routes) {
  api = Api(
    baseUrl: 'http://test',
    client: MockClient((r) async {
      final route = routes['${r.method} ${r.url.path}'];
      return route == null ? _json({'detail': 'inconnu'}, 404) : route(r);
    }),
  );
}

Widget _app(Widget enfant) => MaterialApp(theme: themeRxCare(), home: enfant);

void _telephone(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const _metformine = {
  'id': 'metformine-850',
  'nom': 'Metformine',
  'dosage': '850 mg',
  'forme': 'comprimé',
};
const _insuline = {
  'id': 'insuline-glargine-100',
  'nom': 'Insuline glargine',
  'dosage': '100 UI/mL',
  'forme': 'stylo prérempli',
};
const _officine = {
  'id': 'ph-1',
  'nom': 'Pharmacie Ibn Sina',
  'adresse': 'Raoued, Ariana',
  'lat': 36.94,
  'lng': 10.18,
  'ouverte': true,
  'niveau_stock': 'disponible',
  'distance_km': 0.4,
};

void main() {
  setUp(() => session.reinitialiserPourTests());

  testWidgets('DS1 : code faux, « Renvoyer le code », puis compte créé', (
    tester,
  ) async {
    _telephone(tester);
    var envois = 0;
    _serveur({
      'POST /api/auth/code': (_) {
        envois++;
        return _json({'telephone': '22123456', 'code_demo': '123456'});
      },
      'POST /api/auth/code/verifier': (r) =>
          (jsonDecode(r.body) as Map)['code'] == '123456'
          ? _json({'verification': 'ok'})
          : _json({'detail': 'Code incorrect'}, 400),
      'POST /api/auth/inscription': (r) {
        final corps = jsonDecode(r.body) as Map;
        expect(corps['prenom'], 'Sami');
        expect(corps['verification'], 'ok');
        return _json({
          'jeton': 'j',
          'prenom': 'Sami',
          'telephone': '22 ••• 456',
        }, 201);
      },
    });
    await tester.pumpWidget(
      _app(const Scaffold(body: FeuillePatient(inscription: true))),
    );

    await tester.enterText(find.byType(TextField), '22123456');
    await tester.tap(find.text('Recevoir le code'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '000000');
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    expect(find.text('Code incorrect'), findsOneWidget);

    await tester.tap(find.text('Renvoyer le code'));
    await tester.pumpAndSettle();
    expect(envois, 2);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Sami');
    await tester.enterText(find.byType(TextField).last, 'motdepasse1');
    await tester.tap(find.text('Créer mon compte'));
    await tester.pumpAndSettle();
    expect(session.patientConnecte, isTrue);
    expect(session.prenomPatient, 'Sami');
    session.deconnecterPatient();
  });

  testWidgets('DS2 : « Identifiants incorrects »', (tester) async {
    _telephone(tester);
    _serveur({
      'POST /api/auth/connexion': (_) =>
          _json({'detail': 'Identifiants incorrects'}, 401),
    });
    await tester.pumpWidget(_app(const Scaffold(body: FeuillePatient())));
    await tester.enterText(find.byType(TextField).first, '22123456');
    await tester.enterText(find.byType(TextField).last, 'mauvais-passe');
    await tester.tap(find.widgetWithText(FilledButton, 'Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Identifiants incorrects'), findsOneWidget);
    expect(session.patientConnecte, isFalse);
  });

  testWidgets('DS3 : trouvés en partie, le manquant est en rupture et on '
      'peut être alerté sans compte', (tester) async {
    _telephone(tester);
    Map<String, Object?>? alerte;
    _serveur({
      'GET /api/recherche/ordonnance': (r) {
        expect(r.url.queryParametersAll['medicament_id'], hasLength(2));
        return _json({
          'delegation': 'raoued',
          'niveau': 1,
          'niveau_max': 4,
          'zone': 'Raoued',
          'zone_suivante': 'Gouvernorat de l\'Ariana',
          'cas': 'partiel',
          'officines_completes': <Object>[],
          'medicaments': [
            {
              'medicament': _metformine,
              'pharmacies': [_officine],
            },
            {'medicament': _insuline, 'pharmacies': <Object>[]},
          ],
        });
      },
      'POST /api/alertes': (r) {
        expect(r.headers.containsKey('Authorization'), isFalse);
        expect(r.headers['X-Appareil'], session.jetonAppareil);
        alerte = jsonDecode(r.body) as Map<String, Object?>;
        return _json({
          'id': 'a1',
          'medicament': _insuline,
          'delegation': 'raoued',
          'niveau': 1,
          'zone': 'Raoued',
          'profil_id': 'moi',
          'profil_nom': 'Moi',
        }, 201);
      },
    });
    final ordonnance = Ordonnance('o1', [
      LigneOrdonnance(Medicament.fromJson(_metformine), 2),
      LigneOrdonnance(Medicament.fromJson(_insuline), 1),
    ]);
    await tester.pumpWidget(
      _app(
        ResultatsOrdonnanceScreen(ordonnance: ordonnance, delegation: 'raoued'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rupture'), findsOneWidget);
    expect(find.text('Pharmacie Ibn Sina'), findsOneWidget);
    expect(find.text('Élargir la zone pour les manquants'), findsOneWidget);
    await tester.ensureVisible(find.text('M\'alerter'));
    await tester.tap(find.text('M\'alerter'));
    await tester.pump();
    expect(alerte!['medicament_id'], 'insuline-glargine-100');
  });

  test('DS4 : un refus « indisponible » est reconnu', () async {
    _serveur({
      'GET /api/moi': (_) => _json({}),
      'POST /api/reservations/x/annuler': (_) => _json({
        'detail': {'indisponible': true, 'message': 'Pharmacie fermée'},
      }, 409),
    });
    await expectLater(
      api.annuler('x'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.indisponible, 'indisponible', isTrue)
            .having((e) => e.message, 'message', 'Pharmacie fermée'),
      ),
    );
  });

  test('DS8 : sans réponse en 15 min, la pharmacie suivante est proposée', () {
    Reservation lire(String statut, bool sansReponse) => Reservation.fromJson({
      'id': '1',
      'statut': statut,
      'sans_reponse': sansReponse,
      'medicament': _metformine,
      'quantite': 1,
      'cree_le': '2026-11-10T09:00:00+00:00',
      'limite_confirmation': '2026-11-10T09:15:00+00:00',
    });
    expect(lire('annulee', true).echec, isTrue);
    expect(lire('annulee', false).echec, isFalse);
    expect(lire('refusee', false).echec, isTrue);
    expect(lire('expiree', false).echec, isFalse);
  });
}

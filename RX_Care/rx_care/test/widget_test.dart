import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rx_care/api.dart';
import 'package:rx_care/commun.dart';
import 'package:rx_care/main.dart';
import 'package:rx_care/patient/accueil.dart';
import 'package:rx_care/connexion.dart';
import 'package:rx_care/pharmacien/repondre.dart';
import 'package:rx_care/patient/recherche.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response json(Object corps, [int statut = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(corps)), statut);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await api.initialiser();
  });

  testWidgets("L'accueil propose les deux espaces", (tester) async {
    // écran de téléphone (411 × 914), pas la fenêtre de test 800 × 600
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const RxCareApp());
    expect(find.text('RX Care'), findsOneWidget);
    expect(find.text('Je suis patient'), findsOneWidget);
    expect(find.text('Je suis pharmacien'), findsOneWidget);
  });

  testWidgets('Une ligne peu lisible doit être confirmée avant de continuer', (tester) async {
    final lignes = [LigneDemande(medicamentId: 'a', nom: 'Ventoline 100 µg', prescrite: 1, aVerifier: true)];
    await tester.pumpWidget(MaterialApp(home: VerifierOrdonnance(lignes)));
    FilledButton continuer() => tester.widget(find.widgetWithText(FilledButton, 'Continuer'));
    expect(continuer().onPressed, isNull);
    await tester.tap(find.text('Confirmer cette ligne'));
    await tester.pump();
    expect(continuer().onPressed, isNotNull);
  });

  testWidgets('Une ligne indisponible transforme la confirmation en refus', (tester) async {
    final r = {
      '_id': 'abcd1234',
      'etat': 'EN_ATTENTE',
      'creeeLe': '2026-12-03T10:00:00',
      'reponseAvant': '2026-12-03T10:15:00',
      'lignes': [
        {'medicament': 'Amlor 5 mg', 'quantite': 1}
      ],
    };
    String? appel, corps;
    api.client = MockClient((q) async {
      appel = q.url.path;
      corps = q.body;
      return json({});
    });
    await api.ouvrirSession(Role.pharmacien, 'j', 'P');
    await tester.pumpWidget(MaterialApp(
      theme: themeRxCare(),
      home: Builder(
        builder: (c) => Scaffold(
          body: TextButton(
              onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => RepondreDemande(r))),
              child: const Text('ouvrir')),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmer la réservation'), findsOneWidget);
    await tester.tap(find.text('✕ Indisponible'));
    await tester.pumpAndSettle();
    final refus = find.text('Refuser · 0 sur 1 disponibles');
    await tester.ensureVisible(refus);
    await tester.pumpAndSettle();
    await tester.tap(refus);
    await tester.pumpAndSettle();
    expect(appel, '/reservations/abcd1234/refuser');
    expect(jsonDecode(corps!), {'motif': 'Indisponible : Amlor 5 mg'});
  });

  testWidgets('Création de compte : informations, code SMS, puis bienvenue', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final appels = <String, Object?>{};
    api.client = MockClient((q) async {
      appels[q.url.path] = q.body.isEmpty ? null : jsonDecode(q.body);
      return switch (q.url.path) {
        '/zones' => json([]),
        '/auth/code' => json({'envoye': true}),
        '/auth/verifier' => json({'prenomRequis': true, 'jetonInscription': 'J'}),
        '/auth/compte' => json({
            'jeton': 'T',
            'patient': {'id': 'p', 'prenom': 'Amel'}
          }),
        _ => json({}, 404),
      };
    });
    await tester.pumpWidget(MaterialApp(theme: themeRxCare(), home: const InscriptionPatient()));
    await tester.enterText(find.widgetWithText(TextField, 'Prénom'), 'Amel');
    await tester.enterText(find.widgetWithText(TextField, 'Numéro de téléphone'), '22418412');

    // conditions non acceptées : aucun SMS
    await tester.tap(find.text('Recevoir le code'));
    await tester.pump();
    expect(appels.containsKey('/auth/code'), isFalse);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Recevoir le code'));
    await tester.pumpAndSettle();
    expect(appels['/auth/code'], {'telephone': '+21622418412'});
    expect(find.text('Entrez le code reçu par SMS'), findsOneWidget);

    // le 6e chiffre lance la vérification, puis la création du compte avec le prénom saisi
    await tester.enterText(find.widgetWithText(TextField, 'Code reçu'), '123456');
    await tester.pumpAndSettle();
    expect(appels['/auth/verifier'], {'telephone': '+21622418412', 'code': '123456'});
    expect(appels['/auth/compte'], {'jetonInscription': 'J', 'prenom': 'Amel'});
    expect(api.connecte(Role.patient), isTrue);
    expect(find.text('Bienvenue Amel !'), findsOneWidget);
  });

  test('Ouverture d\'une officine', () {
    final horaires = [
      {'jourSemaine': 4, 'ouverture': '08:00', 'fermeture': '20:00'}
    ];
    expect(ouvertureOfficine(horaires, DateTime(2026, 12, 3, 12)).ouverte, isTrue);
    expect(ouvertureOfficine(horaires, DateTime(2026, 12, 3, 20)).ouverte, isFalse);
    expect(ouvertureOfficine(horaires, DateTime(2026, 12, 6, 12)).ouverte, isFalse);
  });

  test('La zone s\'élargit puis s\'arrête', () {
    expect(const Zone.gps(36.9, 10.1).elargie()!.rayonKm, 10);
    expect(const Zone.gps(36.9, 10.1, 50).elargie(), isNull);
    expect(const Zone.manuelle('Ariana', 'Raoued').elargie()!.query, {'gouvernorat': 'Ariana'});
    expect(const Zone.manuelle('Ariana').elargie(), isNull);
  });

  test('Les dates du serveur sont en UTC', () {
    final maintenant = DateTime.utc(2026, 12, 3, 10, 0);
    expect(tempsRestant('2026-12-03T10:14:00', maintenant), '14 min');
    expect(tempsRestant('2026-12-03T11:05:00', maintenant), '1 h 05');
    expect(tempsRestant('2026-12-03T09:59:00', maintenant), 'délai dépassé');
  });

  test('Une session expirée est fermée et le motif du serveur est affiché', () async {
    await api.ouvrirSession(Role.patient, 'vieux', 'Amel');
    api.client = MockClient((_) async => json({'detail': 'jeton expiré'}, 401));
    await expectLater(api.get('/reservations/moi', role: Role.patient),
        throwsA(isA<ApiErreur>().having((e) => e.message, 'message', 'jeton expiré')));
    expect(api.connecte(Role.patient), isFalse);
  });
}

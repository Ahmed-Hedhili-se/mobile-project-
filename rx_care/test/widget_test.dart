import 'package:flutter_test/flutter_test.dart';
import 'package:rx_care/format.dart';
import 'package:rx_care/main.dart';
import 'package:rx_care/models.dart';
import 'package:rx_care/session.dart';

void main() {
  setUp(() => session.reinitialiserPourTests());

  testWidgets("L'accueil propose les deux parcours et le choix de la langue", (tester) async {
    await tester.pumpWidget(const RxCareApp());

    expect(find.text('RX Care'), findsOneWidget);
    expect(find.text('Je cherche un médicament'), findsOneWidget);
    expect(find.text('Je suis pharmacien'), findsOneWidget);
    expect(find.text('العربية'), findsOneWidget);

    await tester.tap(find.text('العربية'));
    await tester.pump();
    expect(session.langue, 'ar');
    expect(find.text('Je suis pharmacien'), findsNothing);
    session.changerLangue('fr');
  });

  test('Lecture d\'une réservation confirmée', () {
    final r = Reservation.fromJson({
      'id': '6730',
      'statut': 'confirmee',
      'medicament': {'id': 'metformine-850', 'nom': 'Metformine', 'dosage': '850 mg', 'forme': 'comprimé'},
      'quantite': 2,
      'avec_ordonnance': true,
      'cree_le': '2026-11-10T09:00:00+00:00',
      'limite_confirmation': '2026-11-10T09:15:00+00:00',
      'limite_retrait': '2026-11-10T11:05:00+00:00',
      'code': 'K7M2QX',
      'qr': 'RXCARE:K7M2QX',
      'profil_id': 'papa',
      'profil_nom': 'Papa',
      'pharmacie': {
        'id': 'ph-ariana-ville-1',
        'nom': 'Pharmacie Ibn Sina',
        'adresse': 'Ariana Ville, Ariana',
        'lat': 36.86,
        'lng': 10.19,
        'de_garde': false,
        'ouverte': true,
        'en_pause': false,
      },
    });
    expect(r.active, isTrue);
    expect(r.medicament.libelle, 'Metformine 850 mg');
    expect(r.pharmacie!.nom, 'Pharmacie Ibn Sina');
  });

  test('Formats', () {
    final maintenant = DateTime(2026, 11, 10, 12);
    expect(ilYa(maintenant.subtract(const Duration(minutes: 5)), maintenant: maintenant), 'il y a 5 min');
    expect(distance(0.4), '400 m');
    expect(distance(2.35), '2,4 km');
    expect(compteARebours(const Duration(minutes: 14, seconds: 5)), '14:05');
    expect(compteARebours(const Duration(hours: 1, minutes: 7)), '1 h 07');
    expect(boites(2), '2 boîtes');
  });
}

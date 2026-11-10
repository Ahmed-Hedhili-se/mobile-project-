import 'package:flutter_test/flutter_test.dart';
import 'package:rx_care/format.dart';
import 'package:rx_care/main.dart';
import 'package:rx_care/models.dart';

void main() {
  testWidgets("L'accueil propose les deux parcours", (tester) async {
    await tester.pumpWidget(const RxCareApp());

    expect(find.text('RX Care'), findsOneWidget);
    expect(find.text('Je cherche un médicament'), findsOneWidget);
    expect(find.text('Je suis pharmacien'), findsOneWidget);
  });

  test('Lecture d\'une demande renvoyée par l\'API', () {
    final demande = Demande.fromJson({
      'id': '6730',
      'medicament': {
        'id': 'metformine-850',
        'nom': 'Metformine',
        'dosage': '850 mg',
        'forme': 'comprimé',
      },
      'niveau': 1,
      'niveau_max': 4,
      'zone': 'Ariana Ville',
      'zone_suivante': "Gouvernorat de l'Ariana",
      'pharmacies_contactees': 3,
      'reponses': {'total': 1, 'disponible': 1, 'partiel': 0, 'non': 0},
      'disponibilites': [
        {
          'pharmacie_id': 'ph-ariana-ville-1',
          'pharmacie_nom': 'Pharmacie Ibn Sina',
          'adresse': 'Ariana Ville, Ariana',
          'statut': 'disponible',
          'confirme_le': '2026-11-10T18:00:00.123456+00:00',
          'distance_km': 0.4,
        },
      ],
    });

    expect(demande.medicament.libelle, 'Metformine 850 mg');
    expect(demande.peutElargir, isTrue);
    expect(demande.disponibilites.single.distanceKm, 0.4);
  });

  test('Formats français', () {
    final maintenant = DateTime(2026, 11, 10, 12);
    expect(
      ilYa(
        maintenant.subtract(const Duration(minutes: 5)),
        maintenant: maintenant,
      ),
      'il y a 5 min',
    );
    expect(distance(0.4), '400 m');
    expect(distance(2.35), '2,4 km');
    expect(pluriel(3, 'patient'), '3 patients');
  });
}

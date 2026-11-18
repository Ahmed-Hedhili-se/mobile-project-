/// Petites fonctions d'affichage (français ou arabe selon la langue choisie).
library;

import 'i18n.dart';
import 'models.dart';

String ilYa(DateTime date, {DateTime? maintenant}) {
  final ecart = (maintenant ?? DateTime.now()).difference(date);
  if (ecart.inMinutes < 1) return tr('à l\'instant');
  if (ecart.inMinutes < 60) {
    return trf('il y a {n} min', {'n': ecart.inMinutes});
  }
  if (ecart.inHours < 24) return trf('il y a {n} h', {'n': ecart.inHours});
  return trf('il y a {n} j', {'n': ecart.inDays});
}

String heure(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// « 14:32 » restant, ou « 1 h 05 » au-delà d'une heure.
String compteARebours(Duration reste) {
  if (reste.isNegative) return '0:00';
  final h = reste.inHours;
  final m = reste.inMinutes % 60;
  final s = reste.inSeconds % 60;
  if (h > 0) return '$h h ${m.toString().padLeft(2, '0')}';
  return '$m:${s.toString().padLeft(2, '0')}';
}

String distance(double km) => km < 1
    ? '${(km * 1000).round()} m'
    : '${km.toStringAsFixed(1).replaceAll('.', ',')} km';

String pluriel(int n, String singulier, [String? pluralForm]) =>
    '$n ${n > 1 ? (pluralForm ?? '${singulier}s') : singulier}';

String boites(int n) => n > 1 ? trf('{n} boîtes', {'n': n}) : tr('1 boîte');

String niveauTexte(String? niveau) => switch (niveau) {
  'disponible' => tr('Disponible'),
  'peu' => tr('Peu de stock'),
  'rupture' => tr('Rupture'),
  _ => tr('Stock inconnu'),
};

String statutTexte(String statut) => switch (statut) {
  'en_attente' => tr('En attente de la pharmacie'),
  'confirmee' => tr('Confirmée, à retirer'),
  'cloturee' => tr('Récupérée'),
  'refusee' => tr('Refusée'),
  'annulee' => tr('Annulée'),
  'expiree' => tr('Expirée'),
  _ => statut,
};

String horairesTexte(Pharmacie p) => p.deGarde
    ? tr('De garde aujourd\'hui, jour et nuit')
    : trf('{o} – {f}, du lundi au samedi', {
        'o': p.ouverture,
        'f': p.fermeture,
      });

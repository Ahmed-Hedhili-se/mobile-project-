/// Petites fonctions d'affichage en français.
library;

String ilYa(DateTime date, {DateTime? maintenant}) {
  final ecart = (maintenant ?? DateTime.now()).difference(date);
  if (ecart.inMinutes < 1) return 'à l\'instant';
  if (ecart.inMinutes < 60) return 'il y a ${ecart.inMinutes} min';
  if (ecart.inHours < 24) return 'il y a ${ecart.inHours} h';
  return 'il y a ${ecart.inDays} j';
}

String resteVisible(DateTime expiration, {DateTime? maintenant}) {
  final reste = expiration.difference(maintenant ?? DateTime.now());
  if (reste.inHours >= 1) return 'visible encore ${reste.inHours} h';
  if (reste.inMinutes >= 1) return 'visible encore ${reste.inMinutes} min';
  return 'expire bientôt';
}

String distance(double km) => km < 1
    ? '${(km * 1000).round()} m'
    : '${km.toStringAsFixed(1).replaceAll('.', ',')} km';

String pluriel(int n, String singulier, [String? pluralForm]) =>
    '$n ${n > 1 ? (pluralForm ?? '${singulier}s') : singulier}';

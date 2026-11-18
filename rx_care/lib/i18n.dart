/// Traduction français → arabe.
///
/// Le texte français sert de clé : `tr('Réserver')`. Sans traduction, le français s'affiche.
/// Les variables s'écrivent entre accolades : `trf('Au plus {n} boîtes', {'n': 2})`.
library;

import 'i18n_ar.dart';
import 'session.dart';

String tr(String fr) {
  if (session.langue != 'ar') return fr;
  return arabe[fr] ?? fr;
}

String trf(String fr, Map<String, Object> valeurs) {
  var texte = tr(fr);
  valeurs.forEach(
    (cle, valeur) => texte = texte.replaceAll('{$cle}', '$valeur'),
  );
  return texte;
}

bool get enArabe => session.langue == 'ar';

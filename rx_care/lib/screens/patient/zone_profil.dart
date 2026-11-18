import 'package:flutter/material.dart';

import '../../i18n.dart';
import '../../session.dart';
import '../../widgets/selecteur_zone.dart';

/// Délégation où chercher pour le profil actif. Si le profil n'en a pas, on la demande
/// une fois et on l'enregistre dans le profil.
Future<String?> delegationPourRecherche(BuildContext context) async {
  final p = session.profilActif;
  if (p.aUneZone) return p.delegation;
  final z = await choisirZone(
    context,
    titre: trf('Où chercher pour {p} ?', {'p': tr(p.nom)}),
  );
  if (z == null) return null;
  enregistrerZone(p, z);
  return z.delegation.code;
}

void enregistrerZone(Profil p, ZoneChoisie z) {
  p
    ..gouvernorat = z.gouvernorat.code
    ..gouvernoratNom = z.gouvernorat.nom
    ..delegation = z.delegation.code
    ..delegationNom = z.delegation.nom;
  session.enregistrerProfil(p);
}

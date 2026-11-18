import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../format.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';

Uri lienItineraire(Pharmacie p) => Uri.parse(
  'https://www.google.com/maps/dir/?api=1&destination=${p.lat},${p.lng}',
);

Future<void> ouvrirLien(BuildContext context, Uri lien) async {
  try {
    final ok = await launchUrl(lien, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      afficherMessage(
        context,
        tr('Impossible d\'ouvrir le lien sur cet appareil.'),
        erreur: true,
      );
    }
  } catch (_) {
    if (context.mounted) {
      afficherMessage(
        context,
        tr('Impossible d\'ouvrir le lien sur cet appareil.'),
        erreur: true,
      );
    }
  }
}

/// Fiche d'une officine : stock, horaires, garde, itinéraire, appel.
Future<void> afficherPharmacie(
  BuildContext context,
  Pharmacie p, {
  Medicament? medicament,
  VoidCallback? onReserver,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            p.nom,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            '${p.adresse}${p.distanceKm != null ? ' · ${distance(p.distanceKm!)}' : ''}',
            style: const TextStyle(color: texteDoux),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (p.niveauStock != null) PastilleStatut(p.niveauStock!),
              if (p.deGarde)
                Etiquette(
                  tr('De garde'),
                  couleur: encre,
                  icone: Icons.nightlight_round,
                ),
              Etiquette(
                p.ouverte ? tr('Ouverte maintenant') : tr('Fermée maintenant'),
                couleur: p.ouverte ? vertCroix : texteDoux,
                icone: Icons.schedule_rounded,
              ),
              if (p.enPause)
                Etiquette(tr('Réservations en pause'), couleur: ambrePartiel),
            ],
          ),
          const SizedBox(height: 14),
          _Ligne(Icons.schedule_rounded, horairesTexte(p)),
          if (medicament != null && p.stockMajLe != null)
            _Ligne(
              Icons.sync_rounded,
              trf('Stock de {m} lu dans le logiciel de l\'officine {t}', {
                'm': medicament.libelle,
                't': ilYa(p.stockMajLe!),
              }),
            ),
          _Ligne(
            Icons.payments_outlined,
            tr('Paiement au comptoir, au retrait.'),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => ouvrirLien(context, lienItineraire(p)),
                  icon: const Icon(Icons.directions_rounded),
                  label: Text(tr('Itinéraire')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () =>
                      ouvrirLien(context, Uri.parse('tel:${p.telephone}')),
                  icon: const Icon(Icons.call_outlined),
                  label: Text(tr('Appeler')),
                ),
              ),
            ],
          ),
          if (onReserver != null) ...[
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                onReserver();
              },
              child: Text(tr('Réserver ici pour 2 h')),
            ),
          ],
        ],
      ),
    ),
  );
}

class _Ligne extends StatelessWidget {
  const _Ligne(this.icone, this.texte);

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icone, size: 18, color: texteDoux),
        const SizedBox(width: 10),
        Expanded(child: Text(texte)),
      ],
    ),
  );
}

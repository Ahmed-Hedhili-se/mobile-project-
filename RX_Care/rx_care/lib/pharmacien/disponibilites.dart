/// E13 · Disponibilités : ce que les patients voient, avec retrait et republication.
library;

import 'package:flutter/material.dart';

import '../api.dart';
import '../commun.dart';
import '../widgets/design.dart';
import '../langue.dart';

class Disponibilites extends StatelessWidget {
  const Disponibilites({super.key});

  Future<void> _changer(BuildContext context, Map s, bool afficher) async {
    if (!afficher) {
      final oui = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const IconeTuile(Icons.inventory_2_outlined, couleur: orange),
              const SizedBox(height: 12),
              Text(tr('Retirer « {nom} » ?', {'nom': s['medicament']}), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(tr('Les patients verront ce médicament en rupture chez vous. Les réservations en cours restent valables. Vous pourrez le republier.')),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.white),
                onPressed: () => Navigator.pop(context, true),
                child: Text(tr('Confirmer le retrait')),
              ),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Annuler'))),
            ]),
          ),
        ),
      );
      if (oui != true) return;
    }
    await api.post('/officine/stocks/${s['medicamentId']}/affichage', role: Role.pharmacien, corps: {'affiche': afficher});
  }

  @override
  Widget build(BuildContext context) => Chargeur<List>(
        charger: () async => await api.get('/officine/stocks', role: Role.pharmacien) as List,
        periode: const Duration(seconds: 30),
        construire: (context, stocks, recharger) => [
          GrandTitre(tr('Disponibilités')),
          Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(tr('Ce que les patients voient. Les quantités viennent de votre logiciel d\'officine.'))),
          if (stocks.isEmpty) Text(tr('Aucun stock synchronisé pour le moment.')),
          for (final s in stocks)
            Card(
              key: ValueKey(s['medicamentId']),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(s['medicament'], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                    if (s['masque'])
                      Pastille(tr('Retiré'), orange)
                    else if (s['disponible'] > 0)
                      Pastille(tr('Affiché'), vert)
                    else
                      Pastille(tr('Rupture'), ambre),
                  ]),
                  const SizedBox(height: 4),
                  Text(tr('{n} boîte(s) · {r} recherche(s) en 24 h · synchro {d}',
                      {'n': s['disponible'], 'r': s['recherches24h'], 'd': dateCourte(s['misAJourLe'])})),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: () async {
                        try {
                          await _changer(context, s, s['masque']);
                        } on ApiErreur catch (e) {
                          if (context.mounted) message(context, e.message);
                        }
                        await recharger();
                      },
                      child: Text(s['masque'] ? tr('Republier') : tr('Plus disponible')),
                    ),
                  ),
                ]),
              ),
            ),
        ],
      );
}

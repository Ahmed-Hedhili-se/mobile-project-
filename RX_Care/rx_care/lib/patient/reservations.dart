/// Suivi des réservations (« Demandes »), QR de retrait et annulation.
library;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../api.dart';
import '../commun.dart';
import '../connexion.dart';
import '../widgets/design.dart';
import 'recherche.dart';
import '../langue.dart';

const actifs = ['EN_ATTENTE', 'CONFIRMEE'];

Future<List> _mesReservations() async => await api.get('/reservations/moi', role: Role.patient) as List;

String _echeance(Map r) => switch (r['etat']) {
      'EN_ATTENTE' => tr('Réponse attendue : {t}', {'t': tempsRestant(r['reponseAvant'])}),
      'CONFIRMEE' => tr('Retrait avant {h} ({t})', {'h': heure(dateServeur(r['expireLe'])), 't': tempsRestant(r['expireLe'])}),
      _ => r['motif'] ?? tr('Créée le {d}', {'d': dateCourte(r['creeeLe'])}),
    };

class DemandeIdentification extends StatelessWidget {
  const DemandeIdentification(this.apres, {super.key});
  final VoidCallback apres;

  @override
  Widget build(BuildContext context) => EtatVide(
        icone: Icons.sms_outlined,
        titre: tr('Suivez vos réservations'),
        texte: tr('Un code par SMS suffit pour suivre vos demandes et recevoir les alertes. Pas de mot de passe.'),
        action: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FilledButton.icon(
            onPressed: () async {
              if (await creerComptePatient(context)) apres();
            },
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: Text(tr('Créer un compte')),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () async {
              if (await identifierPatient(context)) apres();
            },
            child: Text(tr('Se connecter')),
          ),
        ]),
      );
}

class CarteReservation extends StatelessWidget {
  const CarteReservation(this.reservation, {super.key, required this.onTap});
  final Map reservation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = reservation;
    final lignes = (r['lignes'] as List).map((l) => l['medicament']).join(', ');
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(r['officine']['nom'] ?? tr('Pharmacie'),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              pastilleEtat(r['etat']),
            ]),
            const SizedBox(height: 4),
            Text(lignes),
            const SizedBox(height: 8),
            Text(_echeance(r), style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

class MesReservations extends StatefulWidget {
  const MesReservations({super.key});

  @override
  State<MesReservations> createState() => _MesReservationsState();
}

class _MesReservationsState extends State<MesReservations> {
  @override
  Widget build(BuildContext context) {
    if (!api.connecte(Role.patient)) {
      return ListView(padding: const EdgeInsets.all(20), children: [
        GrandTitre(tr('Mes demandes')),
        DemandeIdentification(() => setState(() {})),
      ]);
    }
    return Chargeur<List>(
      charger: _mesReservations,
      periode: const Duration(seconds: 10),
      construire: (context, liste, recharger) => [
        GrandTitre(tr('Mes demandes')),
        if (liste.isEmpty)
          EtatVide(
            icone: Icons.receipt_long_outlined,
            titre: tr('Aucune réservation'),
            texte: tr('Cherchez un médicament depuis l\'accueil, puis réservez-le dans une pharmacie proche.'),
          ),
        for (final r in liste)
          CarteReservation(r, onTap: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => DetailReservation(r['_id'])));
            await recharger();
          }),
      ],
    );
  }
}

/// E · Attente (compte à rebours), puis QR code une fois confirmée.
class DetailReservation extends StatelessWidget {
  const DetailReservation(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Ma réservation'))),
        body: Chargeur<Map>(
          charger: () async => (await _mesReservations()).firstWhere((r) => r['_id'] == id,
              orElse: () => throw ApiErreur(tr('Réservation introuvable'))) as Map,
          periode: const Duration(seconds: 5),
          construire: (context, r, recharger) {
            final off = r['officine'];
            return [
              Row(children: [
                Expanded(child: Text(off['nom'] ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
                pastilleEtat(r['etat']),
              ]),
              Text(off['adresse'] ?? ''),
              const SizedBox(height: 12),
              Bandeau(_echeance(r), couleur: r['etat'] == 'CONFIRMEE' ? vert : ambre),
              if (r['etat'] == 'CONFIRMEE') ...[
                Center(
                  child: Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(12),
                    child: QrImageView(data: r['codeQR'], size: 220, semanticsLabel: tr('QR code de retrait')),
                  ),
                ),
                const SizedBox(height: 8),
                SelectableText(tr('Code : {c}', {'c': r['codeQR']}), textAlign: TextAlign.center),
                Text(tr('Présentez ce QR code et votre ordonnance originale au comptoir.'), textAlign: TextAlign.center),
                const SizedBox(height: 12),
              ],
              for (final l in r['lignes'])
                Card(child: ListTile(title: Text(l['medicament']), trailing: Text('× ${l['quantite']}'))),
              if (off['position'] != null && actifs.contains(r['etat'])) ...[
                OutlinedButton.icon(
                    onPressed: () => itineraire(context, off['position']),
                    icon: const Icon(Icons.directions),
                    label: Text(tr('Itinéraire'))),
                const SizedBox(height: 8),
                BoutonAction(tr('Annuler la réservation'), secondaire: true, action: () async {
                  final oui = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: Text(tr('Annuler la réservation ?')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Non'))),
                        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Oui, annuler'))),
                      ],
                    ),
                  );
                  if (oui != true) return;
                  await api.post('/reservations/$id/annuler', role: Role.patient);
                  await recharger();
                }),
              ],
            ];
          },
        ),
      );
}

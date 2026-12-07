/// E12 · Répondre à une demande. Selon la semaine 4, une réservation est confirmée en entier
/// ou refusée avec un motif : si une ligne est indisponible, la demande est refusée.
library;

import 'package:flutter/material.dart';

import '../api.dart';
import '../commun.dart';
import '../widgets/design.dart';
import 'espace.dart';
import '../langue.dart';

class RepondreDemande extends StatefulWidget {
  const RepondreDemande(this.reservation, {super.key});
  final Map reservation;

  @override
  State<RepondreDemande> createState() => _RepondreDemandeState();
}

class _RepondreDemandeState extends State<RepondreDemande> {
  late final List _lignes = widget.reservation['lignes'];
  late final _disponible = List<bool>.filled(_lignes.length, true);

  Future<void> _envoyer(String action, [Object? corps]) async {
    await api.post('/reservations/${widget.reservation['_id']}/$action', role: Role.pharmacien, corps: corps);
    if (!mounted) return;
    message(context, action == 'confirmer' ? tr('Réservation confirmée') : tr('Demande refusée'));
    Navigator.pop(context);
  }

  Future<void> _refuserAvecMotif() async {
    final motif = await demanderMotif(context, tr('Refuser la demande'));
    if (motif != null) await _envoyer('refuser', {'motif': motif});
  }

  String get _motifIndisponible {
    final noms = [for (var i = 0; i < _lignes.length; i++) if (!_disponible[i]) _lignes[i]['medicament']];
    final motif = 'Indisponible : ${noms.join(', ')}';
    return motif.length > 200 ? motif.substring(0, 200) : motif;
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reservation;
    final enAttente = r['etat'] == 'EN_ATTENTE';
    final nombre = _disponible.where((d) => d).length;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Demande {ref}', {'ref': reference(r)}))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Tuile(
          icone: Icons.description_outlined,
          titre: tr('Patient anonyme'),
          sousTitre: tr('Reçue le {d}', {'d': dateCourte(r['creeeLe'])}),
          fin: pastilleEtat(r['etat']),
        ),
        if (enAttente) ...[
          TitreSection(tr('Qu\'avez-vous en stock ?'),
              action: TextButton(
                  onPressed: () => setState(() => _disponible.fillRange(0, _disponible.length, true)),
                  child: Text(tr('Tout disponible')))),
          Text(tr('À traiter : {t}', {'t': tempsRestant(r['reponseAvant'])}), style: const TextStyle(color: ambre)),
          const SizedBox(height: 8),
        ] else if (r['etat'] == 'CONFIRMEE')
          Bandeau(tr('Retrait avant {h}. Scannez le QR au comptoir.', {'h': heure(dateServeur(r['expireLe']))}), couleur: vert)
        else if (r['motif'] != null)
          Bandeau(r['motif']),
        for (var i = 0; i < _lignes.length; i++)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_lignes[i]['medicament'], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(tr('{n} boîte(s)', {'n': _lignes[i]['quantite']})),
                if (enAttente) ...[
                  const SizedBox(height: 10),
                  Segments<bool>(
                    choix: {true: tr('✓ Disponible'), false: tr('✕ Indisponible')},
                    valeur: _disponible[i],
                    onChange: (v) => setState(() => _disponible[i] = v),
                  ),
                ],
              ]),
            ),
          ),
        if (enAttente) ...[
          if (nombre < _lignes.length)
            Bandeau(tr('Une réservation ne peut pas être confirmée en partie : le patient sera invité à choisir une autre pharmacie.')),
          BoutonAction(
            nombre == _lignes.length ? tr('Confirmer la réservation') : tr('Refuser · {n} sur {t} disponibles', {'n': nombre, 't': _lignes.length}),
            icone: Icons.send_outlined,
            action: () => nombre == _lignes.length ? _envoyer('confirmer') : _envoyer('refuser', {'motif': _motifIndisponible}),
          ),
          const SizedBox(height: 8),
          BoutonAction(tr('Refuser pour un autre motif'), secondaire: true, action: _refuserAvecMotif),
        ],
      ]),
    );
  }
}

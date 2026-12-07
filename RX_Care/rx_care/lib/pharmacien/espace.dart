/// Espace pharmacien : accueil et demandes (E11), comptoir avec QR (DS4), officine.
library;

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../api.dart';
import '../commun.dart';
import '../connexion.dart';
import '../widgets/design.dart';
import 'disponibilites.dart';
import 'repondre.dart';
import '../langue.dart';

class EspacePharmacien extends StatefulWidget {
  const EspacePharmacien({super.key});

  @override
  State<EspacePharmacien> createState() => _EspacePharmacienState();
}

class _EspacePharmacienState extends State<EspacePharmacien> {
  int _onglet = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(api.nom(Role.pharmacien) ?? tr('Pharmacie')), actions: [
          IconButton(
            tooltip: tr('Notifications'),
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const PageNotifications(Role.pharmacien))),
          ),
        ]),
        body: switch (_onglet) {
          0 => const ReservationsOfficine(),
          1 => const Disponibilites(),
          2 => const Comptoir(),
          _ => const MonOfficine(),
        },
        bottomNavigationBar: BarreNavigation(
          index: _onglet,
          onChange: (i) {
            // session expirée (12 h) : retour à la connexion
            if (!api.connecte(Role.pharmacien)) {
              Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ConnexionPage(Role.pharmacien)));
              return;
            }
            setState(() => _onglet = i);
          },
          elements: [
            ElementNav(Icons.inbox_outlined, Icons.inbox_rounded, tr('Demandes')),
            ElementNav(Icons.inventory_2_outlined, Icons.inventory_2_rounded, tr('Stock')),
            ElementNav(Icons.qr_code_scanner_rounded, Icons.qr_code_scanner_rounded, tr('Comptoir')),
            ElementNav(Icons.storefront_outlined, Icons.storefront_rounded, tr('Pharmacie')),
          ],
        ),
      );
}

String reference(Map r) {
  final id = r['_id'] as String;
  return '#${id.substring(id.length - 4).toUpperCase()}';
}

String _resume(Map r) => (r['lignes'] as List).map((l) => '${l['medicament']} × ${l['quantite']}').join(', ');

/// E11 · Accueil pharmacien.
class ReservationsOfficine extends StatefulWidget {
  const ReservationsOfficine({super.key});

  @override
  State<ReservationsOfficine> createState() => _ReservationsOfficineState();
}

class _ReservationsOfficineState extends State<ReservationsOfficine> {
  String _filtre = 'EN_ATTENTE';

  Future<({Map officine, List reservations, List stocks})> _charger() async {
    final r = await Future.wait([
      api.get('/officine', role: Role.pharmacien),
      api.get('/officine/reservations', role: Role.pharmacien),
      api.get('/officine/stocks', role: Role.pharmacien),
    ]);
    return (officine: r[0] as Map, reservations: r[1] as List, stocks: r[2] as List);
  }

  Widget _compteur(String valeur, String libelle, IconData icone, Color couleur) {
    final sombre = Theme.of(context).brightness == Brightness.dark;
    final encre = sombre ? Color.lerp(couleur, Colors.white, 0.4)! : couleur;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: Color.alphaBlend(encre.withValues(alpha: sombre ? 0.16 : 0.10), Theme.of(context).colorScheme.surface),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icone, color: encre, size: 20),
          const SizedBox(height: 10),
          Text(valeur, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: espacement(-1), height: 1)),
          const SizedBox(height: 4),
          Text(libelle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Chargeur<({Map officine, List reservations, List stocks})>(
        charger: _charger,
        periode: const Duration(seconds: 10),
        construire: (context, d, recharger) {
          final o = d.officine;
          List dans(String f) => d.reservations
              .where((r) => f.isEmpty ? !['EN_ATTENTE', 'CONFIRMEE'].contains(r['etat']) : r['etat'] == f)
              .toList();
          final nouvelles = dans('EN_ATTENTE');
          final aujourdhui = d.reservations.where((r) => DateUtils.isSameDay(dateServeur(r['creeeLe']), DateTime.now()));
          final affiches = d.stocks.where((s) => !s['masque'] && s['disponible'] > 0).length;
          final liste = dans(_filtre);
          return [
            GrandTitre(
              o['nom'],
              surtitre: o['adresse'],
              fin: o['etat'] != 'ACTIVE'
                  ? null
                  : Column(children: [
                      Switch(
                        value: o['enPause'] != true,
                        onChanged: (v) async {
                          try {
                            await api.post('/officine/pause', role: Role.pharmacien, corps: {'enPause': !v});
                          } on ApiErreur catch (e) {
                            if (context.mounted) message(context, e.message);
                          }
                          await recharger();
                        },
                      ),
                      Text(o['enPause'] == true ? tr('En pause') : tr('Réservations'), style: const TextStyle(fontSize: 11)),
                    ]),
            ),
            if (o['etat'] != 'ACTIVE') Bandeau(tr("Officine pas encore active : voir l'onglet Pharmacie.")),
            Row(children: [
              _compteur('${nouvelles.length}', tr('nouvelles'), Icons.notifications_active_rounded, const Color(0xFFEA580C)),
              const SizedBox(width: 10),
              _compteur('${aujourdhui.length}', tr('reçues auj.'), Icons.today_rounded, const Color(0xFF2563EB)),
              const SizedBox(width: 10),
              _compteur('$affiches', tr('affichés'), Icons.visibility_rounded, const Color(0xFF0F766E)),
            ]),
            Segments<String>(
              choix: {'EN_ATTENTE': tr('Nouvelles ({n})', {'n': nouvelles.length}), 'CONFIRMEE': tr('Confirmées'), '': tr('Historique')},
              valeur: _filtre,
              onChange: (v) => setState(() => _filtre = v),
            ),
            if (liste.isEmpty)
              EtatVide(
                icone: _filtre == 'EN_ATTENTE' ? Icons.inbox_outlined : Icons.history_rounded,
                titre: _filtre == 'EN_ATTENTE' ? tr('Aucune nouvelle demande') : tr('Rien ici pour l\'instant'),
                texte: _filtre == 'EN_ATTENTE' ? tr('Les réservations des patients apparaîtront ici.') : null,
              ),
            for (final r in liste)
              Tuile(
                icone: Icons.description_outlined,
                titre: tr('Demande {ref}', {'ref': reference(r)}),
                sousTitre: [
                  tr('{n} médicament(s) · reçue le {d}', {'n': (r['lignes'] as List).length, 'd': dateCourte(r['creeeLe'])}),
                  if (r['etat'] == 'EN_ATTENTE') tr('À traiter : {t}', {'t': tempsRestant(r['reponseAvant'])}),
                ].join(' — '),
                fin: r['etat'] == 'EN_ATTENTE' ? const Icon(Icons.chevron_right) : pastilleEtat(r['etat']),
                onTap: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => RepondreDemande(r)));
                  await recharger();
                },
              ),
          ];
        },
      );
}

/// DS4 · Scanner (ou saisir) le code, vérifier l'ordonnance originale, remettre ou annuler.
class Comptoir extends StatefulWidget {
  const Comptoir({super.key});

  @override
  State<Comptoir> createState() => _ComptoirState();
}

class _ComptoirState extends State<Comptoir> {
  final _code = TextEditingController();
  Map? _reservation;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verifier() async {
    final code = _code.text.trim();
    if (code.isEmpty) throw ApiErreur(tr('Scannez ou saisissez le code'));
    if (mounted) setState(() => _reservation = null);
    final r = await api.post('/qr/verifier', role: Role.pharmacien, corps: {'code': code});
    if (mounted) setState(() => _reservation = r);
  }

  Future<void> _scanner() async {
    final code = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const _Camera()));
    if (code == null) return;
    _code.text = code;
    await _verifier();
  }

  Future<void> _terminer(String action, String confirmation, [Object? corps]) async {
    await api.post('/reservations/${_reservation!['_id']}/$action', role: Role.pharmacien, corps: corps);
    if (!mounted) return;
    setState(() => _reservation = null);
    _code.clear();
    message(context, confirmation);
  }

  @override
  Widget build(BuildContext context) {
    final r = _reservation;
    return ListView(padding: const EdgeInsets.all(16), children: [
      GrandTitre(tr('Comptoir'), surtitre: tr('Remise des réservations')),
      Material(
        borderRadius: BorderRadius.circular(30),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(gradient: degradeMarque),
          child: InkWell(
            onTap: () async {
              try {
                await _scanner();
              } on ApiErreur catch (e) {
                if (context.mounted) message(context, e.message);
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(26)),
                  child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 46),
                ),
                const SizedBox(height: 14),
                Text(tr('Scanner le QR du patient'),
                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(tr('Puis vérifiez l\'ordonnance originale.'),
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      TextField(
          controller: _code,
          autocorrect: false,
          onChanged: (_) => setState(() => _reservation = null),
          decoration: InputDecoration(labelText: tr('Ou saisir le code'))),
      const SizedBox(height: 8),
      BoutonAction(tr('Vérifier le code'), secondaire: true, action: _verifier),
      if (r != null) ...[
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const Icon(Icons.verified, color: vert),
            title: Text(tr('QR valide · {ref}', {'ref': reference(r)})),
            subtitle: Text(_resume(r)),
          ),
        ),
        Bandeau(tr('Vérifiez l\'ordonnance originale avant de remettre les boîtes.')),
        BoutonAction(tr('Remis au patient'), icone: Icons.check_circle,
            action: () => _terminer('cloturer', tr('Réservation clôturée'))),
        const SizedBox(height: 8),
        BoutonAction(tr('Ordonnance non conforme : annuler'), secondaire: true, action: () async {
          final motif = await demanderMotif(context, tr('Annuler au comptoir'));
          if (motif != null) await _terminer('annuler-comptoir', tr('Réservation annulée'), {'motif': motif});
        }),
      ],
    ]);
  }
}

class _Camera extends StatefulWidget {
  const _Camera();

  @override
  State<_Camera> createState() => _CameraState();
}

class _CameraState extends State<_Camera> {
  bool _lu = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Scanner le QR'))),
        body: MobileScanner(onDetect: (capture) {
          final code = capture.barcodes.firstOrNull?.rawValue;
          if (_lu || code == null) return; // la caméra lit plusieurs fois : un seul retour
          _lu = true;
          Navigator.pop(context, code);
        }),
      );
}

class MonOfficine extends StatelessWidget {
  const MonOfficine({super.key});

  @override
  Widget build(BuildContext context) => Chargeur<Map>(
        charger: () async => await api.get('/officine', role: Role.pharmacien) as Map,
        periode: const Duration(seconds: 10),
        construire: (context, o, recharger) => [
          Card(child: ListTile(leading: const Icon(Icons.storefront), title: Text(o['nom']), subtitle: Text(o['adresse']))),
          switch (o['etat']) {
            'ACTIVE' => Bandeau(tr('Officine validée : visible par les patients.'), couleur: vert),
            'REFUSEE' => Bandeau(tr('Inscription refusée : {m}', {'m': o['motifRefus']}), couleur: orange),
            _ => Bandeau(tr('Vérification en cours auprès de l\'éditeur du logiciel.')),
          },
          if (o['etat'] == 'ACTIVE')
            Card(
              child: SwitchListTile(
                title: Text(tr('Mettre les réservations en pause')),
                value: o['enPause'] == true,
                onChanged: (v) async {
                  try {
                    await api.post('/officine/pause', role: Role.pharmacien, corps: {'enPause': v});
                  } on ApiErreur catch (e) {
                    if (context.mounted) message(context, e.message);
                  }
                  await recharger();
                },
              ),
            ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.translate_rounded),
              title: Text(tr('Langue')),
              trailing: const ChoixLangue(),
            ),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await api.fermerSession(Role.pharmacien);
              if (context.mounted) Navigator.pop(context);
            },
            icon: const Icon(Icons.logout),
            label: Text(tr('Se déconnecter')),
          ),
        ],
      );
}

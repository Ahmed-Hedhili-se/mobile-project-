/// Espace patient : onglets, accueil (E3), saisie d'un médicament et vérification d'ordonnance (E5).
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../commun.dart';
import '../widgets/design.dart';
import 'profil.dart';
import 'recherche.dart';
import 'reservations.dart';
import 'scanner.dart';
import '../langue.dart';

/// Sans ordonnance, le serveur limite la quantité (regles.QUANTITE_MAX_SANS_ORDONNANCE).
const maxSansOrdonnance = 2;

class LigneDemande {
  LigneDemande({required this.medicamentId, required this.nom, this.quantite = 1, this.prescrite, this.aVerifier = false});

  factory LigneDemande.depuisCatalogue(Map m) =>
      LigneDemande(medicamentId: m['_id'], nom: '${m['nomCommercial']} ${m['dosage']}');

  /// Ligne renvoyée par POST /ordonnances/analyse.
  factory LigneDemande.depuisAnalyse(Map l) => LigneDemande(
        medicamentId: l['medicamentId'],
        nom: '${l['medicament']} ${l['dosage']}',
        quantite: l['quantite'],
        prescrite: l['quantite'],
        aVerifier: l['aVerifier'] == true,
      );

  String? medicamentId;
  String nom;
  int quantite;
  int? prescrite;
  bool aVerifier;

  int get maximum => prescrite ?? maxSansOrdonnance;
  bool get prete => medicamentId != null && !aVerifier;
}

class EspacePatient extends StatefulWidget {
  const EspacePatient({super.key});

  @override
  State<EspacePatient> createState() => _EspacePatientState();
}

class _EspacePatientState extends State<EspacePatient> {
  int _onglet = 0;

  void _aller(int i) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _onglet = i);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: KeyedSubtree(
              key: ValueKey(_onglet),
              child: switch (_onglet) {
                0 => AccueilPatient(allerA: _aller),
                1 => const MesReservations(),
                _ => const ProfilPatient(),
              },
            ),
          ),
        ),
        bottomNavigationBar: BarreNavigation(
          index: _onglet,
          onChange: _aller,
          elements: [
            ElementNav(Icons.home_outlined, Icons.home_rounded, tr('Accueil')),
            ElementNav(Icons.receipt_long_outlined, Icons.receipt_long_rounded, tr('Demandes')),
            ElementNav(Icons.person_outline_rounded, Icons.person_rounded, tr('Profil')),
          ],
        ),
      );
}

/// E3 · Accueil patient.
class AccueilPatient extends StatefulWidget {
  const AccueilPatient({super.key, required this.allerA});
  final void Function(int onglet) allerA;

  @override
  State<AccueilPatient> createState() => _AccueilPatientState();
}

class _AccueilPatientState extends State<AccueilPatient> {
  final List<LigneDemande> _lignes = [];
  final _recherche = FocusNode();
  List _reservations = const [];

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    var liste = const [];
    if (api.connecte(Role.patient)) {
      try {
        liste = await api.get('/reservations/moi', role: Role.patient) as List;
      } on ApiErreur catch (e) {
        if (mounted) message(context, e.message);
      }
    }
    if (mounted) setState(() => _reservations = liste);
  }

  Future<void> _ouvrir(Widget page) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    await _charger();
  }

  Future<void> _scanner() async {
    final saisie = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const ScannerOrdonnance()));
    if (saisie == true) _recherche.requestFocus();
    await _charger();
  }

  @override
  Widget build(BuildContext context) {
    final enCours = _reservations.where((r) => actifs.contains(r['etat'])).firstOrNull;
    final terminee = _reservations.where((r) => !actifs.contains(r['etat'])).firstOrNull;
    final prenom = api.nom(Role.patient);
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(padding: const EdgeInsets.all(20), children: [
        _entete(prenom),
        const SizedBox(height: 20),
        ChampMedicament(
          focus: _recherche,
          onChoix: (m) {
            if (_lignes.any((l) => l.medicamentId == m['_id'])) return;
            if (_lignes.length >= 10) return message(context, tr('10 médicaments au maximum'));
            setState(() => _lignes.add(LigneDemande.depuisCatalogue(m)));
          },
        ),
        const SizedBox(height: 12),
        if (_lignes.isNotEmpty) ...[
          for (final l in _lignes)
            Tuile(
              icone: Icons.medication_outlined,
              titre: l.nom,
              fin: IconButton(
                tooltip: tr('Retirer {nom}', {'nom': l.nom}),
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _lignes.remove(l)),
              ),
            ),
          FilledButton(
            onPressed: () => _ouvrir(ChoisirZone(List.of(_lignes))),
            child: Text(_lignes.length > 1 ? tr('Chercher {n} médicaments', {'n': _lignes.length}) : tr('Chercher 1 médicament')),
          ),
          const SizedBox(height: 16),
        ],
        _carteScan(),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
                child: _raccourci(Icons.keyboard_alt_outlined, tr('Saisir un médicament'), tr('Par nom ou molécule'),
                    const Color(0xFF7C3AED), _recherche.requestFocus)),
            const SizedBox(width: 12),
            Expanded(
                child: _raccourci(Icons.receipt_long_rounded, tr('Mes demandes'), tr('Suivre mes réservations'),
                    const Color(0xFFD97706), () => widget.allerA(1))),
          ]),
        ),
        const SizedBox(height: 8),
        if (enCours != null) ...[
          TitreSection(tr('Demande en cours'), action: TextButton(onPressed: () => widget.allerA(1), child: Text(tr('Tout voir')))),
          CarteReservation(enCours, onTap: () => _ouvrir(DetailReservation(enCours['_id']))),
        ],
        if (terminee != null)
          Tuile(
            icone: Icons.history,
            surtitre: tr('Demande terminée · {d}', {'d': dateCourte(terminee['creeeLe'])}),
            titre: (terminee['lignes'] as List).map((l) => l['medicament']).join(', '),
            fin: const Icon(Icons.chevron_right),
            onTap: () => _ouvrir(DetailReservation(terminee['_id'])),
          ),
      ]),
    );
  }

  Widget _entete(String? prenom) {
    final cs = Theme.of(context).colorScheme;
    final zone = reglages.zoneDefaut?.split('|').last;
    return Row(children: [
      Container(
        width: 52,
        height: 52,
        alignment: Alignment.center,
        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: degradeMarque),
        child: prenom == null
            ? const Icon(Icons.waving_hand_rounded, color: Colors.white, size: 24)
            : Text(prenom.substring(0, 1).toUpperCase(),
                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(zone == null ? Icons.wb_sunny_outlined : Icons.place_rounded, size: 15, color: cs.onSurfaceVariant),
            const SizedBox(width: 4),
            Flexible(
              child: Text(zone ?? tr('Bonne journée'),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600, fontSize: 13)),
            ),
          ]),
          Text(prenom == null ? tr('Bonjour') : tr('Bonjour {prenom}', {'prenom': prenom}),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: espacement(-0.5))),
        ]),
      ),
      BoutonRond(
        Icons.notifications_none_rounded,
        tooltip: tr('Notifications'),
        pastille: _reservations.any((r) => r['etat'] == 'CONFIRMEE'),
        onPressed: () async {
          if (api.connecte(Role.patient)) await _ouvrir(const PageNotifications(Role.patient));
          if (!api.connecte(Role.patient)) widget.allerA(2);
        },
      ),
    ]);
  }

  Widget _raccourci(IconData icone, String titre, String detail, Color couleur, VoidCallback action) {
    final sombre = Theme.of(context).brightness == Brightness.dark;
    final encre = sombre ? Color.lerp(couleur, Colors.white, 0.4)! : couleur;
    return Material(
      color: Color.alphaBlend(encre.withValues(alpha: sombre ? 0.16 : 0.10), Theme.of(context).colorScheme.surface),
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: action,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: encre, borderRadius: BorderRadius.circular(15)),
                child: Icon(icone, color: Colors.white, size: 22),
              ),
              const Spacer(),
              // flèche en diagonale : à retourner de droite à gauche
              Transform.flip(
                flipX: Directionality.of(context) == TextDirection.rtl,
                child: Icon(Icons.arrow_outward_rounded, color: encre, size: 20),
              ),
            ]),
            const SizedBox(height: 18),
            Text(titre, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, height: 1.25)),
            const SizedBox(height: 2),
            Text(detail, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }

  Widget _carteScan() => Material(
        borderRadius: BorderRadius.circular(30),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(gradient: degradeMarque),
          child: InkWell(
            onTap: _scanner,
            child: Stack(children: [
              // cercles décoratifs
              PositionedDirectional(
                end: -40,
                top: -50,
                child: Container(
                  width: 180,
                  height: 180,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.10)),
                ),
              ),
              PositionedDirectional(
                end: 30,
                bottom: -70,
                child: Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)),
                ),
              ),
              const PositionedDirectional(
                end: 22,
                top: 26,
                child: Icon(Icons.document_scanner_rounded, size: 64, color: Colors.white),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(22, 22, 110, 22),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
                    child: Text(tr('Le plus rapide'),
                        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 12),
                  Text(tr('Scanner une ordonnance'),
                      style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, height: 1.2, letterSpacing: espacement(-0.3))),
                  const SizedBox(height: 6),
                  Text(tr('Une photo suffit. Elle n\'est jamais conservée.'),
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.85), height: 1.3)),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 9, 10, 9),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(tr('Commencer'), style: TextStyle(color: Color(0xFF0E7490), fontWeight: FontWeight.w800)),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward_rounded, color: Color(0xFF0E7490), size: 18),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// Recherche dans le catalogue (nom commercial ou molécule).
class ChampMedicament extends StatefulWidget {
  const ChampMedicament({super.key, required this.onChoix, this.focus});
  final void Function(Map medicament) onChoix;
  final FocusNode? focus;

  @override
  State<ChampMedicament> createState() => _ChampMedicamentState();
}

class _ChampMedicamentState extends State<ChampMedicament> {
  final _texte = TextEditingController();
  Timer? _attente;
  List _resultats = const [];
  String? _info;

  @override
  void dispose() {
    _attente?.cancel();
    _texte.dispose();
    super.dispose();
  }

  void _saisie(String q) {
    _attente?.cancel();
    _attente = Timer(const Duration(milliseconds: 350), () => _chercher(q.trim()));
  }

  Future<void> _chercher(String q) async {
    var resultats = const [];
    String? info;
    if (q.length >= 2) {
      try {
        resultats = await api.get('/medicaments', query: {'q': q}) as List;
        if (resultats.isEmpty) info = tr('Aucun médicament trouvé');
      } on ApiErreur catch (e) {
        info = e.message;
      }
    }
    // une réponse en retard ne doit pas remplacer la saisie actuelle
    if (!mounted || q != _texte.text.trim()) return;
    setState(() {
      _resultats = resultats;
      _info = info;
    });
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        TextField(
          controller: _texte,
          focusNode: widget.focus,
          onChanged: _saisie,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            prefixIcon: const Padding(padding: EdgeInsetsDirectional.only(start: 8), child: Icon(Icons.search_rounded)),
            hintText: tr('Rechercher un médicament…'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.6)),
          ),
        ),
        if (_info != null) Padding(padding: const EdgeInsets.all(8), child: Text(_info!)),
        for (final m in _resultats)
          Card(
            margin: const EdgeInsets.only(top: 6),
            child: ListTile(
              title: Text('${m['nomCommercial']} ${m['dosage']}'),
              subtitle: Text('${m['molecule']} · ${m['forme']}'),
              trailing: const Icon(Icons.add),
              onTap: () {
                _texte.clear();
                setState(() => _resultats = const []);
                widget.onChoix(m);
              },
            ),
          ),
      ]);
}

Future<Map?> choisirMedicament(BuildContext context) => showModalBottomSheet<Map>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(child: ChampMedicament(onChoix: (m) => Navigator.pop(context, m))),
      ),
    );

/// E5 · Chaque ligne lue par l'IA est confirmée ou corrigée avant la recherche.
class VerifierOrdonnance extends StatefulWidget {
  const VerifierOrdonnance(this.lignes, {super.key});
  final List<LigneDemande> lignes;

  @override
  State<VerifierOrdonnance> createState() => _VerifierOrdonnanceState();
}

class _VerifierOrdonnanceState extends State<VerifierOrdonnance> {
  late final lignes = List.of(widget.lignes);

  Future<void> _corriger([LigneDemande? ligne]) async {
    final m = await choisirMedicament(context);
    if (m == null || !mounted) return;
    if (lignes.any((l) => l != ligne && l.medicamentId == m['_id'])) {
      return message(context, tr('Ce médicament est déjà dans la liste'));
    }
    setState(() {
      if (ligne == null) {
        lignes.add(LigneDemande.depuisCatalogue(m));
      } else {
        ligne.medicamentId = m['_id'];
        ligne.nom = '${m['nomCommercial']} ${m['dosage']}';
        ligne.aVerifier = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ids = lignes.map((l) => l.medicamentId).toSet();
    final pret = lignes.isNotEmpty && lignes.length <= 10 && ids.length == lignes.length && lignes.every((l) => l.prete);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Vérifier l\'ordonnance'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Etapes(2),
        Tuile(
          icone: Icons.receipt_long,
          titre: tr('{n} médicament(s) détecté(s)', {'n': lignes.length}),
          sousTitre: tr('Vérifiez-les avant la recherche.'),
        ),
        for (final l in lignes) _carte(l),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(onPressed: _corriger, icon: const Icon(Icons.add), label: Text(tr('Ajouter un médicament'))),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: pret
                ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChoisirZone(List.of(lignes), ordonnance: true)))
                : null,
            child: Text(tr('Continuer')),
          ),
        ),
      ),
    );
  }

  Widget _carte(LigneDemande l) {
    final douteuse = l.medicamentId == null || l.aVerifier;
    return Card(
      shape: douteuse
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: ambre, width: 2))
          : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconeTuile(Icons.medication_outlined),
            const SizedBox(width: 12),
            Expanded(child: Text(l.nom, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            if (l.medicamentId == null)
              Pastille(tr('Non reconnu'), orange)
            else if (l.aVerifier)
              Pastille(tr('À vérifier'), ambre)
            else
              Pastille(tr('Lu'), vert),
          ]),
          Row(children: [
            Text(tr('Boîtes')),
            Quantite(
              valeur: l.quantite,
              max: l.prescrite == null ? maxSansOrdonnance : 10,
              onChange: (v) => setState(() {
                l.quantite = v;
                if (l.prescrite != null) l.prescrite = v;
              }),
            ),
            const Spacer(),
            IconButton(tooltip: tr('Corriger'), onPressed: () => _corriger(l), icon: const Icon(Icons.edit_outlined)),
            IconButton(
                tooltip: tr('Supprimer'),
                onPressed: () => setState(() => lignes.remove(l)),
                icon: const Icon(Icons.delete_outline)),
          ]),
          if (l.aVerifier && l.medicamentId != null) ...[
            const Divider(),
            Text(tr('Lecture incertaine : vérifiez avant de continuer.'), style: TextStyle(color: ambre, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              FilledButton.tonalIcon(
                onPressed: () => setState(() => l.aVerifier = false),
                icon: const Icon(Icons.check),
                label: Text(tr('Confirmer cette ligne')),
              ),
              TextButton(onPressed: () => _corriger(l), child: Text(tr('ou modifier'))),
            ]),
          ],
        ]),
      ),
    );
  }
}

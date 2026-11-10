import 'dart:async';

import 'package:flutter/material.dart';

import '../../api.dart';
import '../../config.dart';
import '../../format.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';

/// Tableau de bord du pharmacien : demandes reçues et disponibilités publiées.
class EspacePharmacienScreen extends StatefulWidget {
  const EspacePharmacienScreen({super.key, required this.pharmacie});

  final Pharmacie pharmacie;

  @override
  State<EspacePharmacienScreen> createState() => _EspacePharmacienScreenState();
}

class _EspacePharmacienScreenState extends State<EspacePharmacienScreen> {
  List<DemandeRecue>? _demandes;
  List<MaDisponibilite>? _disponibilites;
  Object? _erreur;
  Timer? _minuterie;

  /// Médicaments pour lesquels une réponse est en cours d'envoi
  final _envois = <String>{};

  String get _id => widget.pharmacie.id;

  @override
  void initState() {
    super.initState();
    _rafraichir();
    _minuterie = Timer.periodic(
      intervalleRafraichissement,
      (_) => _rafraichir(),
    );
  }

  @override
  void dispose() {
    _minuterie?.cancel();
    super.dispose();
  }

  Future<void> _rafraichir() async {
    try {
      final resultats = await Future.wait([
        api.demandesRecues(_id),
        api.mesDisponibilites(_id),
      ]);
      if (!mounted) return;
      setState(() {
        _demandes = resultats[0] as List<DemandeRecue>;
        _disponibilites = resultats[1] as List<MaDisponibilite>;
        _erreur = null;
      });
    } catch (e) {
      if (mounted) setState(() => _erreur = e);
    }
  }

  Future<void> _action(
    String medicamentId,
    Future<void> Function() appel,
    String confirmation,
  ) async {
    setState(() => _envois.add(medicamentId));
    try {
      await appel();
      if (mounted) afficherMessage(context, confirmation);
      await _rafraichir();
    } catch (e) {
      if (mounted) afficherMessage(context, e.toString(), erreur: true);
    } finally {
      if (mounted) setState(() => _envois.remove(medicamentId));
    }
  }

  void _repondre(Medicament m, String statut) {
    final message = switch (statut) {
      'disponible' => '${m.libelle} : visible comme disponible pendant 48 h',
      'partiel' => '${m.libelle} : visible en stock limité pendant 48 h',
      _ => 'Réponse envoyée : pas de ${m.libelle}',
    };
    _action(m.id, () => api.repondre(_id, m.id, statut), message);
  }

  Future<void> _declarer() async {
    final choix = await showModalBottomSheet<(Medicament, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _FeuilleDeclaration(),
    );
    if (choix == null || !mounted) return;
    final (m, statut) = choix;
    await _action(
      m.id,
      () => api.publier(_id, m.id, statut),
      '${m.libelle} publié pour 48 h',
    );
  }

  @override
  Widget build(BuildContext context) {
    final nbDemandes = _demandes?.length;
    final nbDispos = _disponibilites?.length;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _declarer,
          backgroundColor: vertCroix,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          icon: const Icon(Icons.add_rounded),
          label: const Text(
            'Déclarer un médicament',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                EnTeteEncre(
                  children: [
                    TitreEnTete(
                      widget.pharmacie.nom,
                      sousTitre: widget.pharmacie.adresse,
                    ),
                    const SizedBox(height: 20),
                    Container(
                      height: 48,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: TabBar(
                        dividerColor: Colors.transparent,
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicator: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        labelColor: encre,
                        unselectedLabelColor: Colors.white.withValues(
                          alpha: 0.8,
                        ),
                        labelStyle: const TextStyle(
                          fontFamily: policeRxCare,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                        tabs: [
                          Tab(
                            text: nbDemandes == null
                                ? 'Demandes'
                                : 'Demandes ($nbDemandes)',
                          ),
                          Tab(
                            text: nbDispos == null
                                ? 'En stock'
                                : 'En stock ($nbDispos)',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: _erreur != null && _demandes == null
                      ? MessageErreur(_erreur!, reessayer: _rafraichir)
                      : TabBarView(
                          children: [
                            _ongletDemandes(),
                            _ongletDisponibilites(),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _ongletDemandes() {
    final demandes = _demandes;
    if (demandes == null) return const Chargement();
    return RefreshIndicator(
      onRefresh: _rafraichir,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 110),
        children: demandes.isEmpty
            ? const [
                MessageEtat(
                  icone: Icons.inbox_rounded,
                  titre: 'Aucune demande en attente',
                  texte:
                      'Quand un patient de votre zone cherche un médicament, '
                      'sa demande arrive ici sans recharger la page.',
                ),
              ]
            : [
                for (final d in demandes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _CarteDemande(
                      demande: d,
                      enCours: _envois.contains(d.medicament.id),
                      onReponse: (statut) => _repondre(d.medicament, statut),
                    ),
                  ),
              ],
      ),
    );
  }

  Widget _ongletDisponibilites() {
    final dispos = _disponibilites;
    if (dispos == null) return const Chargement();
    return RefreshIndicator(
      onRefresh: _rafraichir,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 110),
        children: dispos.isEmpty
            ? const [
                MessageEtat(
                  icone: Icons.inventory_2_outlined,
                  titre: 'Rien n\'est affiché aux patients',
                  texte:
                      'Répondez « Disponible » à une demande, ou déclarez '
                      'un médicament que vous avez en stock.',
                ),
              ]
            : [
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Text(
                    'Ce que les patients voient. Chaque annonce reste 48 h, '
                    'reconfirmez-la si le stock tient.',
                    style: TextStyle(color: texteDoux, fontSize: 13.5),
                  ),
                ),
                for (final d in dispos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _CarteDisponibilite(
                      dispo: d,
                      enCours: _envois.contains(d.medicament.id),
                      onReconfirmer: () => _action(
                        d.medicament.id,
                        () => api.publier(_id, d.medicament.id, d.statut),
                        '${d.medicament.libelle} reconfirmé pour 48 h',
                      ),
                      onRetirer: () => _action(
                        d.medicament.id,
                        () => api.plusDisponible(_id, d.medicament.id),
                        '${d.medicament.libelle} retiré du tableau des patients',
                      ),
                    ),
                  ),
              ],
      ),
    );
  }
}

/// Carte blanche commune aux demandes et aux disponibilités.
class _Carte extends StatelessWidget {
  const _Carte({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    child: child,
  );
}

class _CarteDemande extends StatelessWidget {
  const _CarteDemande({
    required this.demande,
    required this.enCours,
    required this.onReponse,
  });

  final DemandeRecue demande;
  final bool enCours;
  final ValueChanged<String> onReponse;

  @override
  Widget build(BuildContext context) {
    final m = demande.medicament;
    final patients = pluriel(
      demande.nbDemandes,
      'patient cherche',
      'patients cherchent',
    );
    return _Carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BoiteMedicament(m.forme),
              const SizedBox(width: 14),
              Expanded(child: NomMedicament(m)),
              Text(
                ilYa(demande.derniereDemande),
                style: const TextStyle(color: texteDoux, fontSize: 12.5),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.location_on_rounded, size: 16, color: bleuZone),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '$patients à ${demande.delegations.join(', ')}',
                  style: const TextStyle(fontSize: 13.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (enCours)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 21),
              child: LinearProgressIndicator(),
            )
          else
            Row(
              children: [
                Expanded(
                  flex: 5,
                  child: _BoutonReponse(
                    texte: 'Je l\'ai',
                    couleur: vertCroix,
                    plein: true,
                    onTap: () => onReponse('disponible'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: _BoutonReponse(
                    texte: 'Peu de stock',
                    couleur: ambrePartiel,
                    onTap: () => onReponse('partiel'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: _BoutonReponse(
                    texte: 'Non',
                    couleur: briqueNon,
                    onTap: () => onReponse('non'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _BoutonReponse extends StatelessWidget {
  const _BoutonReponse({
    required this.texte,
    required this.couleur,
    required this.onTap,
    this.plein = false,
  });

  final String texte;
  final Color couleur;
  final bool plein;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: plein ? couleur : couleur.withValues(alpha: 0.10),
        foregroundColor: plein ? Colors.white : couleur,
        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 6),
      ),
      child: Text(texte, maxLines: 1, overflow: TextOverflow.fade),
    );
  }
}

class _CarteDisponibilite extends StatelessWidget {
  const _CarteDisponibilite({
    required this.dispo,
    required this.enCours,
    required this.onReconfirmer,
    required this.onRetirer,
  });

  final MaDisponibilite dispo;
  final bool enCours;
  final VoidCallback onReconfirmer;
  final VoidCallback onRetirer;

  @override
  Widget build(BuildContext context) {
    final total = dispo.expireLe.difference(dispo.confirmeLe).inMinutes;
    final reste = dispo.expireLe.difference(DateTime.now()).inMinutes;
    final part = total <= 0 ? 0.0 : (reste / total).clamp(0.0, 1.0);
    final (_, couleur) = PastilleStatut.libelle(dispo.statut);
    return _Carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BoiteMedicament(dispo.medicament.forme),
              const SizedBox(width: 14),
              Expanded(child: NomMedicament(dispo.medicament)),
              PastilleStatut(dispo.statut),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: part,
              minHeight: 6,
              color: couleur,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${resteVisible(dispo.expireLe)[0].toUpperCase()}'
            '${resteVisible(dispo.expireLe).substring(1)}, '
            'confirmé ${ilYa(dispo.confirmeLe)}',
            style: const TextStyle(color: texteDoux, fontSize: 13),
          ),
          const SizedBox(height: 8),
          if (enCours)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: LinearProgressIndicator(),
            )
          else
            Row(
              children: [
                TextButton.icon(
                  onPressed: onReconfirmer,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  label: const Text('Reconfirmer 48 h'),
                ),
                const Spacer(),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: briqueNon),
                  onPressed: onRetirer,
                  icon: const Icon(Icons.block_rounded, size: 18),
                  label: const Text('Plus disponible'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Feuille « Déclarer un médicament » : recherche + statut.
class _FeuilleDeclaration extends StatefulWidget {
  const _FeuilleDeclaration();

  @override
  State<_FeuilleDeclaration> createState() => _FeuilleDeclarationState();
}

class _FeuilleDeclarationState extends State<_FeuilleDeclaration> {
  late Future<List<Medicament>> _resultats = api.medicaments('');
  Timer? _attente;
  Medicament? _choisi;
  String _statut = 'disponible';

  @override
  void dispose() {
    _attente?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bas = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bas),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Déclarer un médicament',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            const Text(
              'Il apparaîtra 48 h chez les patients de votre zone.',
              style: TextStyle(color: texteDoux),
            ),
            const SizedBox(height: 16),
            TextField(
              decoration: const InputDecoration(
                hintText: 'Rechercher un médicament',
                prefixIcon: Icon(Icons.search_rounded, color: encre),
              ),
              onChanged: (texte) {
                _attente?.cancel();
                _attente = Timer(const Duration(milliseconds: 300), () {
                  setState(() => _resultats = api.medicaments(texte));
                });
              },
            ),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder<List<Medicament>>(
                future: _resultats,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Center(child: Text('${snap.error}'));
                  }
                  if (!snap.hasData) return const Chargement();
                  return SingleChildScrollView(
                    child: Panneau(
                      lignes: [
                        for (final m in snap.data!)
                          ListTile(
                            contentPadding: const EdgeInsets.fromLTRB(
                              14,
                              4,
                              14,
                              4,
                            ),
                            leading: BoiteMedicament(m.forme, taille: 42),
                            title: Text(
                              m.libelle,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              m.forme,
                              style: const TextStyle(color: texteDoux),
                            ),
                            selected: _choisi?.id == m.id,
                            selectedTileColor: const Color(0xFFE3F3EA),
                            selectedColor: encre,
                            trailing: _choisi?.id == m.id
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: vertCroix,
                                  )
                                : null,
                            onTap: () => setState(() => _choisi = m),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: encre,
                selectedForegroundColor: Colors.white,
                backgroundColor: Colors.white,
                side: const BorderSide(color: trait),
              ),
              segments: const [
                ButtonSegment(value: 'disponible', label: Text('Disponible')),
                ButtonSegment(value: 'partiel', label: Text('Stock limité')),
              ],
              selected: {_statut},
              onSelectionChanged: (s) => setState(() => _statut = s.first),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _choisi == null
                  ? null
                  : () => Navigator.of(context).pop((_choisi!, _statut)),
              child: Text(
                _choisi == null
                    ? 'Choisissez un médicament'
                    : 'Publier ${_choisi!.libelle}',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

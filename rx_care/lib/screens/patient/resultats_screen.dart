import 'dart:async';

import 'package:flutter/material.dart';

import '../../api.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../session.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/connexion.dart';
import '../../widgets/croix_led.dart';
import '../../widgets/plan_pharmacies.dart';
import 'pharmacie_sheet.dart';
import 'reserver_sheet.dart';

/// Où trouver le médicament : liste ou plan, niveaux de stock datés, élargissement, alerte.
class ResultatsScreen extends StatefulWidget {
  const ResultatsScreen({
    super.key,
    required this.medicament,
    required this.delegation,
    this.niveau = 1,
    this.ordonnance,
  });

  final Medicament medicament;
  final String delegation;
  final int niveau;
  final Ordonnance? ordonnance;

  @override
  State<ResultatsScreen> createState() => _ResultatsScreenState();
}

class _ResultatsScreenState extends State<ResultatsScreen> {
  late int _niveau = widget.niveau;
  bool _gardeSeulement = false;
  bool _plan = false;
  Pharmacie? _selection;
  Recherche? _recherche;
  Object? _erreur;
  Timer? _minuterie;

  @override
  void initState() {
    super.initState();
    _charger();
    // Le stock est relu toutes les 5 min côté officines : on rafraîchit l'écran régulièrement
    _minuterie = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _charger(silencieux: true),
    );
  }

  @override
  void dispose() {
    _minuterie?.cancel();
    super.dispose();
  }

  Future<void> _charger({bool silencieux = false}) async {
    if (!silencieux) setState(() => _erreur = null);
    try {
      final r = await api.rechercher(
        widget.medicament.id,
        widget.delegation,
        niveau: _niveau,
        garde: _gardeSeulement,
      );
      if (mounted) setState(() => _recherche = r);
    } catch (e) {
      if (mounted && !silencieux) setState(() => _erreur = e);
    }
  }

  void _elargir() {
    setState(() {
      _niveau++;
      _recherche = null;
      _selection = null;
    });
    _charger();
  }

  Future<void> _suivre() async {
    if (!await assurerConnexionPatient(context) || !mounted) return;
    try {
      await api.suivre(
        widget.medicament,
        widget.delegation,
        _niveau,
        session.profilActif,
      );
      if (mounted) {
        afficherMessage(
          context,
          trf(
            'C\'est noté : vous serez prévenu dès que {m} revient dans la zone.',
            {'m': widget.medicament.libelle},
          ),
        );
      }
    } catch (e) {
      if (mounted) afficherMessage(context, e.toString(), erreur: true);
    }
  }

  Future<void> _reserver(Pharmacie p) async {
    final r = _recherche;
    if (r == null) return;
    await reserverDans(
      context,
      pharmacie: p,
      medicament: widget.medicament,
      ordonnance: widget.ordonnance,
      delegation: widget.delegation,
      niveau: _niveau,
    );
    _charger(silencieux: true);
  }

  void _details(Pharmacie p) => afficherPharmacie(
    context,
    p,
    medicament: widget.medicament,
    onReserver: p.reservable ? () => _reserver(p) : null,
  );

  @override
  Widget build(BuildContext context) {
    final r = _recherche;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: RefreshIndicator(
            onRefresh: _charger,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 120),
              children: [
                EnTeteEncre(
                  action: _PourQui(),
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: NomMedicament(
                            widget.medicament,
                            blanc: true,
                            grand: true,
                          ),
                        ),
                        const SizedBox(width: 12),
                        CroixLed(
                          taille: 52,
                          animee: r == null,
                          allumee: r == null || r.enStock > 0,
                        ),
                      ],
                    ),
                    if (widget.ordonnance?.quantitePour(widget.medicament.id)
                        case final q?)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Etiquette(
                          trf('Ordonnance : {b}', {'b': boites(q)}),
                          couleur: vertNeon,
                          icone: Icons.receipt_long_rounded,
                        ),
                      ),
                    const SizedBox(height: 20),
                    if (r != null)
                      _EchelleZone(zone: r.zone, enStock: r.enStock),
                  ],
                ),
                if (_erreur != null)
                  MessageErreur(_erreur!, reessayer: _charger)
                else if (r == null)
                  const Chargement()
                else ...[
                  _Filtres(
                    plan: _plan,
                    garde: _gardeSeulement,
                    onPlan: (v) => setState(() => _plan = v),
                    onGarde: (v) {
                      setState(() => _gardeSeulement = v);
                      _charger();
                    },
                  ),
                  if (r.enStock == 0)
                    _RienEnStock(
                      zone: r.zone,
                      garde: _gardeSeulement,
                      onElargir: r.zone.peutElargir ? _elargir : null,
                      onSuivre: _suivre,
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _plan
                        ? Column(
                            children: [
                              PlanPharmacies(
                                zone: r.zone,
                                pharmacies: r.pharmacies,
                                selection: _selection,
                                onSelection: (p) =>
                                    setState(() => _selection = p),
                              ),
                              const SizedBox(height: 12),
                              if (_selection != null)
                                Panneau(
                                  lignes: [
                                    LignePharmacie(
                                      _selection!,
                                      onTap: () => _details(_selection!),
                                      onReserver: _selection!.reservable
                                          ? () => _reserver(_selection!)
                                          : null,
                                    ),
                                  ],
                                )
                              else
                                Text(
                                  tr(
                                    'Touchez une croix pour voir l\'officine.',
                                  ),
                                  style: const TextStyle(color: texteDoux),
                                ),
                            ],
                          )
                        : r.pharmacies.isEmpty
                        ? MessageEtat(
                            icone: Icons.storefront_outlined,
                            titre: tr('Aucune officine dans cette zone'),
                          )
                        : Panneau(
                            lignes: [
                              for (final p in r.pharmacies)
                                LignePharmacie(
                                  p,
                                  onTap: () => _details(p),
                                  onReserver: p.reservable
                                      ? () => _reserver(p)
                                      : null,
                                ),
                            ],
                          ),
                  ),
                  if (r.enStock > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: OutlinedButton.icon(
                        onPressed: _suivre,
                        icon: const Icon(Icons.notifications_active_outlined),
                        label: Text(tr('Me prévenir s\'il revient plus près')),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: r != null && r.zone.peutElargir
          ? SafeArea(
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: bleuZone,
                        minimumSize: const Size.fromHeight(54),
                      ),
                      onPressed: _elargir,
                      icon: const Icon(Icons.radar_rounded),
                      label: Text(
                        trf('Élargir à : {z}', {'z': tr(r.zone.zoneSuivante!)}),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

class _PourQui extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        trf('Pour : {p}', {'p': tr(session.profilActif.nom)}),
        style: const TextStyle(color: Colors.white, fontSize: 13),
      ),
    );
  }
}

/// Les quatre niveaux de zone : délégation → gouvernorat → voisins → Tunisie.
class _EchelleZone extends StatelessWidget {
  const _EchelleZone({required this.zone, required this.enStock});

  final ZoneRecherche zone;
  final int enStock;

  @override
  Widget build(BuildContext context) {
    final etapes = [
      tr('Délégation'),
      tr('Gouvernorat'),
      tr('Voisins'),
      tr('Tunisie'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.location_on_rounded,
              color: bleuZoneClair,
              size: 18,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                tr(zone.zone),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ),
            Text(
              enStock == 0
                  ? tr('Aucune en stock')
                  : enStock == 1
                  ? tr('1 officine l\'a')
                  : trf('{n} officines l\'ont', {'n': enStock}),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.75),
                fontSize: 13,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var i = 0; i < etapes.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      height: 6,
                      decoration: BoxDecoration(
                        color: i < zone.niveau
                            ? bleuZoneClair
                            : Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      etapes[i],
                      style: TextStyle(
                        color: i == zone.niveau - 1
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.45),
                        fontSize: 12,
                        fontWeight: i == zone.niveau - 1
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _Filtres extends StatelessWidget {
  const _Filtres({
    required this.plan,
    required this.garde,
    required this.onPlan,
    required this.onGarde,
  });

  final bool plan;
  final bool garde;
  final ValueChanged<bool> onPlan;
  final ValueChanged<bool> onGarde;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Row(
        children: [
          SegmentedButton<bool>(
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: encre,
              selectedForegroundColor: Colors.white,
              backgroundColor: Colors.white,
              side: const BorderSide(color: trait),
              visualDensity: VisualDensity.compact,
            ),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: false,
                icon: const Icon(Icons.view_list_rounded, size: 18),
                label: Text(tr('Liste')),
              ),
              ButtonSegment(
                value: true,
                icon: const Icon(Icons.map_outlined, size: 18),
                label: Text(tr('Plan')),
              ),
            ],
            selected: {plan},
            onSelectionChanged: (s) => onPlan(s.first),
          ),
          const Spacer(),
          FilterChip(
            label: Text(tr('De garde')),
            avatar: Icon(
              Icons.nightlight_round,
              size: 16,
              color: garde ? Colors.white : encre,
            ),
            selected: garde,
            onSelected: onGarde,
            showCheckmark: false,
            selectedColor: encre,
            backgroundColor: Colors.white,
            labelStyle: TextStyle(
              color: garde ? Colors.white : encre,
              fontWeight: FontWeight.w500,
            ),
            side: const BorderSide(color: trait),
          ),
        ],
      ),
    );
  }
}

class _RienEnStock extends StatelessWidget {
  const _RienEnStock({
    required this.zone,
    required this.garde,
    required this.onElargir,
    required this.onSuivre,
  });

  final ZoneRecherche zone;
  final bool garde;
  final VoidCallback? onElargir;
  final VoidCallback onSuivre;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: briqueNon.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            garde
                ? tr('Aucune pharmacie de garde ne l\'a dans cette zone')
                : tr('Personne ne l\'a en stock dans cette zone'),
            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            onElargir != null
                ? tr(
                    'Élargissez la recherche, ou suivez le médicament : vous serez prévenu dès son retour.',
                  )
                : tr(
                    'Suivez le médicament : vous serez prévenu dès qu\'une officine le reçoit.',
                  ),
            style: const TextStyle(color: texteDoux),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: onSuivre,
                icon: const Icon(Icons.notifications_active_outlined),
                label: Text(tr('Suivre ce médicament')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ligne d'officine : nom, distance, niveau de stock daté, horaires, bouton Réserver.
class LignePharmacie extends StatelessWidget {
  const LignePharmacie(this.p, {super.key, this.onTap, this.onReserver});

  final Pharmacie p;
  final VoidCallback? onTap;
  final VoidCallback? onReserver;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 14, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: couleurNiveau(p.niveauStock).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.local_pharmacy_rounded,
                color: couleurNiveau(p.niveauStock),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.nom,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${p.adresse}${p.distanceKm != null ? ' · ${distance(p.distanceKm!)}' : ''}',
                    style: const TextStyle(color: texteDoux, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (p.niveauStock != null) PastilleStatut(p.niveauStock!),
                      if (p.deGarde)
                        Etiquette(
                          tr('De garde'),
                          couleur: encre,
                          icone: Icons.nightlight_round,
                        )
                      else if (!p.ouverte)
                        Etiquette(
                          tr('Fermée'),
                          couleur: texteDoux,
                          icone: Icons.lock_clock_outlined,
                        ),
                      if (p.enPause)
                        Etiquette(
                          tr('Réservations en pause'),
                          couleur: ambrePartiel,
                          icone: Icons.pause_circle_outline,
                        ),
                    ],
                  ),
                  if (p.stockMajLe != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        trf('Stock mis à jour {t}', {'t': ilYa(p.stockMajLe!)}),
                        style: const TextStyle(color: texteDoux, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
            if (onReserver != null) ...[
              const SizedBox(width: 8),
              FilledButton(
                onPressed: onReserver,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(tr('Réserver')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

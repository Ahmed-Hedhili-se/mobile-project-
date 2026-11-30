import 'package:flutter/material.dart';

import '../../api.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../session.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/plan_pharmacies.dart';
import 'pharmacie_sheet.dart';
import 'reserver_sheet.dart';
import 'resultats_screen.dart';

/// DS3 pour toute une ordonnance. Trois cas :
/// des officines ont tout (carte + liste) ; trouvés en partie (officines par médicament,
/// les introuvables en « Rupture ») ; rupture dans la zone (« Élargir la zone » ou « M'alerter »).
class ResultatsOrdonnanceScreen extends StatefulWidget {
  const ResultatsOrdonnanceScreen({
    super.key,
    required this.ordonnance,
    required this.delegation,
  });

  final Ordonnance ordonnance;
  final String delegation;

  @override
  State<ResultatsOrdonnanceScreen> createState() =>
      _ResultatsOrdonnanceScreenState();
}

class _ResultatsOrdonnanceScreenState extends State<ResultatsOrdonnanceScreen> {
  int _niveau = 1;
  late List<Medicament> _cherches = [
    for (final l in widget.ordonnance.lignes) l.medicament,
  ];
  RechercheMultiple? _recherche;
  Pharmacie? _selection;
  Object? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() => _erreur = null);
    try {
      final r = await api.rechercherPlusieurs(
        [for (final m in _cherches) m.id],
        widget.delegation,
        niveau: _niveau,
      );
      if (mounted) setState(() => _recherche = r);
    } catch (e) {
      if (mounted) setState(() => _erreur = e);
    }
  }

  /// DS3, étapes 16 à 18 : on ne relance que les médicaments manquants.
  void _elargirManquants() {
    setState(() {
      _cherches = _recherche!.manquants;
      _niveau++;
      _recherche = null;
      _selection = null;
    });
    _charger();
  }

  Future<void> _alerter(Medicament m) async {
    try {
      await api.suivre(m, widget.delegation, _niveau, session.profilActif);
      if (mounted) {
        afficherMessage(
          context,
          trf(
            'C\'est noté : vous serez prévenu dès que {m} revient dans la zone.',
            {'m': m.libelle},
          ),
        );
      }
    } catch (e) {
      if (mounted) afficherMessage(context, e.toString(), erreur: true);
    }
  }

  Future<void> _reserver(Pharmacie p, Medicament m) async {
    await reserverDans(
      context,
      pharmacie: p,
      medicament: m,
      ordonnance: widget.ordonnance,
      delegation: widget.delegation,
      niveau: _niveau,
    );
    if (mounted) _charger();
  }

  /// Une officine a tout : on choisit le médicament à réserver (une réservation par médicament).
  void _reserverIci(Pharmacie p) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (feuille) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                p.nom,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                tr('Réservez chaque médicament dans cette officine.'),
                style: const TextStyle(color: texteDoux),
              ),
              const SizedBox(height: 12),
              Panneau(
                lignes: [
                  for (final m in _cherches)
                    ListTile(
                      title: Text(m.libelle),
                      trailing: FilledButton(
                        onPressed: () {
                          Navigator.of(feuille).pop();
                          _reserver(p, m);
                        },
                        child: Text(tr('Réserver')),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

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
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                EnTeteEncre(
                  children: [
                    TitreEnTete(
                      tr('Mon ordonnance'),
                      sousTitre: r == null ? null : tr(r.zone.zone),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: _erreur != null
                      ? MessageErreur(_erreur!, reessayer: _charger)
                      : r == null
                      ? const Chargement()
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: switch (r.cas) {
                            CasRecherche.complet => _complet(r),
                            CasRecherche.partiel => _parMedicament(r),
                            CasRecherche.rupture => _rupture(r),
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(String texte) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
    child: Text(
      texte,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
    ),
  );

  List<Widget> _complet(RechercheMultiple r) => [
    _section(
      _cherches.length > 1
          ? tr('Ces officines ont tous vos médicaments')
          : tr('Ces officines ont le médicament'),
    ),
    PlanPharmacies(
      zone: r.zone,
      pharmacies: r.officinesCompletes,
      selection: _selection,
      onSelection: (p) => setState(() => _selection = p),
    ),
    const SizedBox(height: 12),
    Panneau(
      lignes: [
        for (final p in [
          ?_selection,
          ...r.officinesCompletes.where((p) => p.id != _selection?.id),
        ])
          LignePharmacie(
            p,
            onTap: () => afficherPharmacie(context, p),
            onReserver: p.reservable
                ? () => _cherches.length > 1
                      ? _reserverIci(p)
                      : _reserver(p, _cherches.first)
                : null,
          ),
      ],
    ),
    if (r.zone.peutElargir)
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton.icon(
          onPressed: () {
            setState(() {
              _niveau++;
              _recherche = null;
              _selection = null;
            });
            _charger();
          },
          icon: const Icon(Icons.radar_rounded),
          label: Text(tr('Élargir la zone')),
        ),
      ),
  ];

  List<Widget> _parMedicament(RechercheMultiple r) => [
    Text(
      tr('Aucune officine n\'a tout. Voici où trouver chaque médicament.'),
      style: const TextStyle(color: texteDoux),
    ),
    for (final s in r.medicaments) ...[
      _section(s.medicament.libelle),
      if (s.rupture)
        _CarteRupture(onAlerter: () => _alerter(s.medicament))
      else
        Panneau(
          lignes: [
            for (final p in s.pharmacies.take(5))
              LignePharmacie(
                p,
                onTap: () => afficherPharmacie(
                  context,
                  p,
                  medicament: s.medicament,
                  onReserver: p.reservable
                      ? () => _reserver(p, s.medicament)
                      : null,
                ),
                onReserver: p.reservable
                    ? () => _reserver(p, s.medicament)
                    : null,
              ),
          ],
        ),
    ],
    if (r.manquants.isNotEmpty && r.zone.peutElargir)
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: bleuZone),
          onPressed: _elargirManquants,
          icon: const Icon(Icons.radar_rounded),
          label: Text(tr('Élargir la zone pour les manquants')),
        ),
      ),
  ];

  List<Widget> _rupture(RechercheMultiple r) => [
    MessageEtat(
      icone: Icons.inventory_2_outlined,
      couleur: briqueNon,
      titre: tr('Personne ne l\'a en stock dans cette zone'),
    ),
    for (final s in r.medicaments) ...[
      _section(s.medicament.libelle),
      _CarteRupture(onAlerter: () => _alerter(s.medicament)),
    ],
    if (r.zone.peutElargir)
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: bleuZone),
          onPressed: _elargirManquants,
          icon: const Icon(Icons.radar_rounded),
          label: Text(tr('Élargir la zone')),
        ),
      ),
  ];
}

class _CarteRupture extends StatelessWidget {
  const _CarteRupture({required this.onAlerter});

  final VoidCallback onAlerter;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      children: [
        Etiquette(tr('Rupture'), couleur: briqueNon, point: true),
        const Spacer(),
        FilledButton.icon(
          onPressed: onAlerter,
          icon: const Icon(Icons.notifications_active_outlined),
          label: Text(tr('M\'alerter')),
        ),
      ],
    ),
  );
}

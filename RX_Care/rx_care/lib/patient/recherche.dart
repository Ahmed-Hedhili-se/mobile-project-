/// DS2 · Zone (E6), résultats (E7), fiche pharmacie et réservation (E8), élargissement (E9).
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../commun.dart';
import '../connexion.dart';
import '../widgets/design.dart';
import 'accueil.dart';
import 'reservations.dart';
import '../langue.dart';

const rayons = [5, 10, 25, 50];

class Zone {
  const Zone.gps(this.lat, this.lng, [this.rayonKm = 5])
      : gouvernorat = null,
        delegation = null;
  const Zone.manuelle(this.gouvernorat, [this.delegation])
      : lat = null,
        lng = null,
        rayonKm = 5;

  final double? lat, lng;
  final int rayonKm;
  final String? gouvernorat, delegation;

  /// Pour un titre ; [libelle] s'insère dans une phrase.
  String get nom => lat != null ? tr('{r} km autour de vous', {'r': rayonKm}) : (delegation ?? tr('Gouvernorat {g}', {'g': gouvernorat}));
  String get libelle => lat != null
      ? tr('à moins de {r} km', {'r': rayonKm})
      : (delegation != null ? tr('à {d}', {'d': delegation}) : tr('dans le gouvernorat {g}', {'g': gouvernorat}));

  /// Zones plus larges, de la plus proche à la plus étendue.
  List<Zone> plusLarges() => lat != null
      ? [for (final r in rayons.where((r) => r > rayonKm)) Zone.gps(lat, lng, r)]
      : [if (delegation != null) Zone.manuelle(gouvernorat)];

  Zone? elargie() => plusLarges().firstOrNull;

  Map<String, String> get query => lat != null
      ? {'lat': '$lat', 'lng': '$lng', 'rayonKm': '$rayonKm'}
      : {'gouvernorat': gouvernorat!, 'delegation': ?delegation};
}

Future<List> _zones() async => await api.get('/zones') as List;

/// E6 · Où chercher ?
class ChoisirZone extends StatefulWidget {
  const ChoisirZone(this.lignes, {super.key, this.ordonnance = false});
  final List<LigneDemande> lignes;
  final bool ordonnance;

  @override
  State<ChoisirZone> createState() => _ChoisirZoneState();
}

class _ChoisirZoneState extends State<ChoisirZone> {
  Zone? _choix;
  String? _cle = reglages.zoneDefaut;

  void _chercher(Zone z) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => Resultats(widget.lignes, z)));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Où chercher ?'))),
        body: Chargeur<List>(
          charger: _zones,
          construire: (context, zones, _) {
            final gouvernorats = <String, int>{};
            for (final z in zones) {
              gouvernorats.update(z['gouvernorat'], (n) => n + z['officines'] as int, ifAbsent: () => z['officines']);
            }
            return [
              if (widget.ordonnance) const Etapes(3),
              const CarteIllustree(hauteur: 160),
              const SizedBox(height: 12),
              BoutonAction(tr('Utiliser ma position'), secondaire: true, icone: Icons.my_location, action: () async {
                final p = await positionActuelle();
                if (!mounted) return;
                if (p == null) return message(this.context, tr('Position indisponible : choisissez une zone ci-dessous'));
                _chercher(Zone.gps(p.latitude, p.longitude));
              }),
              const SizedBox(height: 12),
              if (zones.isEmpty) Text(tr('Aucune officine inscrite pour le moment.')),
              for (final z in zones)
                _option('${z['gouvernorat']}|${z['delegation']}', z['delegation'], tr('Délégation · {g}', {'g': z['gouvernorat']}),
                    z['officines'], Zone.manuelle(z['gouvernorat'], z['delegation'])),
              for (final g in gouvernorats.entries)
                _option('${g.key}|', tr('Tout le gouvernorat'), g.key, g.value, Zone.manuelle(g.key)),
              Bandeau(tr('Votre nom et votre numéro ne sont pas transmis aux pharmacies.'), couleur: turquoise),
              FilledButton.icon(
                onPressed: _choix == null ? null : () => _chercher(_choix!),
                icon: const Icon(Icons.search),
                label: Text(tr('Chercher dans cette zone')),
              ),
            ];
          },
        ),
      );

  Widget _option(String cle, String titre, String sousTitre, int nombre, Zone zone) {
    if (_cle == cle) _choix = zone;
    return Tuile(
      selectionnee: _cle == cle,
      icone: _cle == cle ? Icons.radio_button_checked : Icons.radio_button_off,
      titre: titre,
      sousTitre: sousTitre,
      fin: Pastille(nombre > 1 ? tr('{n} pharmacies', {'n': nombre}) : tr('1 pharmacie'), turquoise),
      onTap: () => setState(() {
        _cle = cle;
        _choix = zone;
      }),
    );
  }
}

Future<bool> creerAlertes(BuildContext context, List<String> medicamentIds, Zone zone) async {
  var gouvernorat = zone.gouvernorat, delegation = zone.delegation;
  if (delegation == null) {
    final zones = await _zones();
    if (!context.mounted) return false;
    final z = await showDialog<Map>(
      context: context,
      builder: (context) => SimpleDialog(title: Text(tr('Être alerté pour quelle zone ?')), children: [
        for (final z in zones)
          SimpleDialogOption(
              onPressed: () => Navigator.pop(context, z), child: Text('${z['delegation']} (${z['gouvernorat']})')),
      ]),
    );
    if (z == null) return false;
    gouvernorat = z['gouvernorat'];
    delegation = z['delegation'];
  }
  if (!context.mounted || !await identifierPatient(context)) return false;
  for (final id in medicamentIds) {
    await api.post('/alertes',
        role: Role.patient, corps: {'medicamentId': id, 'gouvernorat': gouvernorat, 'delegation': delegation});
  }
  return true;
}

/// E7 · Résultats.
class Resultats extends StatefulWidget {
  const Resultats(this.lignes, this.zone, {super.key});
  final List<LigneDemande> lignes;
  final Zone zone;

  @override
  State<Resultats> createState() => _ResultatsState();
}

class _ResultatsState extends State<Resultats> {
  late Zone _zone = widget.zone;
  bool _carte = false;

  String _nom(String id) => widget.lignes.firstWhere((l) => l.medicamentId == id).nom;

  Future<void> _elargir(List ruptures) async {
    final z = await Navigator.push<Zone>(
        context,
        MaterialPageRoute(
            builder: (_) => ElargirRecherche(
                {for (final id in ruptures) id as String: _nom(id)}, _zone)));
    if (z != null && mounted) setState(() => _zone = z);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Résultats'))),
        body: Chargeur<Map>(
          key: ValueKey(_zone),
          charger: () async => await api.get('/recherche', query: {
            'medicaments': widget.lignes.map((l) => l.medicamentId!).join(','),
            ..._zone.query,
          }) as Map,
          construire: (context, d, _) {
            final officines = d['officines'] as List;
            final ruptures = d['enRupture'] as List;
            final trouves = widget.lignes.length - ruptures.length;
            return [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('{t} sur {n} trouvé(s)', {'t': trouves, 'n': widget.lignes.length}),
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    Text(tr('Recherche {zone} · {n} pharmacie(s)', {'zone': _zone.libelle, 'n': officines.length})),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                        value: trouves / widget.lignes.length, minHeight: 8, borderRadius: BorderRadius.circular(8)),
                  ]),
                ),
              ),
              Segments<bool>(
                  choix: {false: tr('Liste'), true: tr('Carte')},
                  valeur: _carte,
                  onChange: (v) => setState(() => _carte = v)),
              if (ruptures.isNotEmpty)
                Bandeau(tr('{noms} : introuvable {zone}.', {'noms': ruptures.map((id) => _nom(id)).join(', '), 'zone': _zone.libelle}),
                    action: TextButton.icon(
                        onPressed: () => _elargir(ruptures),
                        icon: const Icon(Icons.zoom_out_map),
                        label: Text(tr('Élargir ou être alerté')))),
              if (officines.isEmpty) Text(tr('Aucune pharmacie de cette zone n\'a ces médicaments.')),
              if (_carte && officines.isNotEmpty)
                SizedBox(height: 420, child: VraieCarte(officines, zone: _zone, onChoix: (o) => _ouvrir(o)))
              else
                for (final o in officines) _carteOfficine(o),
            ];
          },
        ),
      );

  void _ouvrir(Map o) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => FichePharmacie(o, widget.lignes, _zone)));

  Widget _carteOfficine(Map o) {
    final off = o['officine'];
    final ouverture = ouvertureOfficine(off['horaires']);
    final complet = o['couverture'].split('/').first == '${widget.lignes.length}';
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _ouvrir(o),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(off['nom'], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
              Pastille(o['couverture'], complet ? vert : ambre),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.place_outlined, size: 16),
              const SizedBox(width: 4),
              Expanded(
                  child: Text('${o['distanceKm'] == null ? off['adresse'] : tr('{d} km', {'d': o['distanceKm']})} · ${ouverture.texte}')),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final l in widget.lignes) pastilleNiveau(o['lignes'][l.medicamentId]['niveau'], l.nom),
            ]),
          ]),
        ),
      ),
    );
  }
}

Pastille pastilleNiveau(String niveau, String texte) => switch (niveau) {
      'DISPONIBLE' => Pastille(texte, vert),
      'PEU_DE_STOCK' => Pastille(tr('{t} · peu', {'t': texte}), ambre),
      _ => Pastille(texte, orange),
    };

LatLng _point(Map position) =>
    LatLng((position['coordinates'][1] as num).toDouble(), (position['coordinates'][0] as num).toDouble());

class VraieCarte extends StatelessWidget {
  const VraieCarte(this.officines, {super.key, this.zone, this.onChoix});
  final List officines;
  final Zone? zone;
  final void Function(Map)? onChoix;

  @override
  Widget build(BuildContext context) => FlutterMap(
        options: MapOptions(
          initialCenter: zone?.lat != null ? LatLng(zone!.lat!, zone!.lng!) : _point(officines.first['officine']['position']),
          initialZoom: onChoix == null ? 15 : 12,
        ),
        children: [
          // shortcut: tuiles publiques OpenStreetMap, prévoir un fournisseur dédié avant la mise en production.
          TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'tn.supcom.rx_care'),
          MarkerLayer(markers: [
            if (zone?.lat != null)
              Marker(
                point: LatLng(zone!.lat!, zone!.lng!),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: const [BoxShadow(color: Color(0x552563EB), blurRadius: 12, spreadRadius: 4)],
                  ),
                ),
              ),
            for (final o in officines)
              Marker(
                point: _point(o['officine']['position']),
                width: 52,
                height: 52,
                child: Tooltip(
                  message: o['officine']['nom'],
                  child: GestureDetector(
                    onTap: onChoix == null ? null : () => onChoix!(o),
                    child: const MarqueRx(taille: 46),
                  ),
                ),
              ),
          ]),
          const Align(
            alignment: Alignment.topRight,
            child: ColoredBox(color: Colors.white, child: Text(' © OpenStreetMap ', style: TextStyle(color: bleuMarine, fontSize: 11))),
          ),
        ],
      );
}

Future<void> itineraire(BuildContext context, Map position) async {
  final p = _point(position);
  final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${p.latitude},${p.longitude}');
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && context.mounted) {
    message(context, tr('Impossible d\'ouvrir l\'itinéraire'));
  }
}

/// E8 · Disponibilité dans une officine et réservation (DS3).
class FichePharmacie extends StatefulWidget {
  const FichePharmacie(this.resultat, this.lignes, this.zone, {super.key});
  final Map resultat;
  final List<LigneDemande> lignes;
  final Zone zone;

  @override
  State<FichePharmacie> createState() => _FichePharmacieState();
}

class _FichePharmacieState extends State<FichePharmacie> {
  late final _choisies = {
    for (final l in widget.lignes)
      if (_niveau(l) != 'RUPTURE') l.medicamentId!: l.quantite.clamp(1, l.maximum)
  };

  String _niveau(LigneDemande l) => widget.resultat['lignes'][l.medicamentId]['niveau'];

  Future<void> _reserver() async {
    if (!await identifierPatient(context)) return;
    final r = await api.post('/reservations', role: Role.patient, corps: {
      'officineId': widget.resultat['officine']['id'],
      'lignes': [
        for (final l in widget.lignes)
          if (_choisies.containsKey(l.medicamentId))
            {
              'medicamentId': l.medicamentId,
              'quantite': _choisies[l.medicamentId],
              if (l.prescrite != null) 'quantitePrescrite': l.prescrite,
            }
      ],
    });
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => DetailReservation(r['_id'])));
  }

  @override
  Widget build(BuildContext context) {
    final off = widget.resultat['officine'];
    final ouverture = ouvertureOfficine(off['horaires']);
    final distance = widget.resultat['distanceKm'];
    return Scaffold(
      appBar: AppBar(),
      body: Column(children: [
        SizedBox(height: 200, child: VraieCarte([widget.resultat])),
        Expanded(
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: ListView(padding: const EdgeInsets.all(20), children: [
              Row(children: [
                Expanded(child: Text(off['nom'], style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800))),
                Pastille(ouverture.ouverte ? tr('Ouverte') : tr('Fermée'), ouverture.ouverte ? vert : orange),
              ]),
              Text('${off['adresse']}${distance == null ? '' : ' · ${tr('{d} km', {'d': distance})}'}'),
              if (ouverture.ouverte) Text(ouverture.texte),
              TitreSection(tr('Votre demande ici')),
              if (off['enPause'] == true) Bandeau(tr('Cette officine a mis les réservations en pause.')),
              for (final l in widget.lignes) _ligne(l),
              const SizedBox(height: 8),
              Text(tr('ⓘ Réponse sous 15 min, puis 2 h pour retirer. Paiement au comptoir, ordonnance originale à présenter.'),
                  style: TextStyle(fontSize: 13)),
              const SizedBox(height: 14),
              BoutonAction(tr('Réserver ({n})', {'n': _choisies.length}),
                  action: off['enPause'] == true || _choisies.isEmpty ? null : _reserver),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                  onPressed: () => itineraire(context, off['position']),
                  icon: const Icon(Icons.near_me_outlined),
                  label: Text(tr('Itinéraire'))),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _ligne(LigneDemande l) {
    final info = widget.resultat['lignes'][l.medicamentId];
    final disponible = info['niveau'] != 'RUPTURE';
    final maj = info['misAJourLe'];
    final choisie = _choisies.containsKey(l.medicamentId);
    return Column(children: [
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: choisie,
        onChanged: disponible
            ? (v) => setState(() => v! ? _choisies[l.medicamentId!] = l.quantite.clamp(1, l.maximum) : _choisies.remove(l.medicamentId))
            : null,
        title: Text(l.nom, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text([
          switch (info['niveau']) { 'DISPONIBLE' => tr('Disponible'), 'PEU_DE_STOCK' => tr('Peu de stock'), _ => tr('Non disponible dans cette pharmacie') },
          if (disponible && maj != null) tr('mis à jour {d}', {'d': dateCourte(maj)}),
          if (info['donneesAnciennes'] == true) tr('(données anciennes)'),
        ].join(' · ')),
        secondary: choisie
            ? Quantite(
                valeur: _choisies[l.medicamentId]!,
                max: l.maximum,
                onChange: (v) => setState(() => _choisies[l.medicamentId!] = v))
            : null,
      ),
      const Divider(height: 1),
    ]);
  }
}

/// E9 · Élargir la recherche et/ou être alerté du retour en stock.
class ElargirRecherche extends StatefulWidget {
  const ElargirRecherche(this.manquants, this.zone, {super.key});

  /// id → nom des médicaments introuvables.
  final Map<String, String> manquants;
  final Zone zone;

  @override
  State<ElargirRecherche> createState() => _ElargirRechercheState();
}

class _ElargirRechercheState extends State<ElargirRecherche> {
  late final _zonesPlusLarges = widget.zone.plusLarges();
  late Zone? _choix = _zonesPlusLarges.firstOrNull;
  late bool _alerte = _zonesPlusLarges.isEmpty;

  Future<void> _valider() async {
    if (_alerte) {
      if (!await creerAlertes(context, widget.manquants.keys.toList(), widget.zone)) return;
      if (!mounted) return;
      message(context, tr('Alerte créée : vous serez prévenu du retour en stock'));
    }
    if (mounted) Navigator.pop(context, _choix);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(leading: const CloseButton(), title: Text(tr('Élargir la recherche'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          for (final nom in widget.manquants.values)
            Tuile(icone: Icons.vaccines_outlined, titre: nom, sousTitre: tr('Introuvable {zone}', {'zone': widget.zone.libelle})),
          const CarteIllustree(hauteur: 180, cercles: 3, epingles: false),
          const SizedBox(height: 12),
          Tuile(icone: Icons.radio_button_off, titre: widget.zone.nom, sousTitre: tr('Zone actuelle · déjà consultée')),
          for (final z in _zonesPlusLarges)
            Tuile(
              selectionnee: _choix?.libelle == z.libelle,
              icone: _choix?.libelle == z.libelle ? Icons.radio_button_checked : Icons.radio_button_off,
              titre: z.nom,
              onTap: () => setState(() => _choix = z),
            ),
          if (_zonesPlusLarges.isEmpty) Bandeau(tr('C\'est déjà la zone la plus large.')),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('M\'alerter dès le retour en stock')),
            value: _alerte,
            onChanged: (v) => setState(() => _alerte = v),
          ),
          const SizedBox(height: 12),
          BoutonAction(_choix == null ? tr('Créer l\'alerte') : tr('Chercher {zone}', {'zone': _choix!.libelle}),
              icone: Icons.zoom_out_map, action: _choix == null && !_alerte ? null : _valider),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Plus tard'))),
        ]),
      );
}

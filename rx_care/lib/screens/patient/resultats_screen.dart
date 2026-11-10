import 'dart:async';

import 'package:flutter/material.dart';

import '../../api.dart';
import '../../config.dart';
import '../../format.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/croix_led.dart';

/// Tableau en direct des pharmacies qui ont le médicament demandé.
class ResultatsScreen extends StatefulWidget {
  const ResultatsScreen({super.key, required this.demandeInitiale});

  final Demande demandeInitiale;

  @override
  State<ResultatsScreen> createState() => _ResultatsScreenState();
}

class _ResultatsScreenState extends State<ResultatsScreen> {
  late Demande _demande = widget.demandeInitiale;
  Timer? _minuterie;
  bool _elargissement = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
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
      final d = await api.demande(_demande.id);
      if (!mounted) return;
      setState(() {
        _demande = d;
        _erreur = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _erreur = e.message);
      if (e.statusCode == 404) _minuterie?.cancel();
    }
  }

  Future<void> _elargir() async {
    setState(() => _elargissement = true);
    try {
      final d = await api.elargir(_demande.id);
      if (!mounted) return;
      setState(() => _demande = d);
      afficherMessage(context, 'Recherche élargie : ${d.zone}');
    } catch (e) {
      if (mounted) afficherMessage(context, e.toString(), erreur: true);
    } finally {
      if (mounted) setState(() => _elargissement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _demande;
    final trouve = d.disponibilites.isNotEmpty;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: RefreshIndicator(
            onRefresh: _rafraichir,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 120),
              children: [
                EnTeteEncre(
                  action: _EtatDirect(trouve: trouve),
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: NomMedicament(
                            d.medicament,
                            blanc: true,
                            grand: true,
                          ),
                        ),
                        const SizedBox(width: 12),
                        CroixLed(
                          taille: 56,
                          animee: !trouve,
                          allumee: trouve || d.pharmaciesContactees > 0,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _EchelleZone(demande: d),
                  ],
                ),
                if (_erreur != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Text(
                      _erreur!,
                      style: const TextStyle(color: briqueNon),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                  child: trouve
                      ? _Trouvees(demande: d)
                      : _EnAttente(demande: d),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: d.peutElargir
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
                        minimumSize: const Size.fromHeight(56),
                      ),
                      onPressed: _elargissement ? null : _elargir,
                      icon: _elargissement
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.radar_rounded),
                      label: Text('Élargir à ${d.zoneSuivante}'),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

/// Indicateur « en direct » en haut à droite de l'en-tête.
class _EtatDirect extends StatelessWidget {
  const _EtatDirect({required this.trouve});

  final bool trouve;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: vertNeon,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: vertNeon, blurRadius: 8)],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            trouve ? 'Mis à jour en direct' : 'En attente des réponses',
            style: const TextStyle(color: Colors.white, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}

/// Les quatre niveaux de zone, avec le niveau actuel mis en avant.
class _EchelleZone extends StatelessWidget {
  const _EchelleZone({required this.demande});

  final Demande demande;

  static const _etapes = ['Délégation', 'Gouvernorat', 'Voisins', 'Tunisie'];

  @override
  Widget build(BuildContext context) {
    final niveau = demande.niveau;
    final blancDoux = Colors.white.withValues(alpha: 0.72);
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
                demande.zone,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ),
            Text(
              pluriel(
                demande.pharmaciesContactees,
                'pharmacie prévenue',
                'pharmacies prévenues',
              ),
              style: TextStyle(color: blancDoux, fontSize: 13),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var i = 0; i < _etapes.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      curve: Curves.easeOutCubic,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i < niveau
                            ? bleuZoneClair
                            : Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _etapes[i],
                      style: TextStyle(
                        color: i == niveau - 1
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.45),
                        fontSize: 12,
                        fontWeight: i == niveau - 1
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

class _EnAttente extends StatelessWidget {
  const _EnAttente({required this.demande});

  final Demande demande;

  @override
  Widget build(BuildContext context) {
    final aucunePharmacie = demande.pharmaciesContactees == 0;
    final String titre;
    final String texte;
    if (aucunePharmacie) {
      titre = 'Aucune pharmacie RX Care dans cette zone';
      texte = 'Élargissez la recherche pour prévenir les pharmacies voisines.';
    } else if (demande.reponsesTotal == 0) {
      titre = 'Les pharmacies vérifient leur stock';
      texte =
          'Votre demande est arrivée chez ${pluriel(demande.pharmaciesContactees, 'pharmacie')}. '
          'Gardez cette page ouverte : les réponses s\'affichent toutes seules.';
    } else {
      titre = 'Pas encore trouvé dans cette zone';
      texte =
          '${pluriel(demande.reponsesTotal, 'pharmacie a', 'pharmacies ont')} '
          'répondu sans l\'avoir. Attendez les autres réponses ou élargissez la zone.';
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: MessageEtat(
        icone: aucunePharmacie
            ? Icons.location_off_outlined
            : Icons.hourglass_top_rounded,
        couleur: aucunePharmacie ? bleuZone : vertCroix,
        titre: titre,
        texte: texte,
      ),
    );
  }
}

class _Trouvees extends StatelessWidget {
  const _Trouvees({required this.demande});

  final Demande demande;

  @override
  Widget build(BuildContext context) {
    final n = demande.disponibilites.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(
            n > 1
                ? '$n pharmacies l\'ont, la plus proche en premier'
                : 'Une pharmacie l\'a',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
        ),
        Panneau(
          lignes: [
            for (final dispo in demande.disponibilites) _LignePharmacie(dispo),
          ],
        ),
      ],
    );
  }
}

class _LignePharmacie extends StatelessWidget {
  const _LignePharmacie(this.dispo);

  final Disponibilite dispo;

  @override
  Widget build(BuildContext context) {
    final km = distance(dispo.distanceKm);
    final (valeur, unite) = km.endsWith(' km')
        ? (km.substring(0, km.length - 3), 'km')
        : (km.substring(0, km.length - 2), 'm');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 16, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFE3F3EA),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.local_pharmacy_rounded, color: vertCroix),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dispo.pharmacieNom,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  dispo.adresse,
                  style: const TextStyle(color: texteDoux, fontSize: 13.5),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PastilleStatut(dispo.statut),
                    Text(
                      'Confirmé ${ilYa(dispo.confirmeLe)}',
                      style: const TextStyle(color: texteDoux, fontSize: 12.5),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: valeur,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.5,
                  ),
                ),
                TextSpan(
                  text: ' $unite',
                  style: const TextStyle(color: texteDoux, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

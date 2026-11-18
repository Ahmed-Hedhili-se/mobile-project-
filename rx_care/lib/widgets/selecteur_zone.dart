import 'package:flutter/material.dart';

import '../api.dart';
import '../i18n.dart';
import '../models.dart';
import '../session.dart';
import '../theme.dart';
import 'communs.dart';

/// Délégation choisie, avec son gouvernorat (pour l'affichage).
class ZoneChoisie {
  const ZoneChoisie(this.gouvernorat, this.delegation);

  final Gouvernorat gouvernorat;
  final Delegation delegation;

  String get libelle => '${delegation.nom}, ${gouvernorat.nom}';

  /// Zone enregistrée dans un profil (sans recharger la liste des zones).
  static ZoneChoisie? depuisProfil(Profil p) => p.aUneZone
      ? ZoneChoisie(
          Gouvernorat(p.gouvernorat!, p.gouvernoratNom!, const []),
          Delegation(p.delegation!, p.delegationNom!),
        )
      : null;
}

/// Ouvre la feuille « Où êtes-vous ? » et renvoie la délégation choisie.
Future<ZoneChoisie?> choisirZone(
  BuildContext context, {
  ZoneChoisie? actuelle,
  String? titre,
}) {
  return showModalBottomSheet<ZoneChoisie>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _FeuilleZone(actuelle: actuelle, titre: titre),
  );
}

/// Bouton « épingle » qui affiche la zone et permet de la changer.
/// Pensé pour les en-têtes sombres.
class BoutonZone extends StatelessWidget {
  const BoutonZone({super.key, required this.zone, required this.onChanged});

  final ZoneChoisie? zone;
  final ValueChanged<ZoneChoisie> onChanged;

  @override
  Widget build(BuildContext context) {
    final z = zone;
    return Material(
      color: Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () async {
          final choix = await choisirZone(context, actuelle: z);
          if (choix != null) onChanged(choix);
        },
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 14, 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: bleuZone.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.location_on_rounded,
                  color: bleuZoneClair,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  z == null ? tr('Choisir ma délégation') : z.libelle,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: z == null ? FontWeight.w400 : FontWeight.w600,
                  ),
                ),
              ),
              Text(
                z == null ? tr('Choisir') : tr('Changer'),
                style: const TextStyle(
                  color: bleuZoneClair,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeuilleZone extends StatefulWidget {
  const _FeuilleZone({this.actuelle, this.titre});

  final ZoneChoisie? actuelle;
  final String? titre;

  @override
  State<_FeuilleZone> createState() => _FeuilleZoneState();
}

class _FeuilleZoneState extends State<_FeuilleZone> {
  late Future<List<Gouvernorat>> _zones = api.zones();
  late String? _gouvernorat = widget.actuelle?.gouvernorat.code;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: FutureBuilder<List<Gouvernorat>>(
          future: _zones,
          builder: (context, snap) {
            if (snap.hasError) {
              return MessageErreur(
                snap.error!,
                reessayer: () => setState(() => _zones = api.zones()),
              );
            }
            if (!snap.hasData) return const Chargement();
            final zones = snap.data!;
            final g = zones.where((z) => z.code == _gouvernorat).firstOrNull;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.titre ?? tr('Où êtes-vous ?'),
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    'Les pharmacies de votre délégation sont cherchées en premier.',
                  ),
                  style: TextStyle(color: texteDoux),
                ),
                const SizedBox(height: 20),
                _Legende(tr('Gouvernorat')),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final z in zones)
                      _Puce(
                        texte: z.nom,
                        choisie: z.code == _gouvernorat,
                        onTap: () => setState(() => _gouvernorat = z.code),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                _Legende(tr('Délégation')),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: g == null
                      ? Padding(
                          key: const ValueKey('vide'),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            tr('Choisissez d\'abord un gouvernorat.'),
                            style: TextStyle(color: texteDoux),
                          ),
                        )
                      : Wrap(
                          key: ValueKey(g.code),
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final d in g.delegations)
                              _Puce(
                                texte: d.nom,
                                choisie:
                                    widget.actuelle?.delegation.code == d.code,
                                bleue: true,
                                onTap: () => Navigator.of(
                                  context,
                                ).pop(ZoneChoisie(g, d)),
                              ),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Legende extends StatelessWidget {
  const _Legende(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      texte,
      style: const TextStyle(
        color: texteDoux,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

class _Puce extends StatelessWidget {
  const _Puce({
    required this.texte,
    required this.choisie,
    required this.onTap,
    this.bleue = false,
  });

  final String texte;
  final bool choisie;
  final bool bleue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = bleue ? bleuZone : encre;
    return Material(
      color: choisie ? accent : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: choisie ? accent : trait),
          ),
          child: Text(
            texte,
            style: TextStyle(
              color: choisie ? Colors.white : encre,
              fontWeight: choisie ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../api.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../session.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/selecteur_zone.dart';
import 'pharmacie_sheet.dart';
import 'zone_profil.dart';

/// Pharmacies de garde aujourd'hui autour du profil actif.
class GardeScreen extends StatefulWidget {
  const GardeScreen({super.key});

  @override
  State<GardeScreen> createState() => _GardeScreenState();
}

class _GardeScreenState extends State<GardeScreen> {
  Future<Garde>? _garde;
  int _niveau = 2;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  Future<void> _charger() async {
    final delegation = await delegationPourRecherche(context);
    if (delegation == null) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    setState(() => _garde = api.garde(delegation, niveau: _niveau));
  }

  @override
  Widget build(BuildContext context) {
    final profil = session.profilActif;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              EnTeteEncre(
                children: [
                  TitreEnTete(
                    tr('Pharmacies de garde'),
                    sousTitre: tr(
                      'Ouvertes aujourd\'hui, jour et nuit. Leur stock est visible comme les autres.',
                    ),
                  ),
                  const SizedBox(height: 16),
                  BoutonZone(
                    zone: ZoneChoisie.depuisProfil(profil),
                    onChanged: (z) {
                      enregistrerZone(profil, z);
                      _charger();
                    },
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text(tr('Ma délégation')),
                      selected: _niveau == 1,
                      onSelected: (_) {
                        _niveau = 1;
                        _charger();
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(tr('Tout le gouvernorat')),
                      selected: _niveau == 2,
                      onSelected: (_) {
                        _niveau = 2;
                        _charger();
                      },
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: _garde == null
                    ? const Chargement()
                    : FutureBuilder<Garde>(
                        future: _garde,
                        builder: (context, snap) {
                          if (snap.hasError) {
                            return MessageErreur(
                              snap.error!,
                              reessayer: _charger,
                            );
                          }
                          if (!snap.hasData) return const Chargement();
                          final liste = snap.data!.pharmacies;
                          if (liste.isEmpty) {
                            return MessageEtat(
                              icone: Icons.nightlight_round,
                              titre: tr(
                                'Aucune pharmacie de garde dans cette zone aujourd\'hui',
                              ),
                              action: TextButton(
                                onPressed: () {
                                  _niveau = 2;
                                  _charger();
                                },
                                child: Text(tr('Voir tout le gouvernorat')),
                              ),
                            );
                          }
                          return Panneau(
                            lignes: [
                              for (final p in liste)
                                ListTile(
                                  contentPadding:
                                      const EdgeInsetsDirectional.fromSTEB(
                                        14,
                                        8,
                                        8,
                                        8,
                                      ),
                                  leading: Container(
                                    width: 46,
                                    height: 46,
                                    decoration: BoxDecoration(
                                      color: encre.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Icon(
                                      Icons.nightlight_round,
                                      color: encre,
                                    ),
                                  ),
                                  title: Text(
                                    p.nom,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${p.adresse} · ${distance(p.distanceKm ?? 0)}',
                                    style: const TextStyle(color: texteDoux),
                                  ),
                                  trailing: IconButton(
                                    tooltip: tr('Itinéraire'),
                                    icon: const Icon(
                                      Icons.directions_rounded,
                                      color: bleuZone,
                                    ),
                                    onPressed: () =>
                                        ouvrirLien(context, lienItineraire(p)),
                                  ),
                                  onTap: () => afficherPharmacie(context, p),
                                ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

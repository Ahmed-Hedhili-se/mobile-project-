import 'package:flutter/material.dart';

import '../../api.dart';
import '../../format.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/selecteur_zone.dart';
import 'espace_pharmacien_screen.dart';

/// MVP : le pharmacien choisit sa pharmacie dans la liste.
/// (La connexion sécurisée par compte arrive dans la prochaine version.)
class ChoixPharmacieScreen extends StatefulWidget {
  const ChoixPharmacieScreen({super.key});

  @override
  State<ChoixPharmacieScreen> createState() => _ChoixPharmacieScreenState();
}

class _ChoixPharmacieScreenState extends State<ChoixPharmacieScreen> {
  ZoneChoisie? _zone;
  Future<List<Pharmacie>>? _pharmacies;

  void _choisirZone(ZoneChoisie z) {
    setState(() {
      _zone = z;
      _pharmacies = api.pharmacies(z.delegation.code);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              EnTeteEncre(
                children: [
                  const TitreEnTete(
                    'Espace pharmacien',
                    sousTitre:
                        'Retrouvez votre officine pour voir les demandes du quartier.',
                  ),
                  const SizedBox(height: 20),
                  BoutonZone(zone: _zone, onChanged: _choisirZone),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: _contenu(),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(32, 20, 32, 0),
                child: Text(
                  'Version pilote : les pharmacies sont des données de démonstration. '
                  'La connexion par compte arrive dans la prochaine version.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: texteDoux, fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _contenu() {
    final pharmacies = _pharmacies;
    if (pharmacies == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: MessageEtat(
          icone: Icons.storefront_rounded,
          couleur: bleuZone,
          titre: 'Dans quelle délégation est votre pharmacie ?',
          action: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: bleuZone),
            onPressed: () async {
              final z = await choisirZone(context);
              if (z != null) _choisirZone(z);
            },
            icon: const Icon(Icons.location_on_rounded),
            label: const Text('Choisir ma délégation'),
          ),
        ),
      );
    }
    return FutureBuilder<List<Pharmacie>>(
      future: pharmacies,
      builder: (context, snap) {
        if (snap.hasError) {
          return MessageErreur(
            snap.error!,
            reessayer: () => _choisirZone(_zone!),
          );
        }
        if (!snap.hasData) return const Chargement();
        final liste = snap.data!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(
                '${pluriel(liste.length, 'pharmacie')} à ${_zone!.delegation.nom}',
                style: const TextStyle(color: texteDoux, fontSize: 13.5),
              ),
            ),
            Panneau(
              lignes: [
                for (final p in liste)
                  ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
                    leading: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE3F3EA),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.storefront_rounded,
                        color: vertCroix,
                      ),
                    ),
                    title: Text(
                      p.nom,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16.5,
                      ),
                    ),
                    subtitle: Text(
                      p.adresse,
                      style: const TextStyle(color: texteDoux),
                    ),
                    trailing: const Icon(
                      Icons.arrow_forward_rounded,
                      color: encre,
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => EspacePharmacienScreen(pharmacie: p),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

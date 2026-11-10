import 'dart:async';

import 'package:flutter/material.dart';

import '../../api.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/selecteur_zone.dart';
import 'resultats_screen.dart';

/// Zone conservée pendant la session, pour ne pas la redemander.
ZoneChoisie? _derniereZone;

class RechercheScreen extends StatefulWidget {
  const RechercheScreen({super.key});

  @override
  State<RechercheScreen> createState() => _RechercheScreenState();
}

class _RechercheScreenState extends State<RechercheScreen> {
  final _champ = TextEditingController();
  Timer? _attente;
  ZoneChoisie? _zone = _derniereZone;
  late Future<List<Medicament>> _resultats = api.medicaments('');
  String? _envoiEnCours;

  @override
  void dispose() {
    _attente?.cancel();
    _champ.dispose();
    super.dispose();
  }

  void _rechercher(String texte) {
    _attente?.cancel();
    _attente = Timer(const Duration(milliseconds: 300), () {
      setState(() => _resultats = api.medicaments(texte));
    });
  }

  void _changerZone(ZoneChoisie z) {
    _derniereZone = z;
    setState(() => _zone = z);
  }

  Future<void> _demander(Medicament m) async {
    var zone = _zone;
    // Sans zone, on la demande d'abord, puis on envoie directement.
    if (zone == null) {
      zone = await choisirZone(context);
      if (zone == null || !mounted) return;
      _changerZone(zone);
    }
    setState(() => _envoiEnCours = m.id);
    try {
      final demande = await api.creerDemande(m.id, zone.delegation.code);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ResultatsScreen(demandeInitiale: demande),
        ),
      );
    } catch (e) {
      if (mounted) afficherMessage(context, e.toString(), erreur: true);
    } finally {
      if (mounted) setState(() => _envoiEnCours = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: EnTeteEncre(
                  children: [
                    const TitreEnTete('Quel médicament\ncherchez-vous ?'),
                    const SizedBox(height: 20),
                    BoutonZone(zone: _zone, onChanged: _changerZone),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _champ,
                      onChanged: _rechercher,
                      textInputAction: TextInputAction.search,
                      style: const TextStyle(fontSize: 16),
                      decoration: const InputDecoration(
                        hintText: 'Metformine, insuline, Ventoline…',
                        prefixIcon: Icon(Icons.search_rounded, color: encre),
                      ),
                    ),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                sliver: SliverToBoxAdapter(child: _liste()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _liste() {
    return FutureBuilder<List<Medicament>>(
      future: _resultats,
      builder: (context, snap) {
        if (snap.hasError) {
          return MessageErreur(
            snap.error!,
            reessayer: () => _rechercher(_champ.text),
          );
        }
        if (!snap.hasData) return const Chargement();
        final liste = snap.data!;
        if (liste.isEmpty) {
          return const MessageEtat(
            icone: Icons.search_off_rounded,
            titre: 'Aucun médicament ne correspond',
            texte: 'Tapez le début du nom, ou le nom de la molécule (DCI).',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(
                _champ.text.isEmpty
                    ? 'Médicaments suivis pendant le pilote'
                    : '${liste.length} résultat${liste.length > 1 ? 's' : ''}',
                style: const TextStyle(color: texteDoux, fontSize: 13.5),
              ),
            ),
            Panneau(
              lignes: [
                for (final m in liste)
                  _LigneMedicament(
                    medicament: m,
                    enCours: _envoiEnCours == m.id,
                    actif: _envoiEnCours == null,
                    onDemander: () => _demander(m),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _LigneMedicament extends StatelessWidget {
  const _LigneMedicament({
    required this.medicament,
    required this.enCours,
    required this.actif,
    required this.onDemander,
  });

  final Medicament medicament;
  final bool enCours;
  final bool actif;
  final VoidCallback onDemander;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: actif ? onDemander : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            BoiteMedicament(medicament.forme),
            const SizedBox(width: 14),
            Expanded(child: NomMedicament(medicament)),
            const SizedBox(width: 8),
            SizedBox(
              height: 38,
              child: enCours
                  ? const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 28),
                      child: Center(
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                      ),
                    )
                  : FilledButton(
                      onPressed: actif ? onDemander : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFE3F3EA),
                        foregroundColor: vertCroix,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontFamily: policeRxCare,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      child: const Text('Demander'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

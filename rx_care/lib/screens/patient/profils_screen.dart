import 'package:flutter/material.dart';

import '../../i18n.dart';
import '../../session.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/selecteur_zone.dart';
import 'patient_accueil_screen.dart';

/// Les proches pour qui on cherche : chacun a sa région par défaut.
/// Ils restent sur le téléphone ; RX Care ne garde aucun dossier.
class ProfilsScreen extends StatefulWidget {
  const ProfilsScreen({super.key});

  @override
  State<ProfilsScreen> createState() => _ProfilsScreenState();
}

class _ProfilsScreenState extends State<ProfilsScreen> {
  Future<void> _editer([Profil? profil]) async {
    final p = await showModalBottomSheet<Profil>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FeuilleProfil(profil: profil),
    );
    if (p != null) {
      session.enregistrerProfil(p);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _editer,
        backgroundColor: vertCroix,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_rounded),
        label: Text(tr('Ajouter un proche')),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 100),
            children: [
              EnTeteEncre(
                children: [
                  TitreEnTete(
                    tr('Mes proches'),
                    sousTitre: tr(
                      'Chaque profil garde sa région : la recherche se remplit toute seule.',
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: Panneau(
                  lignes: [
                    for (final p in session.profils)
                      ListTile(
                        contentPadding: const EdgeInsetsDirectional.fromSTEB(
                          14,
                          8,
                          8,
                          8,
                        ),
                        leading: AvatarProfil(p, taille: 44),
                        title: Text(
                          tr(p.nom),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16.5,
                          ),
                        ),
                        subtitle: Text(
                          p.aUneZone ? p.zone : tr('Région à choisir'),
                          style: const TextStyle(color: texteDoux),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (p.id == session.profilActifId)
                              Etiquette(tr('Actif'), couleur: vertCroix),
                            IconButton(
                              tooltip: tr('Modifier'),
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _editer(p),
                            ),
                            if (session.profils.length > 1)
                              IconButton(
                                tooltip: tr('Supprimer'),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: briqueNon,
                                ),
                                onPressed: () => setState(
                                  () => session.supprimerProfil(p.id),
                                ),
                              ),
                          ],
                        ),
                        onTap: () {
                          session.choisirProfil(p.id);
                          Navigator.of(context).pop();
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const relations = {
  'moi': 'Moi',
  'parent': 'Parent',
  'enfant': 'Enfant',
  'conjoint': 'Conjoint',
  'autre': 'Autre proche',
};

class FeuilleProfil extends StatefulWidget {
  const FeuilleProfil({super.key, this.profil});

  final Profil? profil;

  @override
  State<FeuilleProfil> createState() => _FeuilleProfilState();
}

class _FeuilleProfilState extends State<FeuilleProfil> {
  late final _nom = TextEditingController(
    text: widget.profil == null ? '' : tr(widget.profil!.nom),
  );
  late String _relation = widget.profil?.relation ?? 'parent';
  late ZoneChoisie? _zone = widget.profil == null
      ? null
      : ZoneChoisie.depuisProfil(widget.profil!);

  @override
  void dispose() {
    _nom.dispose();
    super.dispose();
  }

  void _valider() {
    final nom = _nom.text.trim();
    if (nom.isEmpty) return;
    final p = Profil(
      id: widget.profil?.id ?? Profil.nouvelId(),
      nom: nom == tr('Moi') ? 'Moi' : nom,
      relation: _relation,
      gouvernorat: _zone?.gouvernorat.code,
      gouvernoratNom: _zone?.gouvernorat.nom,
      delegation: _zone?.delegation.code,
      delegationNom: _zone?.delegation.nom,
    );
    Navigator.of(context).pop(p);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.profil == null
                ? tr('Nouveau proche')
                : tr('Modifier le profil'),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nom,
            autofocus: widget.profil == null,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              hintText: tr('Prénom ou surnom (Papa, Yasmine…)'),
              prefixIcon: const Icon(
                Icons.person_outline_rounded,
                color: encre,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in relations.entries)
                ChoiceChip(
                  label: Text(tr(e.value)),
                  selected: _relation == e.key,
                  onSelected: (_) => setState(() => _relation = e.key),
                  selectedColor: encre,
                  labelStyle: TextStyle(
                    color: _relation == e.key ? Colors.white : encre,
                  ),
                  showCheckmark: false,
                ),
            ],
          ),
          const SizedBox(height: 14),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              leading: const Icon(Icons.location_on_rounded, color: bleuZone),
              title: Text(_zone?.libelle ?? tr('Région par défaut')),
              subtitle: Text(tr('Utilisée pour chercher pour ce proche')),
              trailing: Text(
                tr('Choisir'),
                style: const TextStyle(
                  color: bleuZone,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () async {
                final z = await choisirZone(
                  context,
                  actuelle: _zone,
                  titre: tr('Où habite ce proche ?'),
                );
                if (z != null) setState(() => _zone = z);
              },
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(onPressed: _valider, child: Text(tr('Enregistrer'))),
        ],
      ),
    );
  }
}

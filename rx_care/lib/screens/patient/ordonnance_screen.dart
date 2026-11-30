import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../api.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/croix_led.dart';
import 'resultats_ordonnance_screen.dart';
import 'resultats_screen.dart';
import 'zone_profil.dart';

/// Scan d'ordonnance : photo → l'IA lit médicament, dosage, quantité → le patient confirme
/// ou corrige chaque ligne → recherche de chaque médicament (plafond = quantité prescrite).
class OrdonnanceScreen extends StatefulWidget {
  const OrdonnanceScreen({super.key});

  @override
  State<OrdonnanceScreen> createState() => _OrdonnanceScreenState();
}

enum _Etape { photo, lecture, verification, confirmee }

class _OrdonnanceScreenState extends State<OrdonnanceScreen> {
  final _picker = ImagePicker();
  _Etape _etape = _Etape.photo;
  Uint8List? _image;
  List<LigneLue> _lignes = [];
  Ordonnance? _ordonnance;
  String? _erreur;
  bool _envoi = false;
  final Set<String> _cherches = {};

  Future<void> _prendre(ImageSource source) async {
    final XFile? fichier;
    try {
      fichier = await _picker.pickImage(
        source: source,
        maxWidth: 2200,
        imageQuality: 88,
      );
    } catch (e) {
      if (mounted) {
        afficherMessage(
          context,
          tr('Impossible d\'ouvrir l\'appareil photo.'),
          erreur: true,
        );
      }
      return;
    }
    if (fichier == null) return;
    final octets = await fichier.readAsBytes();
    setState(() {
      _image = octets;
      _etape = _Etape.lecture;
      _erreur = null;
    });
    try {
      final lignes = await api.lireOrdonnance(octets, fichier.name);
      if (!mounted) return;
      setState(() {
        _lignes = lignes;
        _etape = _Etape.verification;
        if (lignes.isEmpty) {
          _erreur = tr(
            'Aucun médicament reconnu. Reprenez la photo bien à plat, ou ajoutez-les à la main.',
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _etape = _Etape.verification;
        _erreur = e.toString();
      });
    }
  }

  Future<void> _corriger(int index) async {
    final ligne = index >= 0 ? _lignes[index] : null;
    final m = await showModalBottomSheet<Medicament>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ChoixMedicament(propositions: ligne?.autres ?? const []),
    );
    if (m == null) return;
    setState(() {
      if (ligne != null) {
        ligne
          ..medicament = m
          ..aVerifier = false;
      } else {
        _lignes.add(
          LigneLue(
            texteLu: '',
            medicament: m,
            quantite: 1,
            confiance: 1,
            aVerifier: false,
          ),
        );
      }
    });
  }

  Future<void> _confirmer() async {
    setState(() => _envoi = true);
    try {
      final o = await api.confirmerOrdonnance(_lignes);
      if (!mounted) return;
      setState(() {
        _ordonnance = o;
        _etape = _Etape.confirmee;
      });
    } catch (e) {
      if (mounted) afficherMessage(context, e.toString(), erreur: true);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  /// DS3 : tous les médicaments de l'ordonnance en une seule recherche.
  Future<void> _chercherTout() async {
    final delegation = await delegationPourRecherche(context);
    if (delegation == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ResultatsOrdonnanceScreen(
          ordonnance: _ordonnance!,
          delegation: delegation,
        ),
      ),
    );
  }

  Future<void> _chercher(Medicament m) async {
    final delegation = await delegationPourRecherche(context);
    if (delegation == null || !mounted) return;
    setState(() => _cherches.add(m.id));
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ResultatsScreen(
          medicament: m,
          delegation: delegation,
          ordonnance: _ordonnance,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 120),
            children: [
              EnTeteEncre(
                children: [
                  TitreEnTete(
                    switch (_etape) {
                      _Etape.photo => tr('Scanner l\'ordonnance'),
                      _Etape.lecture => tr('Lecture en cours…'),
                      _Etape.verification => tr('Vérifiez chaque ligne'),
                      _Etape.confirmee => tr('Ordonnance confirmée'),
                    },
                    sousTitre: switch (_etape) {
                      _Etape.photo => tr(
                        'L\'image est lue puis oubliée : seule la liste des médicaments est gardée.',
                      ),
                      _Etape.lecture => tr(
                        'L\'IA repère les médicaments, les dosages et les quantités.',
                      ),
                      _Etape.verification => tr(
                        'Corrigez si besoin : c\'est vous qui validez.',
                      ),
                      _Etape.confirmee => tr(
                        'Cherchez chaque médicament : la quantité réservable suit l\'ordonnance.',
                      ),
                    },
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: switch (_etape) {
                  _Etape.photo => _photo(),
                  _Etape.lecture => _lecture(),
                  _Etape.verification => _verification(),
                  _Etape.confirmee => _confirmee(),
                },
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _etape == _Etape.verification && _lignes.isNotEmpty
          ? SafeArea(
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                      ),
                      onPressed: _envoi ? null : _confirmer,
                      icon: const Icon(Icons.check_rounded),
                      label: Text(
                        _lignes.length > 1
                            ? trf('Confirmer les {n} médicaments', {
                                'n': _lignes.length,
                              })
                            : tr('Confirmer le médicament'),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _photo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 180,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: trait, width: 2),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.receipt_long_rounded,
                size: 54,
                color: vertCroix,
              ),
              const SizedBox(height: 10),
              Text(
                tr(
                  'Posez l\'ordonnance à plat, bien éclairée,\net cadrez toute la page.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: texteDoux),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: () => _prendre(ImageSource.camera),
          icon: const Icon(Icons.photo_camera_outlined),
          label: Text(tr('Prendre une photo')),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
          ),
          onPressed: () => _prendre(ImageSource.gallery),
          icon: const Icon(Icons.image_outlined),
          label: Text(tr('Choisir une image')),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () => setState(() => _etape = _Etape.verification),
          child: Text(
            tr(
              'Pas d\'ordonnance sous la main ? Ajoutez les médicaments à la main',
            ),
          ),
        ),
      ],
    );
  }

  Widget _lecture() {
    return Column(
      children: [
        if (_image != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.memory(
              _image!,
              height: 260,
              fit: BoxFit.cover,
              width: double.infinity,
            ),
          ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: encreNuit,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              const CroixLed(taille: 44),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  tr('Lecture de l\'ordonnance… quelques secondes.'),
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _verification() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_erreur != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: ambrePartiel.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(_erreur!),
          ),
        for (var i = 0; i < _lignes.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _CarteLigne(
              ligne: _lignes[i],
              onQuantite: (q) => setState(() => _lignes[i].quantite = q),
              onCorriger: () => _corriger(i),
              onValider: () => setState(() => _lignes[i].aVerifier = false),
              onRetirer: () => setState(() => _lignes.removeAt(i)),
            ),
          ),
        OutlinedButton.icon(
          onPressed: () => _corriger(-1),
          icon: const Icon(Icons.add_rounded),
          label: Text(tr('Ajouter un médicament')),
        ),
        if (_image != null)
          TextButton.icon(
            onPressed: () => setState(() {
              _etape = _Etape.photo;
              _lignes = [];
              _erreur = null;
            }),
            icon: const Icon(Icons.refresh_rounded),
            label: Text(tr('Reprendre la photo')),
          ),
      ],
    );
  }

  Widget _confirmee() {
    final o = _ordonnance!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: _chercherTout,
          icon: const Icon(Icons.travel_explore_rounded),
          label: Text(tr('Rechercher dans les pharmacies')),
        ),
        const SizedBox(height: 14),
        Panneau(
          lignes: [
            for (final l in o.lignes)
              ListTile(
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  14,
                  8,
                  12,
                  8,
                ),
                leading: BoiteMedicament(l.medicament.forme),
                title: Text(
                  l.medicament.libelle,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  trf('Prescrit : {b}', {'b': boites(l.quantite)}),
                  style: const TextStyle(color: texteDoux),
                ),
                trailing: FilledButton(
                  onPressed: () => _chercher(l.medicament),
                  style: FilledButton.styleFrom(
                    backgroundColor: _cherches.contains(l.medicament.id)
                        ? const Color(0xFFE3F3EA)
                        : vertCroix,
                    foregroundColor: _cherches.contains(l.medicament.id)
                        ? vertCroix
                        : Colors.white,
                  ),
                  child: Text(
                    _cherches.contains(l.medicament.id)
                        ? tr('Revoir')
                        : tr('Chercher'),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _CarteLigne extends StatelessWidget {
  const _CarteLigne({
    required this.ligne,
    required this.onQuantite,
    required this.onCorriger,
    required this.onValider,
    required this.onRetirer,
  });

  final LigneLue ligne;
  final ValueChanged<int> onQuantite;
  final VoidCallback onCorriger;
  final VoidCallback onValider;
  final VoidCallback onRetirer;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: ligne.aVerifier ? ambrePartiel : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BoiteMedicament(ligne.medicament.forme),
              const SizedBox(width: 12),
              Expanded(child: NomMedicament(ligne.medicament)),
              if (ligne.aVerifier)
                Etiquette(
                  tr('À vérifier'),
                  couleur: ambrePartiel,
                  icone: Icons.help_outline_rounded,
                )
              else
                const Icon(Icons.check_circle_rounded, color: vertCroix),
            ],
          ),
          if (ligne.texteLu.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 60, top: 6),
              child: Text(
                trf('Lu sur l\'ordonnance : « {t} »', {'t': ligne.texteLu}),
                style: const TextStyle(
                  color: texteDoux,
                  fontSize: 12.5,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              IconButton(
                onPressed: ligne.quantite > 1
                    ? () => onQuantite(ligne.quantite - 1)
                    : null,
                icon: const Icon(Icons.remove_circle_outline_rounded),
              ),
              Text(
                boites(ligne.quantite),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              IconButton(
                onPressed: ligne.quantite < 6
                    ? () => onQuantite(ligne.quantite + 1)
                    : null,
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
              const Spacer(),
              if (ligne.aVerifier)
                TextButton(
                  onPressed: onValider,
                  child: Text(tr('C\'est juste')),
                ),
              TextButton(onPressed: onCorriger, child: Text(tr('Corriger'))),
              IconButton(
                tooltip: tr('Retirer'),
                onPressed: onRetirer,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: briqueNon,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Choisir le bon médicament : propositions de l'IA, puis recherche libre.
class _ChoixMedicament extends StatefulWidget {
  const _ChoixMedicament({required this.propositions});

  final List<Medicament> propositions;

  @override
  State<_ChoixMedicament> createState() => _ChoixMedicamentState();
}

class _ChoixMedicamentState extends State<_ChoixMedicament> {
  late Future<List<Medicament>> _resultats = api.medicaments('');

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Quel médicament ?'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            if (widget.propositions.isNotEmpty) ...[
              Text(
                tr('L\'IA hésitait aussi avec :'),
                style: const TextStyle(color: texteDoux),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in widget.propositions)
                    ActionChip(
                      label: Text(m.libelle),
                      onPressed: () => Navigator.of(context).pop(m),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              autofocus: widget.propositions.isEmpty,
              decoration: InputDecoration(
                hintText: tr('Marque ou molécule'),
                prefixIcon: const Icon(Icons.search_rounded, color: encre),
              ),
              onChanged: (t) => setState(() => _resultats = api.medicaments(t)),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: FutureBuilder<List<Medicament>>(
                future: _resultats,
                builder: (context, snap) {
                  if (!snap.hasData) return const Chargement();
                  return SingleChildScrollView(
                    child: Panneau(
                      lignes: [
                        for (final m in snap.data!)
                          ListTile(
                            leading: BoiteMedicament(m.forme, taille: 40),
                            title: Text(
                              m.libelle,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              m.marques.join(', '),
                              style: const TextStyle(color: texteDoux),
                            ),
                            onTap: () => Navigator.of(context).pop(m),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

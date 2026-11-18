import 'dart:async';

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../api.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../session.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/selecteur_zone.dart';
import 'resultats_screen.dart';
import 'zone_profil.dart';

/// Recherche par nom (marque ou molécule), au clavier ou à la voix, avec autocomplétion.
class RechercheScreen extends StatefulWidget {
  const RechercheScreen({super.key});

  @override
  State<RechercheScreen> createState() => _RechercheScreenState();
}

class _RechercheScreenState extends State<RechercheScreen> {
  final _champ = TextEditingController();
  final _voix = SpeechToText();
  Timer? _attente;
  late Future<List<Medicament>> _resultats = api.medicaments('');
  bool _ecoute = false;

  @override
  void dispose() {
    _attente?.cancel();
    _voix.cancel();
    _champ.dispose();
    super.dispose();
  }

  void _rechercher(String texte) {
    _attente?.cancel();
    _attente = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _resultats = api.medicaments(texte));
    });
  }

  Future<void> _dicter() async {
    if (_ecoute) {
      await _voix.stop();
      setState(() => _ecoute = false);
      return;
    }
    var pret = false;
    try {
      pret = await _voix.initialize(
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && mounted) {
            setState(() => _ecoute = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _ecoute = false);
        },
      );
    } catch (_) {
      pret = false;
    }
    if (!mounted) return;
    if (!pret) {
      afficherMessage(
        context,
        tr('Micro indisponible sur cet appareil : tapez le nom.'),
        erreur: true,
      );
      return;
    }
    setState(() => _ecoute = true);
    await _voix.listen(
      onResult: (r) {
        _champ.text = r.recognizedWords;
        _rechercher(r.recognizedWords);
      },
      listenOptions: SpeechListenOptions(
        localeId: enArabe ? 'ar_TN' : 'fr_FR',
        partialResults: true,
        listenFor: const Duration(seconds: 10),
        pauseFor: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _choisir(Medicament m) async {
    final delegation = await delegationPourRecherche(context);
    if (delegation == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ResultatsScreen(medicament: m, delegation: delegation),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final profil = session.profilActif;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: EnTeteEncre(
                  children: [
                    TitreEnTete(tr('Quel médicament\ncherchez-vous ?')),
                    const SizedBox(height: 18),
                    BoutonZone(
                      zone: ZoneChoisie.depuisProfil(profil),
                      onChanged: (z) =>
                          setState(() => enregistrerZone(profil, z)),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _champ,
                      autofocus: true,
                      onChanged: _rechercher,
                      textInputAction: TextInputAction.search,
                      style: const TextStyle(fontSize: 16),
                      decoration: InputDecoration(
                        hintText: tr(
                          'Marque ou molécule : Glucophage, insuline…',
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: encre,
                        ),
                        suffixIcon: IconButton(
                          tooltip: tr('Dire le nom'),
                          onPressed: _dicter,
                          icon: Icon(
                            _ecoute
                                ? Icons.stop_circle_rounded
                                : Icons.mic_none_rounded,
                            color: _ecoute ? briqueNon : vertCroix,
                          ),
                        ),
                      ),
                    ),
                    if (_ecoute)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          tr('Je vous écoute… dites le nom du médicament.'),
                          style: const TextStyle(color: vertNeon),
                        ),
                      ),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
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
          return MessageEtat(
            icone: Icons.search_off_rounded,
            titre: tr('Aucun médicament ne correspond'),
            texte: tr('Essayez le nom de la boîte (marque) ou de la molécule.'),
          );
        }
        return Panneau(
          lignes: [
            for (final m in liste)
              ListTile(
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  14,
                  6,
                  12,
                  6,
                ),
                leading: BoiteMedicament(m.forme),
                title: Text(
                  m.libelle,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  [
                    m.forme,
                    if (m.marques.isNotEmpty) m.marques.join(', '),
                  ].join(' · '),
                  style: const TextStyle(color: texteDoux, fontSize: 13),
                ),
                trailing: const Icon(Icons.arrow_forward_rounded, color: encre),
                onTap: () => _choisir(m),
              ),
          ],
        );
      },
    );
  }
}

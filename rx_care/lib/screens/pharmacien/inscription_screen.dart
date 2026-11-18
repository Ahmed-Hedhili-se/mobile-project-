import 'package:flutter/material.dart';

import '../../api.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/connexion.dart';
import 'officine_screen.dart';
import 'profil_officine_screen.dart';

/// Inscription en trois étapes : Ordre → téléphone → logiciel en lecture seule (+ horaires).
class InscriptionScreen extends StatefulWidget {
  const InscriptionScreen({super.key});

  @override
  State<InscriptionScreen> createState() => _InscriptionScreenState();
}

class _InscriptionScreenState extends State<InscriptionScreen> {
  final _numero = TextEditingController();
  int _etape = 0;
  InfoOrdre? _info;
  Officine? _officine;
  String? _erreur;
  bool _enCours = false;
  Future<List<Map<String, dynamic>>>? _numerosDemo;

  @override
  void initState() {
    super.initState();
    _numerosDemo = api.numerosInscriptionDemo();
  }

  @override
  void dispose() {
    _numero.dispose();
    super.dispose();
  }

  Future<void> _verifier() async {
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final info = await api.verifierOrdre(_numero.text.trim());
      setState(() {
        _info = info;
        _etape = 1;
      });
    } catch (e) {
      setState(() {
        _info = null;
        _etape = 0;
        _erreur = e.toString();
      });
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _telephone() async {
    Officine? officine;
    final ok = await demanderConnexion(
      context,
      role: 'inscription',
      titre: tr('Téléphone de l\'officine'),
      texte: tr(
        'Il servira à vous connecter et à recevoir les alertes de réservation.',
      ),
      verifier: (t, c) async =>
          officine = await api.inscrire(_info!.numeroOrdre, t, c),
    );
    if (ok && officine != null) {
      setState(() {
        _officine = officine;
        _etape = 2;
      });
    }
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
                  TitreEnTete(
                    tr('Inscrire mon officine'),
                    sousTitre: tr('Trois étapes, environ deux minutes.'),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: i <= _etape
                                  ? vertNeon
                                  : Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    [
                      tr('1. Vérification Ordre'),
                      tr('2. Téléphone'),
                      tr('3. Logiciel et horaires'),
                    ][_etape],
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: switch (_etape) {
                  0 || 1 => _etapeOrdre(),
                  _ => _etapeLogiciel(),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _etapeOrdre() {
    final info = _info;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr('Numéro d\'inscription au Conseil de l\'Ordre des pharmaciens'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _numero,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: tr('Ex. 10010'),
            prefixIcon: const Icon(Icons.badge_outlined, color: encre),
            suffixIcon: IconButton(
              onPressed: _enCours ? null : _verifier,
              icon: const Icon(Icons.search_rounded),
            ),
          ),
          onSubmitted: (_) => _verifier(),
        ),
        if (_erreur != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_erreur!, style: const TextStyle(color: briqueNon)),
          ),
        if (info != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: vertCroix, width: 1.5),
            ),
            child: Row(
              children: [
                const Icon(Icons.verified_rounded, color: vertCroix, size: 32),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Trouvé sur la liste de l\'Ordre'),
                        style: const TextStyle(
                          color: vertCroix,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        info.pharmacie.nom,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        trf('{a} · titulaire : {t}', {
                          'a': info.pharmacie.adresse,
                          't': info.titulaire,
                        }),
                        style: const TextStyle(color: texteDoux),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _telephone,
            child: Text(tr('C\'est mon officine : continuer')),
          ),
        ] else ...[
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _enCours ? null : _verifier,
            child: Text(tr('Vérifier')),
          ),
          const SizedBox(height: 16),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _numerosDemo,
            builder: (context, snap) {
              if (!snap.hasData || snap.data!.isEmpty) {
                return const SizedBox.shrink();
              }
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  BandeauDemo(tr('Démo : numéros sans compte')),
                  for (final n in snap.data!)
                    ActionChip(
                      label: Text(n['numero_ordre'] as String),
                      onPressed: () {
                        _numero.text = n['numero_ordre'] as String;
                        _verifier();
                      },
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _etapeLogiciel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReglagesOfficine(
          officine: _officine!,
          onChange: (o) => setState(() => _officine = o),
          inscription: true,
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _officine!.logiciel == null
              ? null
              : () => Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const OfficineScreen()),
                  (route) => route.isFirst,
                ),
          icon: const Icon(Icons.storefront_rounded),
          label: Text(
            _officine!.logiciel == null
                ? tr('Branchez d\'abord le logiciel')
                : tr('Ouvrir mon officine'),
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../api.dart';
import '../../i18n.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/connexion.dart';
import 'inscription_screen.dart';
import 'officine_screen.dart';

/// Entrée pharmacien : se connecter (e-mail + mot de passe) ou inscrire son officine.
class PharmacienAccueilScreen extends StatelessWidget {
  const PharmacienAccueilScreen({super.key});

  Future<void> _connexion(
    BuildContext context, {
    String? email,
    String? motDePasse,
  }) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FeuilleOfficine(email: email, motDePasse: motDePasse),
    );
    if (ok == true && context.mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const OfficineScreen()),
      );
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
                    tr('Espace pharmacien'),
                    sousTitre: tr(
                      'Les patients réservent, vous confirmez en 15 min, vous remettez au comptoir avec le QR.',
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Choix(
                      principal: true,
                      icone: Icons.login_rounded,
                      titre: tr('Se connecter'),
                      texte: tr('Mon officine est déjà inscrite.'),
                      onTap: () => _connexion(context),
                    ),
                    const SizedBox(height: 10),
                    _Choix(
                      principal: false,
                      icone: Icons.verified_outlined,
                      titre: tr('Inscrire mon officine'),
                      texte: tr(
                        'Vérification avec la liste du Conseil de l\'Ordre, puis connexion du logiciel en lecture seule.',
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const InscriptionScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _ComptesDemo(
                      onChoisir: (e, m) =>
                          _connexion(context, email: e, motDePasse: m),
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

/// DS2, côté pharmacien.
class _FeuilleOfficine extends StatefulWidget {
  const _FeuilleOfficine({this.email, this.motDePasse});

  final String? email;
  final String? motDePasse;

  @override
  State<_FeuilleOfficine> createState() => _FeuilleOfficineState();
}

class _FeuilleOfficineState extends State<_FeuilleOfficine> {
  late final _email = TextEditingController(text: widget.email);
  late final _motDePasse = TextEditingController(text: widget.motDePasse);
  String? _erreur;
  bool _enCours = false;

  @override
  void dispose() {
    _email.dispose();
    _motDePasse.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (_enCours) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await api.connecterPharmacien(_email.text.trim(), _motDePasse.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _erreur = e.toString());
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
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
          tr('Connexion de l\'officine'),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: InputDecoration(
            hintText: tr('E-mail'),
            prefixIcon: const Icon(Icons.alternate_email_rounded, color: encre),
          ),
        ),
        const SizedBox(height: 10),
        ChampMotDePasse(_motDePasse, onSubmitted: _valider),
        if (_erreur != null) MessageChamp(_erreur!),
        const SizedBox(height: 16),
        BoutonEnvoi(
          texte: tr('Se connecter'),
          enCours: _enCours,
          onPressed: _valider,
        ),
      ],
    ),
  );
}

class _Choix extends StatelessWidget {
  const _Choix({
    required this.principal,
    required this.icone,
    required this.titre,
    required this.texte,
    required this.onTap,
  });

  final bool principal;
  final IconData icone;
  final String titre;
  final String texte;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final avant = principal ? Colors.white : encre;
    return Material(
      color: principal ? vertCroix : Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Icon(icone, color: avant, size: 30),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titre,
                      style: TextStyle(
                        color: avant,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      texte,
                      style: TextStyle(
                        color: principal
                            ? Colors.white.withValues(alpha: 0.85)
                            : texteDoux,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_rounded, color: avant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Démonstration : les officines fictives et leur e-mail, pour se connecter sans chercher.
class _ComptesDemo extends StatefulWidget {
  const _ComptesDemo({required this.onChoisir});

  final void Function(String email, String motDePasse) onChoisir;

  @override
  State<_ComptesDemo> createState() => _ComptesDemoState();
}

class _ComptesDemoState extends State<_ComptesDemo> {
  Future<List<Json>>? _comptes;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        leading: const Icon(Icons.science_outlined, color: bleuZone),
        title: Text(
          tr('Démo : comptes des officines fictives'),
          style: const TextStyle(color: bleuZone, fontSize: 14.5),
        ),
        onExpansionChanged: (o) {
          if (o) setState(() => _comptes ??= api.comptesDemo());
        },
        children: [
          FutureBuilder<List<Json>>(
            future: _comptes,
            builder: (context, snap) {
              if (!snap.hasData) return const Chargement();
              return Panneau(
                lignes: [
                  for (final c in snap.data!.take(30))
                    ListTile(
                      dense: true,
                      title: Text(
                        c['pharmacie'] as String,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('${c['adresse']} · ${c['email']}'),
                      trailing: const Icon(Icons.login_rounded, size: 18),
                      onTap: () => widget.onChoisir(
                        c['email'] as String,
                        c['mot_de_passe'] as String,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

typedef Json = Map<String, dynamic>;

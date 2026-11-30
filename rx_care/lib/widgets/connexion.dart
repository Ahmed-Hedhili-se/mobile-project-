import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../i18n.dart';
import '../session.dart';
import '../theme.dart';
import 'communs.dart';

/// Résultat de la feuille de connexion patient.
enum Acces { connecte, inscrit }

/// DS2 : se connecter avec son numéro et son mot de passe, ou s'inscrire (DS1).
/// Renvoie null si la feuille est fermée sans session.
Future<Acces?> demanderAccesPatient(
  BuildContext context, {
  bool inscription = false,
}) => showModalBottomSheet<Acces>(
  context: context,
  isScrollControlled: true,
  builder: (_) => FeuillePatient(inscription: inscription),
);

/// Connexion patient seulement si nécessaire (DS4, étape 1).
Future<bool> assurerConnexionPatient(BuildContext context) async {
  if (session.patientConnecte) return true;
  return await demanderAccesPatient(context) != null;
}

enum _Etape { connexion, numero, code, compte }

class FeuillePatient extends StatefulWidget {
  const FeuillePatient({super.key, this.inscription = false});

  final bool inscription;

  @override
  State<FeuillePatient> createState() => _FeuillePatientState();
}

class _FeuillePatientState extends State<FeuillePatient> {
  late _Etape _etape = widget.inscription ? _Etape.numero : _Etape.connexion;
  final _telephone = TextEditingController();
  final _motDePasse = TextEditingController();
  final _code = TextEditingController();
  final _prenom = TextEditingController();
  String? _telephoneEnvoye;
  String? _codeDemo;
  String? _verification;
  String? _erreur;
  bool _enCours = false;

  @override
  void dispose() {
    _telephone.dispose();
    _motDePasse.dispose();
    _code.dispose();
    _prenom.dispose();
    super.dispose();
  }

  Future<void> _faire(Future<void> Function() action) async {
    if (_enCours) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _erreur = e.toString());
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  void _aller(_Etape etape) => setState(() {
    _etape = etape;
    _erreur = null;
    _motDePasse.clear();
    _code.clear();
  });

  Future<void> _seConnecter() => _faire(() async {
    await api.connecterPatient(_telephone.text, _motDePasse.text);
    if (mounted) Navigator.of(context).pop(Acces.connecte);
  });

  Future<void> _envoyerCode() => _faire(() async {
    final r = await api.demanderCode(_telephone.text);
    if (!mounted) return;
    setState(() {
      _telephoneEnvoye = r.telephone;
      _codeDemo = r.codeDemo;
      _etape = _Etape.code;
      _code.clear();
    });
  });

  Future<void> _verifierCode() => _faire(() async {
    final verification = await api.verifierCode(_telephoneEnvoye!, _code.text);
    if (!mounted) return;
    setState(() {
      _verification = verification;
      _etape = _Etape.compte;
      _motDePasse.clear();
    });
  });

  Future<void> _creerCompte() => _faire(() async {
    await api.creerCompte(
      telephone: _telephoneEnvoye!,
      verification: _verification!,
      prenom: _prenom.text,
      motDePasse: _motDePasse.text,
    );
    if (mounted) Navigator.of(context).pop(Acces.inscrit);
  });

  @override
  Widget build(BuildContext context) {
    final (titre, texte, bouton, action) = switch (_etape) {
      _Etape.connexion => (
        tr('Se connecter'),
        tr('Il faut un compte pour réserver. Chercher reste libre.'),
        tr('Se connecter'),
        _seConnecter,
      ),
      _Etape.numero => (
        tr('S\'inscrire'),
        tr('Un code reçu par SMS vérifie votre numéro.'),
        tr('Recevoir le code'),
        _envoyerCode,
      ),
      _Etape.code => (
        tr('Entrez le code reçu par SMS'),
        trf('Envoyé au {t}.', {'t': _telephoneEnvoye ?? ''}),
        tr('Valider'),
        _verifierCode,
      ),
      _Etape.compte => (
        tr('Numéro vérifié'),
        tr('Dernière étape : votre prénom et un mot de passe.'),
        tr('Créer mon compte'),
        _creerCompte,
      ),
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              titre,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(texte, style: const TextStyle(color: texteDoux)),
            const SizedBox(height: 18),
            ...switch (_etape) {
              _Etape.connexion => [
                ChampTelephone(_telephone),
                const SizedBox(height: 10),
                ChampMotDePasse(_motDePasse, onSubmitted: _seConnecter),
              ],
              _Etape.numero => [
                ChampTelephone(_telephone, onSubmitted: _envoyerCode),
              ],
              _Etape.code => _champsCode(),
              _Etape.compte => [
                TextField(
                  controller: _prenom,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 40,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: tr('Prénom'),
                    prefixIcon: const Icon(
                      Icons.person_outline_rounded,
                      color: encre,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                ChampMotDePasse(
                  _motDePasse,
                  indication: tr('Mot de passe (8 caractères au moins)'),
                  onSubmitted: _creerCompte,
                ),
              ],
            },
            if (_erreur != null) MessageChamp(_erreur!),
            const SizedBox(height: 16),
            BoutonEnvoi(texte: bouton, enCours: _enCours, onPressed: action),
            switch (_etape) {
              _Etape.connexion => TextButton(
                onPressed: () => _aller(_Etape.numero),
                child: Text(tr('Pas encore de compte ? S\'inscrire')),
              ),
              _Etape.numero => TextButton(
                onPressed: () => _aller(_Etape.connexion),
                child: Text(tr('J\'ai déjà un compte')),
              ),
              _ => TextButton(
                onPressed: _enCours ? null : () => _aller(_Etape.numero),
                child: Text(tr('Changer de numéro')),
              ),
            },
          ],
        ),
      ),
    );
  }

  List<Widget> _champsCode() => [
    if (_codeDemo != null)
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        decoration: BoxDecoration(
          color: bleuZone.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Icon(Icons.sms_outlined, color: bleuZone, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                trf(
                  'Démo : les SMS ne sont pas branchés. Votre code est {c}.',
                  {'c': _codeDemo!},
                ),
                style: const TextStyle(fontSize: 13.5),
              ),
            ),
            TextButton(
              onPressed: () => setState(() => _code.text = _codeDemo!),
              child: Text(tr('Remplir')),
            ),
          ],
        ),
      ),
    Directionality(
      textDirection: TextDirection.ltr,
      child: TextField(
        controller: _code,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        textAlign: TextAlign.center,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: const TextStyle(
          fontSize: 26,
          letterSpacing: 10,
          fontWeight: FontWeight.w600,
        ),
        decoration: const InputDecoration(counterText: '', hintText: '••••••'),
        onSubmitted: (_) => _verifierCode(),
      ),
    ),
    Align(
      alignment: AlignmentDirectional.centerEnd,
      child: TextButton.icon(
        onPressed: _enCours ? null : _envoyerCode,
        icon: const Icon(Icons.refresh_rounded, size: 18),
        label: Text(tr('Renvoyer le code')),
      ),
    ),
  ];
}

class ChampTelephone extends StatelessWidget {
  const ChampTelephone(this.controleur, {super.key, this.onSubmitted});

  final TextEditingController controleur;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: TextField(
      controller: controleur,
      keyboardType: TextInputType.phone,
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 +]'))],
      style: const TextStyle(fontSize: 18, letterSpacing: 1),
      decoration: const InputDecoration(
        prefixText: '+216  ',
        hintText: '22 123 456',
        prefixIcon: Icon(Icons.phone_iphone_rounded, color: encre),
      ),
      onSubmitted: (_) => onSubmitted?.call(),
    ),
  );
}

class ChampMotDePasse extends StatefulWidget {
  const ChampMotDePasse(
    this.controleur, {
    super.key,
    this.indication,
    this.onSubmitted,
  });

  final TextEditingController controleur;
  final String? indication;
  final VoidCallback? onSubmitted;

  @override
  State<ChampMotDePasse> createState() => _ChampMotDePasseState();
}

class _ChampMotDePasseState extends State<ChampMotDePasse> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controleur,
    obscureText: !_visible,
    enableSuggestions: false,
    autocorrect: false,
    decoration: InputDecoration(
      hintText: widget.indication ?? tr('Mot de passe'),
      prefixIcon: const Icon(Icons.lock_outline_rounded, color: encre),
      suffixIcon: IconButton(
        tooltip: tr('Afficher le mot de passe'),
        onPressed: () => setState(() => _visible = !_visible),
        icon: Icon(
          _visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        ),
      ),
    ),
    onSubmitted: (_) => widget.onSubmitted?.call(),
  );
}

class MessageChamp extends StatelessWidget {
  const MessageChamp(this.texte, {super.key});

  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text(texte, style: const TextStyle(color: briqueNon)),
  );
}

class BoutonEnvoi extends StatelessWidget {
  const BoutonEnvoi({
    super.key,
    required this.texte,
    required this.enCours,
    required this.onPressed,
  });

  final String texte;
  final bool enCours;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: enCours ? null : onPressed,
    child: enCours
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: Colors.white,
            ),
          )
        : Text(texte),
  );
}

/// Bandeau discret affiché en mode démonstration.
class BandeauDemo extends StatelessWidget {
  const BandeauDemo(this.texte, {super.key});

  final String texte;

  @override
  Widget build(BuildContext context) =>
      Etiquette(texte, couleur: bleuZone, icone: Icons.science_outlined);
}

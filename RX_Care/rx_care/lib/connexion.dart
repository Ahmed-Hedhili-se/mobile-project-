/// E2 · Connexion et création de compte.
/// Patient : numéro de téléphone + code SMS (DS1), sans mot de passe. Pharmacien : e-mail et mot de passe.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'commun.dart';
import 'langue.dart';
import 'pharmacien/espace.dart';
import 'pharmacien/inscription.dart';
import 'widgets/design.dart';

/// Renvoie true si le patient est identifié (déjà, ou après connexion ou création de compte).
Future<bool> identifierPatient(BuildContext context) async {
  if (api.connecte(Role.patient)) return true;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => const ConnexionPage(Role.patient)));
  return api.connecte(Role.patient);
}

/// Ouvre la création de compte patient ; true si le patient est connecté en sortant.
Future<bool> creerComptePatient(BuildContext context) async {
  await Navigator.push(context, MaterialPageRoute(builder: (_) => const InscriptionPatient()));
  return api.connecte(Role.patient);
}

Future<void> _ouvrirSessionPatient(Map r, String telephone) async {
  await api.ouvrirSession(Role.patient, r['jeton'], r['patient']['prenom']);
  await api.prefs.setString('telephone', telephone);
}

/// Numéro tunisien à 8 chiffres, +216 affiché devant.
Widget champTelephone(TextEditingController c, {ValueChanged<String>? onSubmitted}) => TextField(
      controller: c,
      keyboardType: TextInputType.phone,
      autofillHints: const [AutofillHints.telephoneNumberNational],
      onSubmitted: onSubmitted,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
      decoration: InputDecoration(
        labelText: tr('Numéro de téléphone'),
        prefixIcon: const Padding(
          padding: EdgeInsetsDirectional.fromSTEB(18, 0, 10, 0),
          child: Text('+216', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
      ),
    );

String _lisible(String telephone) {
  final n = telephone.replaceFirst('+216', '');
  return n.length == 8 ? '+216 ${n.substring(0, 2)} ${n.substring(2, 5)} ${n.substring(5)}' : telephone;
}

class ConnexionPage extends StatefulWidget {
  const ConnexionPage(this.role, {super.key});
  final Role role;

  @override
  State<ConnexionPage> createState() => _ConnexionPageState();
}

class _ConnexionPageState extends State<ConnexionPage> {
  late Role _role = widget.role;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: ListView(padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), children: [
          const Padding(padding: EdgeInsets.only(top: 4, bottom: 20), child: MarqueRx(taille: 56)),
          GrandTitre(_role == Role.patient ? tr('Bon retour parmi nous') : tr('Espace pharmacien'),
              surtitre: tr('Connexion')),
          Segments<Role>(
            choix: {Role.patient: tr('Patient'), Role.pharmacien: tr('Pharmacien')},
            valeur: _role,
            onChange: (r) => setState(() => _role = r),
          ),
          const SizedBox(height: 8),
          _role == Role.patient ? const _ConnexionPatient() : const _FormulairePharmacien(),
        ]),
      );
}

/// Connexion patient : numéro, puis code. Un numéro inconnu demande seulement le prénom.
class _ConnexionPatient extends StatefulWidget {
  const _ConnexionPatient();

  @override
  State<_ConnexionPatient> createState() => _ConnexionPatientState();
}

class _ConnexionPatientState extends State<_ConnexionPatient> {
  final _numero = TextEditingController();
  final _prenom = TextEditingController();
  bool _codeEnvoye = false;
  String? _jetonInscription;

  @override
  void dispose() {
    _numero.dispose();
    _prenom.dispose();
    super.dispose();
  }

  String get _telephone => '+216${_numero.text}';

  Future<void> _demanderCode() async {
    if (_numero.text.length != 8) throw ApiErreur(tr('Le numéro doit contenir 8 chiffres'));
    await api.post('/auth/code', corps: {'telephone': _telephone});
    if (mounted) setState(() => _codeEnvoye = true);
  }

  Future<void> _apresCode(Map r) async {
    if (r['prenomRequis'] == true) {
      setState(() => _jetonInscription = r['jetonInscription']);
      return;
    }
    await _ouvrirSessionPatient(r, _telephone);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _creerCompte() async {
    final prenom = _prenom.text.trim();
    if (prenom.length < 2) throw ApiErreur(tr('Indiquez votre prénom'));
    await _ouvrirSessionPatient(
        await api.post('/auth/compte', corps: {'jetonInscription': _jetonInscription, 'prenom': prenom}), _telephone);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    if (_jetonInscription != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Bandeau(tr('Ce numéro n\'a pas encore de compte : indiquez votre prénom pour le créer.'), couleur: turquoise),
        const SizedBox(height: 8),
        TextField(
          controller: _prenom,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.givenName],
          decoration: InputDecoration(labelText: tr('Prénom'), prefixIcon: const Icon(Icons.person_outline_rounded)),
        ),
        BoutonAction(tr('Créer mon compte'), action: _creerCompte),
      ]);
    }
    if (_codeEnvoye) {
      return VerificationCode(
        telephone: _telephone,
        onVerifie: _apresCode,
        onModifier: () => setState(() => _codeEnvoye = false),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Bandeau(tr('Pas de mot de passe : un code envoyé par SMS suffit.'), couleur: turquoise),
      const SizedBox(height: 8),
      champTelephone(_numero),
      const SizedBox(height: 14),
      BoutonAction(tr('Recevoir le code'), icone: Icons.sms_outlined, action: _demanderCode),
      const _Separateur(),
      OutlinedButton.icon(
        onPressed: () async {
          if (await creerComptePatient(context) && context.mounted) Navigator.pop(context);
        },
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(tr('Créer un compte')),
      ),
    ]);
  }
}

class _Separateur extends StatelessWidget {
  const _Separateur();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Row(children: [
          const Expanded(child: Divider()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(tr('Nouveau sur RX Care ?'),
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600)),
          ),
          const Expanded(child: Divider()),
        ]),
      );
}

/// Création de compte patient : 1 informations, 2 vérification du numéro, 3 bienvenue.
class InscriptionPatient extends StatefulWidget {
  const InscriptionPatient({super.key});

  @override
  State<InscriptionPatient> createState() => _InscriptionPatientState();
}

class _InscriptionPatientState extends State<InscriptionPatient> {
  final _prenom = TextEditingController();
  final _numero = TextEditingController();
  int _etape = 1;
  bool _accepte = false;
  bool _dejaInscrit = false;
  String? _zone;
  List _zones = const [];

  @override
  void initState() {
    super.initState();
    _zone = reglages.zoneDefaut;
    api.get('/zones').then((z) {
      if (mounted) setState(() => _zones = z as List);
    }, onError: (_) {}); // la zone est facultative
  }

  @override
  void dispose() {
    _prenom.dispose();
    _numero.dispose();
    super.dispose();
  }

  String get _telephone => '+216${_numero.text}';

  Future<void> _recevoirCode() async {
    if (_prenom.text.trim().length < 2) throw ApiErreur(tr('Indiquez votre prénom'));
    if (_numero.text.length != 8) throw ApiErreur(tr('Le numéro doit contenir 8 chiffres'));
    if (!_accepte) throw ApiErreur(tr('Acceptez les conditions pour continuer'));
    await api.post('/auth/code', corps: {'telephone': _telephone});
    if (mounted) setState(() => _etape = 2);
  }

  Future<void> _apresCode(Map r) async {
    _dejaInscrit = r['prenomRequis'] != true;
    final session = _dejaInscrit
        ? r
        : await api.post('/auth/compte', corps: {'jetonInscription': r['jetonInscription'], 'prenom': _prenom.text.trim()});
    await _ouvrirSessionPatient(session, _telephone);
    if (_zone != null) await reglages.changer(zoneDefaut: _zone);
    if (mounted) setState(() => _etape = 3);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _etape != 2,
        onPopInvokedWithResult: (parti, _) {
          if (!parti) setState(() => _etape = 1);
        },
        child: Scaffold(
          appBar: AppBar(title: Text(tr('Créer un compte'))),
          body: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
            Etapes(_etape, noms: [tr('Informations'), tr('Vérification'), tr('Terminé')]),
            const SizedBox(height: 8),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: KeyedSubtree(
                key: ValueKey(_etape),
                child: switch (_etape) {
                  1 => _informations(),
                  2 => VerificationCode(
                      telephone: _telephone,
                      onVerifie: _apresCode,
                      onModifier: () => setState(() => _etape = 1),
                    ),
                  _ => _bienvenue(),
                },
              ),
            ),
          ]),
        ),
      );

  Widget _informations() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GrandTitre(tr('Faisons connaissance'), surtitre: tr('Étape 1 sur 3')),
        TextField(
          controller: _prenom,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.givenName],
          decoration: InputDecoration(labelText: tr('Prénom'), prefixIcon: const Icon(Icons.person_outline_rounded)),
        ),
        champTelephone(_numero),
        const SizedBox(height: 14),
        DropdownButtonFormField<String?>(
          initialValue: _zones.any((z) => '${z['gouvernorat']}|${z['delegation']}' == _zone) ? _zone : null,
          isExpanded: true,
          decoration: InputDecoration(
              labelText: tr('Zone de recherche (facultatif)'), prefixIcon: const Icon(Icons.place_outlined)),
          items: [
            for (final z in _zones)
              DropdownMenuItem(
                value: '${z['gouvernorat']}|${z['delegation']}',
                child: Text('${z['delegation']} · ${z['gouvernorat']}', overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() => _zone = v),
        ),
        const SizedBox(height: 10),
        CheckboxListTile(
          value: _accepte,
          onChanged: (v) => setState(() => _accepte = v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(tr('J\'accepte que mon numéro serve uniquement à suivre mes réservations.'),
              style: const TextStyle(fontSize: 14)),
          subtitle: Text(tr('Il n\'est jamais transmis aux pharmacies.')),
        ),
        const SizedBox(height: 12),
        BoutonAction(tr('Recevoir le code'), icone: Icons.sms_outlined, action: _recevoirCode),
        const SizedBox(height: 16),
        Bandeau(tr('Pas de mot de passe : un code envoyé par SMS suffit.'), couleur: turquoise),
      ]);

  Widget _bienvenue() => Column(children: [
        const SizedBox(height: 24),
        Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: degradeMarque,
            boxShadow: [BoxShadow(color: turquoise.withValues(alpha: 0.4), blurRadius: 30, offset: const Offset(0, 12))],
          ),
          child: const Icon(Icons.check_rounded, color: Colors.white, size: 64),
        ),
        const SizedBox(height: 28),
        Text(tr('Bienvenue {prenom} !', {'prenom': api.nom(Role.patient) ?? _prenom.text.trim()}),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: espacement(-0.5))),
        const SizedBox(height: 8),
        Text(
          _dejaInscrit
              ? tr('Ce numéro avait déjà un compte : vous êtes connecté.')
              : tr('Votre compte est créé. Vous pouvez réserver vos médicaments et suivre vos demandes.'),
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 32),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Commencer'))),
      ]);
}

/// Saisie et vérification du code SMS, avec renvoi après le délai du serveur (60 s).
class VerificationCode extends StatefulWidget {
  const VerificationCode({super.key, required this.telephone, required this.onVerifie, required this.onModifier});

  final String telephone;

  /// Reçoit la réponse de POST /auth/verifier.
  final Future<void> Function(Map reponse) onVerifie;
  final VoidCallback onModifier;

  @override
  State<VerificationCode> createState() => _VerificationCodeState();
}

class _VerificationCodeState extends State<VerificationCode> {
  static const _delaiRenvoi = 60;
  final _code = TextEditingController();
  final _focus = FocusNode();
  Timer? _minuteur;
  int _attente = _delaiRenvoi;
  bool _enCours = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _demarrer();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _demarrer() {
    _minuteur?.cancel();
    _attente = _delaiRenvoi;
    _minuteur = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _attente--);
      if (_attente <= 0) t.cancel();
    });
  }

  Future<void> _verifier() async {
    if (_enCours) return;
    if (_code.text.length != 6) {
      setState(() => _erreur = tr('Le code contient 6 chiffres'));
      return;
    }
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final r = await api.post('/auth/verifier', corps: {'telephone': widget.telephone, 'code': _code.text});
      await widget.onVerifie(r);
    } on ApiErreur catch (e) {
      if (!mounted) return;
      setState(() => _erreur = e.message);
      _code.clear();
      _focus.requestFocus();
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _renvoyer() async {
    try {
      await api.post('/auth/code', corps: {'telephone': widget.telephone});
      if (!mounted) return;
      setState(() {
        _erreur = null;
        _demarrer();
      });
      message(context, tr('Code envoyé par SMS, valable 5 minutes'));
    } on ApiErreur catch (e) {
      if (mounted) message(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Center(child: IconeTuile(Icons.mark_email_unread_outlined, plein: true)),
      const SizedBox(height: 16),
      Text(tr('Entrez le code reçu par SMS'),
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(tr('Envoyé au {tel}, valable 5 minutes.', {'tel': _lisible(widget.telephone)}),
          textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
      Center(child: TextButton(onPressed: widget.onModifier, child: Text(tr('Modifier le numéro')))),
      const SizedBox(height: 8),
      CasesCode(
        controleur: _code,
        focus: _focus,
        erreur: _erreur != null,
        onChange: (_) => setState(() => _erreur = null),
        onComplet: _verifier,
      ),
      if (_erreur != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(_erreur!, textAlign: TextAlign.center, style: const TextStyle(color: orange, fontWeight: FontWeight.w600)),
        ),
      if (kDebugMode)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(tr('Développement : le code s\'affiche dans la console du serveur.'),
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: _enCours ? null : _verifier,
        child: _enCours
            ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Text(tr('Vérifier')),
      ),
      const SizedBox(height: 6),
      Center(
        child: TextButton(
          onPressed: _attente > 0 ? null : _renvoyer,
          child: Text(_attente > 0 ? tr('Renvoyer le code dans {s} s', {'s': _attente}) : tr('Renvoyer le code')),
        ),
      ),
    ]);
  }
}

/// Six cases pour le code ; un seul champ de saisie invisible reçoit le clavier et le collage.
class CasesCode extends StatelessWidget {
  const CasesCode({
    super.key,
    required this.controleur,
    required this.focus,
    required this.onComplet,
    this.onChange,
    this.erreur = false,
  });

  final TextEditingController controleur;
  final FocusNode focus;
  final VoidCallback onComplet;
  final ValueChanged<String>? onChange;
  final bool erreur;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final texte = controleur.text;
    return Directionality(
      textDirection: TextDirection.ltr, // un code se lit de gauche à droite, même en derja
      child: SizedBox(
        height: 62,
        child: Stack(children: [
          IgnorePointer(
            child: Row(children: [
              for (var i = 0; i < 6; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        width: 2,
                        color: erreur
                            ? orange
                            : (i == texte.length && focus.hasFocus)
                                ? turquoise
                                : i < texte.length
                                    ? turquoise.withValues(alpha: 0.45)
                                    : cs.outline,
                      ),
                    ),
                    child: Text(i < texte.length ? texte[i] : '',
                        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, fontFamily: police)),
                  ),
                ),
              ],
            ]),
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              alwaysIncludeSemantics: true,
              child: TextField(
                controller: controleur,
                focusNode: focus,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                showCursor: false,
                enableInteractiveSelection: false,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                decoration: InputDecoration(labelText: tr('Code reçu'), counterText: ''),
                onChanged: (v) {
                  onChange?.call(v);
                  if (v.length == 6) onComplet();
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _FormulairePharmacien extends StatefulWidget {
  const _FormulairePharmacien();

  @override
  State<_FormulairePharmacien> createState() => _FormulairePharmacienState();
}

class _FormulairePharmacienState extends State<_FormulairePharmacien> {
  final _email = TextEditingController();
  final _mdp = TextEditingController();
  bool _visible = false;

  @override
  void dispose() {
    _email.dispose();
    _mdp.dispose();
    super.dispose();
  }

  Future<void> _connecter() async {
    final r = await api.post('/auth/pharmacien/connexion', corps: {'email': _email.text.trim(), 'motDePasse': _mdp.text});
    await api.ouvrirSession(Role.pharmacien, r['jeton'], r['officine']['nom']);
    if (mounted) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const EspacePharmacien()));
    }
  }

  @override
  Widget build(BuildContext context) => AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(labelText: tr('E-mail'), prefixIcon: const Icon(Icons.alternate_email_rounded)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _mdp,
            obscureText: !_visible,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: tr('Mot de passe'),
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                tooltip: _visible ? tr('Masquer') : tr('Afficher'),
                icon: Icon(_visible ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _visible = !_visible),
              ),
            ),
          ),
          const SizedBox(height: 20),
          BoutonAction(tr('Se connecter'), action: _connecter),
          const _Separateur(),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InscriptionOfficine())),
            icon: const Icon(Icons.add_business_outlined),
            label: Text(tr('Inscrire mon officine')),
          ),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.verified_user_outlined, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('Chaque officine est vérifiée auprès de l\'éditeur de son logiciel avant activation.'))),
          ]),
        ]),
      );
}

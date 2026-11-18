import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../i18n.dart';
import '../session.dart';
import '../theme.dart';
import 'communs.dart';

/// Demande le numéro puis le code SMS. Renvoie true si la connexion a réussi.
///
/// [role] : 'patient', 'pharmacien' ou 'inscription'.
/// [verifier] : appelé avec (téléphone, code) ; par défaut, connexion patient.
Future<bool> demanderConnexion(
  BuildContext context, {
  String role = 'patient',
  String? titre,
  String? texte,
  Future<void> Function(String telephone, String code)? verifier,
  String? telephoneInitial,
}) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _FeuilleConnexion(
      role: role,
      titre: titre ?? tr('Votre numéro de téléphone'),
      texte:
          texte ??
          tr(
            'Il sert seulement à confirmer la réservation. Pas de nom, pas de dossier médical.',
          ),
      verifier: verifier ?? api.connecterPatient,
      telephoneInitial: telephoneInitial,
    ),
  );
  return ok ?? false;
}

/// Connexion patient seulement si nécessaire.
Future<bool> assurerConnexionPatient(BuildContext context) async {
  if (session.patientConnecte) return true;
  return demanderConnexion(context);
}

class _FeuilleConnexion extends StatefulWidget {
  const _FeuilleConnexion({
    required this.role,
    required this.titre,
    required this.texte,
    required this.verifier,
    this.telephoneInitial,
  });

  final String role;
  final String titre;
  final String texte;
  final Future<void> Function(String telephone, String code) verifier;
  final String? telephoneInitial;

  @override
  State<_FeuilleConnexion> createState() => _FeuilleConnexionState();
}

class _FeuilleConnexionState extends State<_FeuilleConnexion> {
  late final _telephone = TextEditingController(text: widget.telephoneInitial);
  final _code = TextEditingController();
  String? _telephoneEnvoye;
  String? _codeDemo;
  bool _enCours = false;
  String? _erreur;

  @override
  void dispose() {
    _telephone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final r = await api.demanderCode(_telephone.text, role: widget.role);
      setState(() {
        _telephoneEnvoye = r.telephone;
        _codeDemo = r.codeDemo;
      });
    } catch (e) {
      setState(() => _erreur = e.toString());
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _valider() async {
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await widget.verifier(_telephoneEnvoye!, _code.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _erreur = e.toString());
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final etapeCode = _telephoneEnvoye != null;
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
            etapeCode ? tr('Entrez le code reçu par SMS') : widget.titre,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            etapeCode
                ? trf('Envoyé au {t}.', {'t': _telephoneEnvoye!})
                : widget.texte,
            style: const TextStyle(color: texteDoux),
          ),
          const SizedBox(height: 18),
          if (!etapeCode)
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: _telephone,
                autofocus: true,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9 +]')),
                ],
                style: const TextStyle(fontSize: 18, letterSpacing: 1),
                decoration: const InputDecoration(
                  prefixText: '+216  ',
                  hintText: '22 123 456',
                  prefixIcon: Icon(Icons.phone_iphone_rounded, color: encre),
                ),
                onSubmitted: (_) => _envoyer(),
              ),
            )
          else ...[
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
                decoration: const InputDecoration(
                  counterText: '',
                  hintText: '••••••',
                ),
                onSubmitted: (_) => _valider(),
              ),
            ),
          ],
          if (_erreur != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_erreur!, style: const TextStyle(color: briqueNon)),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _enCours ? null : (etapeCode ? _valider : _envoyer),
            child: _enCours
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Text(etapeCode ? tr('Valider') : tr('Recevoir le code')),
          ),
          if (etapeCode)
            TextButton(
              onPressed: _enCours
                  ? null
                  : () => setState(() {
                      _telephoneEnvoye = null;
                      _code.clear();
                    }),
              child: Text(tr('Changer de numéro')),
            ),
        ],
      ),
    );
  }
}

/// Bandeau discret affiché en mode démonstration.
class BandeauDemo extends StatelessWidget {
  const BandeauDemo(this.texte, {super.key});

  final String texte;

  @override
  Widget build(BuildContext context) =>
      Etiquette(texte, couleur: bleuZone, icone: Icons.science_outlined);
}

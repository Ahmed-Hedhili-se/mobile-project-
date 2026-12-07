/// Inscription de l'officine (DS5) : 1 pharmacien, 2 officine, 3 logiciel, puis suivi de la vérification.
library;

import 'package:flutter/material.dart';

import '../api.dart';
import '../commun.dart';
import '../langue.dart';
import '../widgets/design.dart';

class InscriptionOfficine extends StatefulWidget {
  const InscriptionOfficine({super.key});

  @override
  State<InscriptionOfficine> createState() => _InscriptionOfficineState();
}

class _InscriptionOfficineState extends State<InscriptionOfficine> {
  final _formulaire = GlobalKey<FormState>();
  final _champs = <String, TextEditingController>{};

  /// 1 à 3 : formulaire ; 4 : inscription envoyée.
  int _etape = 1;
  bool _mdpVisible = false;
  bool _certifie = false;
  TimeOfDay _ouverture = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _fermeture = const TimeOfDay(hour: 20, minute: 0);

  TextEditingController _c(String cle) => _champs.putIfAbsent(cle, TextEditingController.new);
  String _v(String cle) => _c(cle).text.trim();

  @override
  void dispose() {
    for (final c in _champs.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _champ(String cle, String libelle,
          {int min = 1,
          IconData? icone,
          bool secret = false,
          TextInputType? clavier,
          Iterable<String>? remplissage,
          String? Function(String)? verifier}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          key: ValueKey(cle),
          controller: _c(cle),
          obscureText: secret && !_mdpVisible,
          keyboardType: clavier,
          autocorrect: false,
          autofillHints: remplissage,
          decoration: InputDecoration(
            labelText: libelle,
            prefixIcon: icone == null ? null : Icon(icone),
            suffixIcon: secret
                ? IconButton(
                    tooltip: _mdpVisible ? tr('Masquer') : tr('Afficher'),
                    icon: Icon(_mdpVisible ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    onPressed: () => setState(() => _mdpVisible = !_mdpVisible),
                  )
                : null,
          ),
          validator: (v) {
            final t = (v ?? '').trim();
            if (t.length < min) return min == 1 ? tr('Champ obligatoire') : tr('{n} caractères au moins', {'n': min});
            return verifier?.call(t);
          },
        ),
      );

  static double? _nombre(String s) => double.tryParse(s.replaceAll(',', '.'));

  static String? Function(String) _coordonnee(double max) => (t) {
        final n = _nombre(t);
        return n == null || n.abs() > max ? tr('Nombre entre -{m} et {m}', {'m': max}) : null;
      };

  static String _hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Widget _horaire(String libelle, TimeOfDay valeur, ValueChanged<TimeOfDay> onChange) => Card(
        child: ListTile(
          leading: const Icon(Icons.schedule_rounded),
          title: Text(libelle),
          trailing: Text(_hhmm(valeur), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          onTap: () async {
            final t = await showTimePicker(context: context, initialTime: valeur);
            if (t != null) setState(() => onChange(t));
          },
        ),
      );

  Future<void> _suivant() async {
    if (!_formulaire.currentState!.validate()) return;
    if (_etape == 1) {
      // le n° d'Ordre et l'e-mail doivent être libres avant d'aller plus loin
      await api.post('/officines/verifier-unicite', corps: {'numeroOrdre': _v('ordre'), 'email': _v('email')});
    }
    if (mounted) setState(() => _etape++);
  }

  Future<void> _inscrire() async {
    if (!_formulaire.currentState!.validate()) return;
    if (!_certifie) throw ApiErreur(tr('Cochez la case pour certifier ces informations'));
    await api.post('/officines', corps: {
      'numeroOrdre': _v('ordre'),
      'email': _v('email'),
      'titulaire': _v('titulaire'),
      'nomOfficine': _v('nom'),
      'adresse': _v('adresse'),
      'gouvernorat': _v('gouvernorat'),
      'delegation': _v('delegation'),
      'latitude': _nombre(_v('latitude')),
      'longitude': _nombre(_v('longitude')),
      'horaires': [
        for (var jour = 1; jour <= 6; jour++)
          {'jourSemaine': jour, 'ouverture': _hhmm(_ouverture), 'fermeture': _hhmm(_fermeture)}
      ],
      'nomLogiciel': _v('logiciel'),
      'cleAPI': _v('cle'),
      'motDePasse': _c('mdp').text,
    });
    if (mounted) setState(() => _etape = 4);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _etape == 1 || _etape == 4,
        onPopInvokedWithResult: (parti, _) {
          if (!parti) setState(() => _etape--);
        },
        child: Scaffold(
          appBar: AppBar(title: Text(tr('Inscrire mon officine'))),
          body: Form(
            key: _formulaire,
            child: AutofillGroup(
              child: ListView(
                key: ValueKey(_etape),
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                children: [
                  if (_etape < 4) Etapes(_etape, noms: [tr('Pharmacien'), tr('Officine'), tr('Logiciel')]),
                  ...switch (_etape) {
                    1 => _pharmacien(),
                    2 => _officine(),
                    3 => _logiciel(),
                    _ => _envoyee(),
                  },
                ],
              ),
            ),
          ),
        ),
      );

  List<Widget> _pharmacien() => [
        GrandTitre(tr('Vous'), surtitre: tr('Étape 1 sur 3')),
        _champ('titulaire', tr('Nom du titulaire'), min: 3, icone: Icons.badge_outlined, remplissage: const [AutofillHints.name]),
        _champ('ordre', tr('N° d\'Ordre'), min: 3, icone: Icons.numbers_rounded),
        _champ('email', tr('E-mail'),
            icone: Icons.alternate_email_rounded,
            clavier: TextInputType.emailAddress,
            remplissage: const [AutofillHints.email],
            verifier: (t) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t) ? null : tr('E-mail invalide')),
        _champ('mdp', tr('Mot de passe'),
            min: 8, icone: Icons.lock_outline_rounded, secret: true, remplissage: const [AutofillHints.newPassword]),
        _champ('mdp2', tr('Confirmer le mot de passe'),
            icone: Icons.lock_outline_rounded,
            secret: true,
            verifier: (t) => t == _c('mdp').text.trim() ? null : tr('Les mots de passe sont différents')),
        const SizedBox(height: 4),
        BoutonAction(tr('Continuer'), action: _suivant),
      ];

  List<Widget> _officine() => [
        GrandTitre(tr('Votre officine'), surtitre: tr('Étape 2 sur 3')),
        _champ('nom', tr('Nom de l\'officine'), min: 3, icone: Icons.storefront_outlined),
        _champ('adresse', tr('Adresse'), icone: Icons.home_work_outlined),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _champ('gouvernorat', tr('Gouvernorat'))),
          const SizedBox(width: 10),
          Expanded(child: _champ('delegation', tr('Délégation'))),
        ]),
        BoutonAction(tr('Utiliser ma position actuelle'), secondaire: true, icone: Icons.my_location, action: () async {
          final p = await positionActuelle();
          if (p == null) throw ApiErreur(tr('Position indisponible : saisissez les coordonnées'));
          setState(() {
            _c('latitude').text = '${p.latitude}';
            _c('longitude').text = '${p.longitude}';
          });
        }),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _champ('latitude', tr('Latitude'), clavier: TextInputType.number, verifier: _coordonnee(90))),
          const SizedBox(width: 10),
          Expanded(child: _champ('longitude', tr('Longitude'), clavier: TextInputType.number, verifier: _coordonnee(180))),
        ]),
        _horaire(tr('Ouverture (lundi à samedi)'), _ouverture, (t) => _ouverture = t),
        _horaire(tr('Fermeture'), _fermeture, (t) => _fermeture = t),
        const SizedBox(height: 8),
        BoutonAction(tr('Continuer'), action: _suivant),
      ];

  List<Widget> _logiciel() => [
        GrandTitre(tr('Votre logiciel'), surtitre: tr('Étape 3 sur 3')),
        Bandeau(tr('RX Care lit vos disponibilités dans votre logiciel d\'officine, en lecture seule.'), couleur: turquoise),
        _champ('logiciel', tr('Logiciel d\'officine'), icone: Icons.computer_rounded),
        _champ('cle', tr('Clé API de l\'éditeur'), min: 4, icone: Icons.key_rounded),
        CheckboxListTile(
          value: _certifie,
          onChanged: (v) => setState(() => _certifie = v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Je certifie être le titulaire de cette officine et que ces informations sont exactes.'),
              style: const TextStyle(fontSize: 14)),
        ),
        const SizedBox(height: 8),
        BoutonAction(tr('Envoyer mon inscription'), icone: Icons.send_rounded, action: _inscrire),
      ];

  /// Après l'envoi : l'éditeur du logiciel confirme l'officine, puis elle devient visible.
  List<Widget> _envoyee() {
    final cs = Theme.of(context).colorScheme;
    Widget etat(IconData icone, Color couleur, String titre, String detail, {bool dernier = false}) => IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Column(children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: couleur.withValues(alpha: 0.15), shape: BoxShape.circle),
                child: Icon(icone, color: couleur, size: 20),
              ),
              if (!dernier) Expanded(child: Container(width: 2, color: cs.outline)),
            ]),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20, top: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titre, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(detail, style: TextStyle(color: cs.onSurfaceVariant, height: 1.35)),
                ]),
              ),
            ),
          ]),
        );
    return [
      const SizedBox(height: 16),
      Center(
        child: Container(
          width: 110,
          height: 110,
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: degradeMarque),
          child: const Icon(Icons.mark_email_read_rounded, color: Colors.white, size: 54),
        ),
      ),
      const SizedBox(height: 22),
      Text(tr('Inscription envoyée'),
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(tr('{nom} sera visible par les patients une fois vérifiée.', {'nom': _v('nom')}),
          textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
      const SizedBox(height: 28),
      etat(Icons.check_rounded, vert, tr('Inscription reçue'), tr('Vos informations sont enregistrées.')),
      etat(Icons.hourglass_top_rounded, ambre, tr('Vérification en cours'),
          tr('Nous confirmons votre officine auprès de l\'éditeur de votre logiciel.')),
      etat(Icons.storefront_rounded, cs.onSurfaceVariant, tr('Activation'),
          tr('Votre officine apparaît dans les recherches des patients.'),
          dernier: true),
      const SizedBox(height: 8),
      Bandeau(tr('Connectez-vous avec votre e-mail pour suivre la validation dans l\'onglet Pharmacie.'), couleur: turquoise),
      FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Retour à la connexion'))),
    ];
  }
}

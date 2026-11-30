import 'package:flutter/material.dart';

import '../../api.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/connexion.dart';
import 'officine_screen.dart';

/// DS6, inscription en deux étapes :
/// 1. identité (n° de l'Ordre, officine, e-mail) ;
/// 2. horaires, garde, logiciel et clé en lecture seule, mot de passe.
class InscriptionScreen extends StatefulWidget {
  const InscriptionScreen({super.key});

  @override
  State<InscriptionScreen> createState() => _InscriptionScreenState();
}

class _InscriptionScreenState extends State<InscriptionScreen> {
  final _numero = TextEditingController();
  final _email = TextEditingController();
  final _cle = TextEditingController();
  final _motDePasse = TextEditingController();
  int _etape = 0;
  InfoOrdre? _info;
  TimeOfDay _ouverture = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _fermeture = const TimeOfDay(hour: 20, minute: 0);
  final Set<String> _gardes = {};
  String? _logiciel;
  String? _erreur;
  bool _enCours = false;
  late final Future<List<Map<String, dynamic>>> _numerosDemo = api
      .numerosInscriptionDemo();
  late Future<List<String>> _logiciels = api.logiciels();

  @override
  void dispose() {
    _numero.dispose();
    _email.dispose();
    _cle.dispose();
    _motDePasse.dispose();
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

  Future<void> _verifierOrdre() => _faire(() async {
    setState(() => _info = null);
    final info = await api.verifierOrdre(_numero.text.trim());
    if (mounted) setState(() => _info = info);
  });

  void _continuer() {
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim())) {
      setState(() => _erreur = tr('Adresse e-mail invalide'));
      return;
    }
    setState(() {
      _erreur = null;
      _etape = 1;
    });
  }

  static String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _heure(bool ouverture) async {
    final t = await showTimePicker(
      context: context,
      initialTime: ouverture ? _ouverture : _fermeture,
    );
    if (t == null) return;
    setState(() => ouverture ? _ouverture = t : _fermeture = t);
  }

  Future<void> _ajouterGarde() async {
    final maintenant = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: maintenant,
      lastDate: maintenant.add(const Duration(days: 90)),
      initialDate: maintenant,
    );
    if (d == null) return;
    setState(
      () => _gardes.add(
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
      ),
    );
  }

  Future<void> _inscrire() => _faire(() async {
    await api.inscrire(
      numeroOrdre: _info!.numeroOrdre,
      email: _email.text.trim(),
      ouverture: _hhmm(_ouverture),
      fermeture: _hhmm(_fermeture),
      gardes: _gardes.toList()..sort(),
      logiciel: _logiciel!,
      cle: _cle.text.trim(),
      motDePasse: _motDePasse.text,
    );
    if (!mounted) return;
    // Officine active : écran « Réservations »
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const OfficineScreen()),
      (route) => route.isFirst,
    );
  });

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
                    sousTitre: tr('Deux étapes, environ deux minutes.'),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      for (var i = 0; i < 2; i++) ...[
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
                    _etape == 0
                        ? tr('1. Identité')
                        : tr('2. Horaires, logiciel et mot de passe'),
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _etape == 0 ? _identite() : _reglages(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _titre(String texte) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(texte, style: const TextStyle(fontWeight: FontWeight.w600)),
  );

  List<Widget> _identite() {
    final info = _info;
    return [
      _titre(
        tr('Numéro d\'inscription au Conseil de l\'Ordre des pharmaciens'),
      ),
      TextField(
        controller: _numero,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          hintText: tr('Ex. 10010'),
          prefixIcon: const Icon(Icons.badge_outlined, color: encre),
          suffixIcon: IconButton(
            tooltip: tr('Vérifier'),
            onPressed: _enCours ? null : _verifierOrdre,
            icon: const Icon(Icons.search_rounded),
          ),
        ),
        // Un autre numéro : l'officine trouvée n'est plus valable
        onChanged: (_) => setState(() => _info = null),
        onSubmitted: (_) => _verifierOrdre(),
      ),
      if (info == null) ...[
        if (_erreur != null) MessageChamp(_erreur!),
        const SizedBox(height: 14),
        BoutonEnvoi(
          texte: tr('Vérifier'),
          enCours: _enCours,
          onPressed: _verifierOrdre,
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
                      _verifierOrdre();
                    },
                  ),
              ],
            );
          },
        ),
      ] else ...[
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
        _titre(tr('E-mail du pharmacien (votre identifiant)')),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: const InputDecoration(
            hintText: 'nom@officine.tn',
            prefixIcon: Icon(Icons.alternate_email_rounded, color: encre),
          ),
          onSubmitted: (_) => _continuer(),
        ),
        if (_erreur != null) MessageChamp(_erreur!),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _continuer,
          child: Text(tr('C\'est mon officine : continuer')),
        ),
      ],
    ];
  }

  List<Widget> _reglages() => [
    _titre(tr('Horaires d\'ouverture')),
    Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => _heure(true),
            child: Text(trf('Ouvre à {h}', {'h': _hhmm(_ouverture)})),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton(
            onPressed: () => _heure(false),
            child: Text(trf('Ferme à {h}', {'h': _hhmm(_fermeture)})),
          ),
        ),
      ],
    ),
    _titre(tr('Jours de garde')),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final g in _gardes.toList()..sort())
          InputChip(
            label: Text(g),
            onDeleted: () => setState(() => _gardes.remove(g)),
          ),
        ActionChip(
          avatar: const Icon(Icons.add_rounded, size: 18),
          label: Text(tr('Ajouter une date')),
          onPressed: _ajouterGarde,
        ),
      ],
    ),
    _titre(tr('Logiciel de l\'officine (lecture seule)')),
    Text(
      tr(
        'Choisissez votre logiciel, puis collez une clé d\'API en LECTURE SEULE. RX Care lit le stock, il ne peut rien écrire.',
      ),
      style: const TextStyle(color: texteDoux),
    ),
    const SizedBox(height: 10),
    FutureBuilder<List<String>>(
      future: _logiciels,
      builder: (context, snap) {
        if (snap.hasError) {
          return TextButton(
            onPressed: () => setState(() => _logiciels = api.logiciels()),
            child: Text(tr('Réessayer')),
          );
        }
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final l in snap.data ?? const <String>[])
              ChoiceChip(
                label: Text(tr(l)),
                selected: _logiciel == l,
                onSelected: (_) => setState(() => _logiciel = l),
                selectedColor: encre,
                showCheckmark: false,
                labelStyle: TextStyle(
                  color: _logiciel == l ? Colors.white : encre,
                ),
              ),
          ],
        );
      },
    ),
    const SizedBox(height: 10),
    Directionality(
      textDirection: TextDirection.ltr,
      child: TextField(
        controller: _cle,
        autocorrect: false,
        decoration: InputDecoration(
          hintText: 'RO-XXXX-XXXX',
          prefixIcon: const Icon(Icons.key_rounded, color: encre),
          suffixIcon: TextButton(
            onPressed: () => _cle.text = 'RO-DEMO-2026',
            child: Text(tr('Clé démo')),
          ),
        ),
      ),
    ),
    _titre(tr('Mot de passe')),
    ChampMotDePasse(
      _motDePasse,
      indication: tr('Mot de passe (8 caractères au moins)'),
    ),
    if (_erreur != null) MessageChamp(_erreur!),
    const SizedBox(height: 16),
    BoutonEnvoi(
      texte: _logiciel == null
          ? tr('Choisissez votre logiciel')
          : tr('Inscrire mon officine'),
      enCours: _enCours,
      onPressed: _logiciel == null ? null : _inscrire,
    ),
    TextButton(
      onPressed: _enCours
          ? null
          : () => setState(() {
              _etape = 0;
              _erreur = null;
            }),
      child: Text(tr('Retour')),
    ),
  ];
}

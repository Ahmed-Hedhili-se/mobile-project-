import 'package:flutter/material.dart';

import '../../api.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';

/// Profil de l'officine : horaires, jours de garde, logiciel en lecture seule.
class ProfilOfficineScreen extends StatefulWidget {
  const ProfilOfficineScreen({super.key, required this.officine});

  final Officine officine;

  @override
  State<ProfilOfficineScreen> createState() => _ProfilOfficineScreenState();
}

class _ProfilOfficineScreenState extends State<ProfilOfficineScreen> {
  late Officine _officine = widget.officine;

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
                    _officine.pharmacie.nom,
                    sousTitre: trf('{a} · Ordre n° {n} · {t}', {
                      'a': _officine.pharmacie.adresse,
                      'n': _officine.numeroOrdre,
                      't': _officine.pharmacienNom,
                    }),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: ReglagesOfficine(
                  officine: _officine,
                  onChange: (o) => setState(() => _officine = o),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bloc commun à l'inscription et au profil.
class ReglagesOfficine extends StatefulWidget {
  const ReglagesOfficine({
    super.key,
    required this.officine,
    required this.onChange,
    this.inscription = false,
  });

  final Officine officine;
  final ValueChanged<Officine> onChange;
  final bool inscription;

  @override
  State<ReglagesOfficine> createState() => _ReglagesOfficineState();
}

class _ReglagesOfficineState extends State<ReglagesOfficine> {
  final _cle = TextEditingController();
  late Future<List<String>> _logiciels = api.logiciels();
  String? _logiciel;
  bool _enCours = false;
  String? _erreur;

  @override
  void dispose() {
    _cle.dispose();
    super.dispose();
  }

  Future<void> _faire(
    Future<Officine> Function() action, [
    String? message,
  ]) async {
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final o = await action();
      widget.onChange(o);
      if (message != null && mounted) afficherMessage(context, message);
    } catch (e) {
      setState(() => _erreur = e.toString());
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _horaire(bool ouverture) async {
    final h = widget.officine.pharmacie;
    final actuel = (ouverture ? _ouverture(h) : _fermeture(h)).split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.parse(actuel[0]),
        minute: int.parse(actuel[1]),
      ),
    );
    if (t == null) return;
    final texte =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    await _faire(
      () => api.modifierOfficine(
        ouverture: ouverture ? texte : _ouverture(h),
        fermeture: ouverture ? _fermeture(h) : texte,
      ),
      tr('Horaires enregistrés'),
    );
  }

  String _ouverture(Pharmacie p) => p.ouverture;
  String _fermeture(Pharmacie p) => p.fermeture;

  Future<void> _ajouterGarde() async {
    final maintenant = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: maintenant,
      lastDate: maintenant.add(const Duration(days: 90)),
      initialDate: maintenant,
    );
    if (d == null) return;
    final iso =
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    await _faire(
      () => api.modifierOfficine(
        gardes: {...widget.officine.gardes, iso}.toList()..sort(),
      ),
      tr('Jour de garde ajouté'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.officine;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          icone: Icons.sync_lock_rounded,
          titre: tr('Logiciel de l\'officine (lecture seule)'),
          enfant: o.logiciel != null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: vertCroix,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            trf('{l} connecté', {'l': o.logiciel!}),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      [
                        if (o.medicamentsLus != null)
                          trf('{n} médicaments lus.', {'n': o.medicamentsLus!}),
                        if (o.synchroLe != null)
                          trf('Dernière lecture {t}.', {
                            't': ilYa(o.synchroLe!),
                          }),
                        tr(
                          'Synchronisation toutes les 5 min. RX Care ne modifie jamais votre stock.',
                        ),
                      ].join(' '),
                      style: const TextStyle(color: texteDoux),
                    ),
                    if (!widget.inscription)
                      TextButton.icon(
                        onPressed: _enCours
                            ? null
                            : () => _faire(api.synchroniser, tr('Stock relu')),
                        icon: const Icon(Icons.sync_rounded),
                        label: Text(tr('Synchroniser maintenant')),
                      ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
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
                            onPressed: () =>
                                setState(() => _logiciels = api.logiciels()),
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
                                onSelected: (_) =>
                                    setState(() => _logiciel = l),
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
                        decoration: InputDecoration(
                          hintText: 'RO-XXXX-XXXX',
                          prefixIcon: const Icon(
                            Icons.key_rounded,
                            color: encre,
                          ),
                          suffixIcon: TextButton(
                            onPressed: () => _cle.text = 'RO-DEMO-2026',
                            child: Text(tr('Clé démo')),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: _enCours || _logiciel == null
                          ? null
                          : () => _faire(
                              () => api.brancherLogiciel(_logiciel!, _cle.text),
                              tr('Logiciel connecté : stock lu'),
                            ),
                      icon: _enCours
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.link_rounded),
                      label: Text(tr('Tester et connecter')),
                    ),
                  ],
                ),
        ),
        if (_erreur != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(_erreur!, style: const TextStyle(color: briqueNon)),
          ),
        const SizedBox(height: 12),
        _Section(
          icone: Icons.schedule_rounded,
          titre: tr('Horaires d\'ouverture'),
          enfant: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _enCours ? null : () => _horaire(true),
                  child: Text(
                    trf('Ouvre à {h}', {'h': _ouverture(o.pharmacie)}),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: _enCours ? null : () => _horaire(false),
                  child: Text(
                    trf('Ferme à {h}', {'h': _fermeture(o.pharmacie)}),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Section(
          icone: Icons.nightlight_round,
          titre: tr('Jours de garde'),
          enfant: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                o.gardes.isEmpty
                    ? tr(
                        'Roulement du gouvernorat appliqué par défaut. Ajoutez vos dates de garde.',
                      )
                    : tr(
                        'Ces jours-là, l\'officine apparaît « de garde » et reste réservable la nuit.',
                      ),
                style: const TextStyle(color: texteDoux),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final g in o.gardes)
                    InputChip(
                      label: Text(g),
                      onDeleted: _enCours
                          ? null
                          : () => _faire(
                              () => api.modifierOfficine(
                                gardes: [...o.gardes]..remove(g),
                              ),
                            ),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 18),
                    label: Text(tr('Ajouter une date')),
                    onPressed: _enCours ? null : _ajouterGarde,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.icone,
    required this.titre,
    required this.enfant,
  });

  final IconData icone;
  final String titre;
  final Widget enfant;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icone, color: vertCroix),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                titre,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        enfant,
      ],
    ),
  );
}

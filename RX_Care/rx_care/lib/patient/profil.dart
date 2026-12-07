/// E14 · Profil et préférences.
library;

import 'package:flutter/material.dart';

import '../api.dart';
import '../commun.dart';
import '../widgets/design.dart';
import 'reservations.dart';
import '../langue.dart';

class ProfilPatient extends StatefulWidget {
  const ProfilPatient({super.key});

  @override
  State<ProfilPatient> createState() => _ProfilPatientState();
}

class _ProfilPatientState extends State<ProfilPatient> {
  Future<void> _zoneParDefaut() async {
    final List zones;
    try {
      zones = await api.get('/zones') as List;
    } on ApiErreur catch (e) {
      if (mounted) message(context, e.message);
      return;
    }
    if (!mounted) return;
    final choix = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(title: Text(tr('Zone par défaut')), children: [
        for (final z in zones)
          SimpleDialogOption(
              onPressed: () => Navigator.pop(context, '${z['gouvernorat']}|${z['delegation']}'),
              child: Text('${z['delegation']} (${z['gouvernorat']})')),
      ]),
    );
    if (choix == null) return;
    await reglages.changer(zoneDefaut: choix);
    if (mounted) setState(() {});
  }

  static String _initiales(String nom) => nom.isEmpty ? '?' : nom.substring(0, nom.length < 2 ? 1 : 2).toUpperCase();

  Widget _groupe(String titre, List<Widget> lignes) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 18, 6, 8),
          child: Text(titre.toUpperCase(),
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: espacement(0.8),
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < lignes.length; i++) ...[
              if (i > 0) const Divider(indent: 70),
              lignes[i],
            ],
          ]),
        ),
      ]);

  static Widget _pictogramme(IconData icone, Color couleur) => Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: couleur, borderRadius: BorderRadius.circular(12)),
        child: Icon(icone, color: Colors.white, size: 20),
      );

  @override
  Widget build(BuildContext context) {
    final nom = api.nom(Role.patient);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 24), children: [
      GrandTitre(tr('Profil')),
      if (!api.connecte(Role.patient))
        DemandeIdentification(() => setState(() {}))
      else
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(gradient: degradeMarque, borderRadius: BorderRadius.circular(28)),
          child: Row(children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: Colors.white.withValues(alpha: 0.22),
              child: Text(_initiales(nom ?? ''),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 20)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(nom ?? '',
                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: espacement(-0.5))),
                Text(api.prefs.getString('telephone') ?? '', style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
              ]),
            ),
            const Icon(Icons.verified_rounded, color: Colors.white),
          ]),
        ),
      _groupe(tr('Affichage'), [
        ListTile(
          leading: _pictogramme(Icons.translate_rounded, const Color(0xFF2563EB)),
          title: Text(tr('Langue')),
          trailing: const ChoixLangue(),
        ),
        ListTile(
          leading: _pictogramme(Icons.text_fields_rounded, const Color(0xFF7C3AED)),
          title: Text(tr('Taille du texte')),
          subtitle: Slider(
            value: reglages.tailleTexte,
            min: 0.9,
            max: 1.4,
            divisions: 5,
            label: '${(reglages.tailleTexte * 100).round()} %',
            onChanged: (v) async {
              await reglages.changer(tailleTexte: v);
              if (mounted) setState(() {});
            },
          ),
        ),
        SwitchListTile(
          secondary: _pictogramme(Icons.dark_mode_rounded, bleuMarine),
          title: Text(tr('Mode sombre')),
          value: reglages.sombre,
          onChanged: (v) async {
            await reglages.changer(sombre: v);
            if (mounted) setState(() {});
          },
        ),
      ]),
      _groupe(tr('Recherche'), [
        ListTile(
          leading: _pictogramme(Icons.place_rounded, const Color(0xFF0F766E)),
          title: Text(tr('Zone par défaut')),
          subtitle: Text(reglages.zoneDefaut?.split('|').last ?? tr('Non définie')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _zoneParDefaut,
        ),
      ]),
      if (api.connecte(Role.patient)) ...[
        _groupe(tr('Notifications'), [
          ListTile(
            leading: _pictogramme(Icons.notifications_rounded, const Color(0xFFEA580C)),
            title: Text(tr('Réponses des pharmacies et alertes')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PageNotifications(Role.patient))),
          ),
        ]),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: orange, side: BorderSide(color: orange.withValues(alpha: 0.4))),
          onPressed: () async {
            await api.fermerSession(Role.patient);
            await api.prefs.remove('telephone');
            if (mounted) setState(() {});
          },
          icon: const Icon(Icons.logout_rounded),
          label: Text(tr('Se déconnecter')),
        ),
      ],
    ]);
  }
}

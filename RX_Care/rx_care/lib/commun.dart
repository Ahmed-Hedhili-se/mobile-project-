/// Thème et composants partagés par les deux espaces.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'api.dart';
import 'langue.dart';

/// Encre : textes et boutons principaux.
const bleuMarine = Color(0xFF0A1A2F);
const turquoise = Color(0xFF14B8A6);
const menthe = Color(0xFF5EEAD4);
const fond = Color(0xFFF2F5F4);
const vert = Color(0xFF15803D);
const orange = Color(0xFFC2410C);
const ambre = Color(0xFFB45309);
const police = 'Jakarta';

/// Police de la derja : Plus Jakarta Sans n'a pas de lettres arabes.
const policeArabe = 'PlexArabe';

/// Dégradé de la marque (logo, carte « Scanner »).
const degradeMarque = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF2DD4BF), Color(0xFF0E7490)],
);

/// Ombre douce des cartes en mode clair.
List<BoxShadow> ombre(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? const []
    : const [BoxShadow(color: Color(0x0F0A1A2F), blurRadius: 24, offset: Offset(0, 8))];

ThemeData themeRxCare([Brightness luminosite = Brightness.light, String famille = police]) {
  final clair = luminosite == Brightness.light;
  const pilule = StadiumBorder();
  final surface = clair ? Colors.white : const Color(0xFF111C2A);
  final surfaceBasse = clair ? const Color(0xFFE9EFEE) : const Color(0xFF1A2738);
  final bord = clair ? const Color(0xFFE3EAE8) : const Color(0xFF223246);
  final fondEcran = clair ? fond : const Color(0xFF070E17);
  final texte = clair ? bleuMarine : const Color(0xFFEAF1F4);
  final discret = clair ? const Color(0xFF5B6B7C) : const Color(0xFF9AABBD);
  final schema = ColorScheme.fromSeed(seedColor: turquoise, brightness: luminosite).copyWith(
    primary: clair ? const Color(0xFF0F766E) : menthe,
    onPrimary: clair ? Colors.white : bleuMarine,
    secondaryContainer: turquoise.withValues(alpha: clair ? 0.16 : 0.22),
    onSecondaryContainer: texte,
    onSurface: texte,
    onSurfaceVariant: discret,
    surface: surface,
    surfaceContainerHighest: surfaceBasse,
    outline: bord,
    outlineVariant: bord,
  );
  final base = ThemeData(brightness: luminosite, fontFamily: famille).textTheme;
  final titres = base.copyWith(
    headlineLarge: base.headlineLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: espacement(-0.6)),
    headlineMedium: base.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: espacement(-0.5)),
    titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: espacement(-0.2)),
  );
  return ThemeData(
    colorScheme: schema,
    fontFamily: famille,
    textTheme: titres.apply(bodyColor: texte, displayColor: texte),
    scaffoldBackgroundColor: fondEcran,
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: fondEcran,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      foregroundColor: texte,
      centerTitle: true,
      titleTextStyle: TextStyle(fontFamily: famille, color: texte, fontSize: 17, fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: clair ? 2 : 0,
      shadowColor: const Color(0x330A1A2F),
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: clair ? BorderSide.none : BorderSide(color: bord),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: clair ? bleuMarine : menthe,
        foregroundColor: clair ? Colors.white : bleuMarine,
        disabledBackgroundColor: surfaceBasse,
        minimumSize: const Size.fromHeight(56),
        shape: pilule,
        textStyle: TextStyle(fontFamily: famille, fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: texte,
        minimumSize: const Size.fromHeight(56),
        shape: pilule,
        side: BorderSide(color: clair ? const Color(0xFFCBD5D3) : bord, width: 1.2),
        textStyle: TextStyle(fontFamily: famille, fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
          shape: pilule, textStyle: TextStyle(fontFamily: famille, fontWeight: FontWeight.w700)),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: texte)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      labelStyle: TextStyle(color: discret),
      floatingLabelStyle: TextStyle(color: schema.primary, fontWeight: FontWeight.w600),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: bord)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: bord)),
      focusedBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: schema.primary, width: 1.6)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : (clair ? const Color(0xFF8394A5) : const Color(0xFF7D8FA3))),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? turquoise : (clair ? const Color(0xFFDCE4E2) : surfaceBasse)),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    sliderTheme: SliderThemeData(activeTrackColor: turquoise, thumbColor: turquoise, inactiveTrackColor: surfaceBasse),
    listTileTheme: ListTileThemeData(
      iconColor: discret,
      titleTextStyle: TextStyle(fontFamily: famille, color: texte, fontSize: 15, fontWeight: FontWeight.w600),
      subtitleTextStyle: TextStyle(fontFamily: famille, color: discret, fontSize: 13),
    ),
    dividerTheme: DividerThemeData(color: bord, thickness: 1, space: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: clair ? bleuMarine : const Color(0xFF223246),
      contentTextStyle: TextStyle(fontFamily: famille, color: Colors.white, fontWeight: FontWeight.w500),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: turquoise, linearTrackColor: surfaceBasse),
  );
}

/// Préférences d'affichage et de recherche (écran Profil).
class Reglages extends ChangeNotifier {
  bool get sombre => api.prefs.getBool('sombre') ?? false;

  /// 'fr' ou 'aeb' (derja tunisienne).
  String get langue => api.prefs.getString('langue') ?? 'fr';
  bool get derja => langue == 'aeb';
  double get tailleTexte => api.prefs.getDouble('tailleTexte') ?? 1;

  /// « gouvernorat|délégation », ou null.
  String? get zoneDefaut => api.prefs.getString('zoneDefaut');

  Future<void> changer({bool? sombre, double? tailleTexte, String? zoneDefaut, String? langue}) async {
    final changeLangue = langue != null && langue != this.langue;
    if (langue != null) await api.prefs.setString('langue', langue);
    if (sombre != null) await api.prefs.setBool('sombre', sombre);
    if (tailleTexte != null) await api.prefs.setDouble('tailleTexte', tailleTexte);
    if (zoneDefaut != null) await api.prefs.setString('zoneDefaut', zoneDefaut);
    notifyListeners();
    // les textes sont calculés dans build() : tout reconstruire, sans perdre l'état des écrans
    if (changeLangue) {
      void reconstruire(Element e) {
        e.markNeedsBuild();
        e.visitChildren(reconstruire);
      }

      WidgetsBinding.instance.rootElement?.visitChildren(reconstruire);
    }
  }
}

final reglages = Reglages();

/// Espacement des lettres : l'arabe s'écrit lié, on n'y touche pas.
double espacement(double valeur) => reglages.derja ? 0 : valeur;

/// Ouverture d'après les horaires (jourSemaine 1 = lundi).
({bool ouverte, String texte}) ouvertureOfficine(List horaires, [DateTime? maintenant]) {
  final m = maintenant ?? DateTime.now();
  final hm = heure(m);
  for (final h in horaires) {
    if (h['jourSemaine'] == m.weekday && hm.compareTo(h['ouverture']) >= 0 && hm.compareTo(h['fermeture']) < 0) {
      return (ouverte: true, texte: tr("Ouverte jusqu'à {h}", {'h': h['fermeture']}));
    }
  }
  return (ouverte: false, texte: tr('Fermée'));
}

void message(BuildContext context, String texte) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texte)));
}

/// Bouton qui se bloque pendant l'action (pas de double envoi) et affiche les erreurs.
class BoutonAction extends StatefulWidget {
  const BoutonAction(this.libelle, {super.key, required this.action, this.icone, this.secondaire = false});

  final String libelle;
  final Future<void> Function()? action;
  final IconData? icone;
  final bool secondaire;

  @override
  State<BoutonAction> createState() => _BoutonActionState();
}

class _BoutonActionState extends State<BoutonAction> {
  bool _enCours = false;

  Future<void> _lancer() async {
    setState(() => _enCours = true);
    try {
      await widget.action!();
    } on ApiErreur catch (e) {
      if (mounted) message(context, e.message);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = _enCours || widget.action == null ? null : _lancer;
    final enfant = _enCours
        ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (widget.icone != null) ...[Icon(widget.icone, size: 20), const SizedBox(width: 8)],
            Flexible(child: Text(widget.libelle, textAlign: TextAlign.center)),
          ]);
    return widget.secondaire
        ? OutlinedButton(onPressed: onPressed, child: enfant)
        : FilledButton(onPressed: onPressed, child: enfant);
  }
}

/// Charge des données, les rafraîchit (tirer vers le bas, ou toutes les [periode]) et gère les erreurs.
class Chargeur<T> extends StatefulWidget {
  const Chargeur({super.key, required this.charger, required this.construire, this.periode});

  final Future<T> Function() charger;
  final List<Widget> Function(BuildContext context, T donnees, Future<void> Function() recharger) construire;
  final Duration? periode;

  @override
  State<Chargeur<T>> createState() => _ChargeurState<T>();
}

class _ChargeurState<T> extends State<Chargeur<T>> {
  T? _donnees;
  String? _erreur;
  bool _pret = false;
  Timer? _minuteur;
  int _demande = 0;

  @override
  void initState() {
    super.initState();
    _recharger();
    if (widget.periode != null) _minuteur = Timer.periodic(widget.periode!, (_) => _recharger());
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    super.dispose();
  }

  Future<void> _recharger() async {
    final numero = ++_demande;
    try {
      final d = await widget.charger();
      if (!mounted || numero != _demande) return;
      setState(() {
        _donnees = d;
        _erreur = null;
        _pret = true;
      });
    } on ApiErreur catch (e) {
      if (!mounted || numero != _demande) return;
      setState(() => _erreur = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_pret && _erreur == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _recharger,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_erreur != null)
            Bandeau(_erreur!, couleur: orange, action: TextButton(onPressed: _recharger, child: Text(tr('Réessayer')))),
          if (_pret) ...widget.construire(context, _donnees as T, _recharger),
        ],
      ),
    );
  }
}

class Bandeau extends StatelessWidget {
  const Bandeau(this.texte, {super.key, this.couleur = ambre, this.action});
  final String texte;
  final Color couleur;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final sombre = Theme.of(context).brightness == Brightness.dark;
    final encre = sombre ? Color.lerp(couleur, Colors.white, 0.55)! : couleur;
    final icone = couleur == vert
        ? Icons.check_circle_rounded
        : couleur == orange
            ? Icons.error_rounded
            : Icons.info_rounded;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 16, 14),
      decoration: BoxDecoration(
        color: encre.withValues(alpha: sombre ? 0.14 : 0.09),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icone, color: encre, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(texte, style: const TextStyle(height: 1.35))),
        ]),
        if (action != null) Align(alignment: AlignmentDirectional.centerEnd, child: action),
      ]),
    );
  }
}

class Pastille extends StatelessWidget {
  const Pastille(this.texte, this.couleur, {super.key});
  final String texte;
  final Color couleur;

  @override
  Widget build(BuildContext context) {
    // éclaircie en mode sombre pour rester lisible
    final encre = Theme.of(context).brightness == Brightness.dark ? Color.lerp(couleur, Colors.white, 0.55)! : couleur;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(9, 5, 11, 5),
      decoration: BoxDecoration(color: encre.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: encre, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(texte, style: TextStyle(color: encre, fontWeight: FontWeight.w700, fontSize: 12)),
      ]),
    );
  }
}

Pastille pastilleEtat(String etat) {
  final (texte, couleur) = switch (etat) {
    'EN_ATTENTE' => (tr('En attente'), ambre),
    'CONFIRMEE' => (tr('Confirmée'), vert),
    'REFUSEE' => (tr('Refusée'), orange),
    'SANS_REPONSE' => (tr('Sans réponse'), orange),
    'ANNULEE' => (tr('Annulée'), Colors.blueGrey),
    'EXPIREE' => (tr('Expirée'), Colors.blueGrey),
    'RETIREE' => (tr('Retirée'), bleuMarine),
    _ => (etat, Colors.blueGrey),
  };
  return Pastille(texte, couleur);
}

class Quantite extends StatelessWidget {
  const Quantite({super.key, required this.valeur, required this.max, required this.onChange});
  final int valeur;
  final int max;
  final ValueChanged<int> onChange;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: tr('Une boîte de moins'),
          onPressed: valeur > 1 ? () => onChange(valeur - 1) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        Text('$valeur', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        IconButton(
          tooltip: tr('Une boîte de plus'),
          onPressed: valeur < max ? () => onChange(valeur + 1) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ]);
}

Future<String?> demanderMotif(BuildContext context, String titre) {
  var saisie = '';
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, maj) => AlertDialog(
        title: Text(titre),
        content: TextField(
          autofocus: true,
          maxLength: 200,
          decoration: InputDecoration(labelText: tr('Motif (obligatoire)')),
          onChanged: (v) => maj(() => saisie = v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Retour'))),
          TextButton(
            onPressed: saisie.length >= 3 ? () => Navigator.pop(context, saisie) : null,
            child: Text(tr('Valider')),
          ),
        ],
      ),
    ),
  );
}

/// Position GPS, ou null si elle est refusée ou indisponible.
Future<Position?> positionActuelle() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return null;
    return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(timeLimit: Duration(seconds: 10)));
  } catch (_) {
    return null;
  }
}

/// Liste des messages envoyés par le serveur (en attendant le push FCM).
class PageNotifications extends StatelessWidget {
  const PageNotifications(this.role, {super.key});
  final Role role;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Notifications'))),
        body: Chargeur<List>(
          charger: () async => await api.get('/auth/notifications', role: role) as List,
          periode: const Duration(seconds: 15),
          construire: (context, liste, _) => [
            if (liste.isEmpty) Text(tr('Aucune notification.')),
            for (final n in liste)
              Card(child: ListTile(title: Text(n['message']), subtitle: Text(dateCourte(n['creeeLe'])))),
          ],
        ),
      );
}

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'commun.dart';
import 'connexion.dart';
import 'patient/accueil.dart';
import 'pharmacien/espace.dart';
import 'widgets/design.dart';
import 'langue.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await api.initialiser();
  runApp(const RxCareApp());
}

class RxCareApp extends StatelessWidget {
  const RxCareApp({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: reglages,
        builder: (context, _) => MaterialApp(
          title: 'RX Care',
          debugShowCheckedModeBanner: false,
          theme: themeRxCare(Brightness.light, reglages.derja ? policeArabe : police),
          darkTheme: themeRxCare(Brightness.dark, reglages.derja ? policeArabe : police),
          // la derja s'écrit en arabe : l'interface passe de droite à gauche
          locale: reglages.derja ? const Locale('ar', 'TN') : const Locale('fr'),
          supportedLocales: const [Locale('fr'), Locale('ar', 'TN')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          themeMode: reglages.sombre ? ThemeMode.dark : ThemeMode.light,
          // la taille choisie dans le profil s'ajoute à celle du téléphone
          builder: (context, enfant) {
            final media = MediaQuery.of(context);
            return AnnotatedRegion<SystemUiOverlayStyle>(
              // icônes de la barre d'état lisibles sur le fond de l'écran
              value: reglages.sombre ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
              child: MediaQuery(
                data: media.copyWith(textScaler: TextScaler.linear(media.textScaler.scale(1) * reglages.tailleTexte)),
                child: enfant!,
              ),
            );
          },
          home: const BienvenuePage(),
        ),
      );
}

const _encreNuit = Color(0xFF06101C);

/// E1 · Bienvenue : la recherche patient ne demande aucun compte.
class BienvenuePage extends StatelessWidget {
  const BienvenuePage({super.key});

  void _ouvrir(BuildContext context, Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  /// Connexion ou création de compte : une fois identifié, le patient arrive dans son espace.
  Future<void> _compte(BuildContext context, Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (context.mounted && api.connecte(Role.patient)) _ouvrir(context, const EspacePatient());
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light, // icônes claires sur le fond sombre
        child: Scaffold(
          backgroundColor: _encreNuit,
          body: Stack(children: [
            // halos de couleur en arrière-plan
            const Positioned(top: -120, right: -100, child: _Halo(340, Color(0xFF14B8A6))),
            const Positioned(top: 260, left: -160, child: _Halo(320, Color(0xFF2563EB))),
            const Positioned(bottom: -140, right: -60, child: _Halo(300, Color(0xFF0E7490))),
            SafeArea(
              child: ListView(padding: const EdgeInsets.fromLTRB(24, 16, 24, 24), children: [
                const Row(children: [
                  Logo(taille: 40),
                  Spacer(),
                  ChoixLangue(surFondSombre: true),
                ]),
                const SizedBox(height: 28),
                const _Vitrine(),
                const SizedBox(height: 28),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: tr('Vos médicaments,\n')),
                    TextSpan(text: tr('sans faire le tour'), style: TextStyle(color: menthe)),
                    TextSpan(text: tr('\ndes pharmacies.')),
                  ]),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: Colors.white, fontWeight: FontWeight.w800, height: 1.15, letterSpacing: espacement(-0.6), fontSize: 32),
                ),
                const SizedBox(height: 14),
                Text(tr('Scannez votre ordonnance et voyez en un instant quelles pharmacies proches l\'ont en stock.'),
                    style: TextStyle(color: Color(0xFFA9B8C9), fontSize: 15, height: 1.45)),
                const SizedBox(height: 28),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: menthe, foregroundColor: bleuMarine),
                  onPressed: () => _ouvrir(context, const EspacePatient()),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(tr('Je suis patient')),
                    SizedBox(width: 8),
                    Icon(Icons.arrow_forward_rounded, size: 20),
                  ]),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.06),
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
                  ),
                  onPressed: () => _ouvrir(
                      context, api.connecte(Role.pharmacien) ? const EspacePharmacien() : const ConnexionPage(Role.pharmacien)),
                  icon: const Icon(Icons.storefront_rounded, size: 20),
                  label: Text(tr('Je suis pharmacien')),
                ),
                const SizedBox(height: 6),
                Wrap(alignment: WrapAlignment.center, children: [
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: menthe),
                    onPressed: () => _compte(context, const InscriptionPatient()),
                    child: Text(tr('Créer un compte')),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: () => _compte(context, const ConnexionPage(Role.patient)),
                    child: Text(tr('Déjà inscrit ? Se connecter')),
                  ),
                ]),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.lock_outline_rounded, size: 14, color: Color(0xFF7D8FA3)),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(tr('Sans compte pour chercher · photo jamais conservée'),
                        style: TextStyle(color: Color(0xFF7D8FA3), fontSize: 12)),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
      );
}

class _Halo extends StatelessWidget {
  const _Halo(this.taille, this.couleur);
  final double taille;
  final Color couleur;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: taille,
          height: taille,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [couleur.withValues(alpha: 0.45), couleur.withValues(alpha: 0)]),
          ),
        ),
      );
}

/// Surface de verre dépoli.
class _Verre extends StatelessWidget {
  const _Verre({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: child,
          ),
        ),
      );
}

/// Exemple de résultat : cartes superposées, comme dans l'application.
class _Vitrine extends StatelessWidget {
  const _Vitrine();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          height: 212,
          child: Stack(clipBehavior: Clip.none, children: [
            // carte arrière, inclinée
            Positioned(
              left: 18,
              right: 18,
              top: 0,
              child: Transform.rotate(
                angle: -0.06,
                child: _Verre(
                  child: Row(children: [
                    Icon(Icons.location_on_rounded, color: menthe),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(tr('3 pharmacies à moins de 2 km'),
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
              ),
            ),
            // carte principale
            Positioned(
              left: 0,
              right: 0,
              top: 62,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 40, offset: Offset(0, 20))],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const IconeTuile(Icons.medication_rounded, plein: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('EXEMPLE'),
                            style: TextStyle(fontSize: 10, letterSpacing: espacement(1), fontWeight: FontWeight.w800, color: Color(0xFF7D8FA3))),
                        Text('Glucophage 850 mg',
                            style: TextStyle(color: bleuMarine, fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: espacement(-0.2))),
                      ]),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(20)),
                      child: Text(tr('En stock'),
                          style: TextStyle(color: vert, fontWeight: FontWeight.w800, fontSize: 12)),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  const Divider(color: Color(0xFFEDF2F1)),
                  const SizedBox(height: 12),
                  Row(children: [
                    Icon(Icons.storefront_rounded, size: 18, color: Color(0xFF5B6B7C)),
                    SizedBox(width: 8),
                    Expanded(
                        child: Text(tr('Pharmacie du Centre'),
                            style: TextStyle(color: bleuMarine, fontWeight: FontWeight.w600))),
                    Text(tr('0,8 km'), style: TextStyle(color: Color(0xFF0F766E), fontWeight: FontWeight.w800)),
                  ]),
                ]),
              ),
            ),
            // pastille flottante
            PositionedDirectional(
              end: 10,
              bottom: 0,
              child: Container(
                padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 14, 8),
                decoration: BoxDecoration(
                  gradient: degradeMarque,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [BoxShadow(color: turquoise.withValues(alpha: 0.5), blurRadius: 24, offset: const Offset(0, 10))],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.qr_code_2_rounded, color: Colors.white, size: 20),
                  SizedBox(width: 6),
                  Text(tr('Réservé · QR prêt'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                ]),
              ),
            ),
          ]),
        ),
      );
}

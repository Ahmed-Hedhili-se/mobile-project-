import 'package:flutter/material.dart';

import '../i18n.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/croix_led.dart';
import 'patient/patient_accueil_screen.dart';
import 'pharmacien/officine_screen.dart';
import 'pharmacien/pharmacien_accueil_screen.dart';

/// Accueil : la croix de pharmacie allumée, puis les deux parcours.
class AccueilScreen extends StatelessWidget {
  const AccueilScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: encreNuit,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-0.6, -0.2),
            radius: 1.2,
            colors: [Color(0xFF0F4A3F), encreNuit],
          ),
        ),
        child: Stack(
          children: [
            LayoutBuilder(
              builder: (context, contraintes) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: contraintes.maxHeight),
                  // L'enseigne se pose juste au-dessus de la feuille des parcours
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [_Enseigne(), _Choix()],
                  ),
                ),
              ),
            ),
            const SafeArea(
              child: Align(
                alignment: AlignmentDirectional.topEnd,
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: _ChoixLangue(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Moitié haute : la nuit, l'enseigne verte et le nom.
class _Enseigne extends StatelessWidget {
  const _Enseigne();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 80, 28, 36),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CroixLed(taille: 128),
                const SizedBox(height: 36),
                const Text(
                  'RX Care',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 52,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -2,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  tr(
                    'Le médicament qu\'il vous faut,\ndans la pharmacie qui l\'a.',
                  ),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 19,
                    fontWeight: FontWeight.w300,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Moitié basse : feuille claire avec les deux parcours.
class _Choix extends StatelessWidget {
  const _Choix();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: papier,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Parcours(
                    principal: true,
                    icone: Icons.search_rounded,
                    titre: tr('Je cherche un médicament'),
                    texte: tr(
                      'Pour moi ou un proche : voir qui l\'a en stock et le réserver.',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PatientAccueilScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _Parcours(
                    principal: false,
                    icone: Icons.storefront_rounded,
                    titre: tr('Je suis pharmacien'),
                    texte: tr(
                      'Confirmez les réservations et remettez-les au comptoir.',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => session.pharmacienConnecte
                            ? const OfficineScreen()
                            : const PharmacienAccueilScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    tr(
                      'Pilote Grand Tunis, avec des pharmacies de démonstration',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: texteDoux, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Parcours extends StatelessWidget {
  const _Parcours({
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
    final rayon = BorderRadius.circular(22);
    return Material(
      color: principal ? vertCroix : Colors.white,
      borderRadius: rayon,
      child: InkWell(
        borderRadius: rayon,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 18, 16, 18),
          decoration: BoxDecoration(
            borderRadius: rayon,
            border: principal ? null : Border.all(color: trait),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: principal
                      ? Colors.white.withValues(alpha: 0.18)
                      : const Color(0xFFE3F3EA),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icone, color: principal ? Colors.white : vertCroix),
              ),
              const SizedBox(width: 14),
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
                        fontWeight: FontWeight.w300,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.arrow_forward_rounded, color: avant, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

/// Choix de la langue, toujours visible sur l'accueil.
class _ChoixLangue extends StatelessWidget {
  const _ChoixLangue();

  @override
  Widget build(BuildContext context) {
    Widget bouton(String code, String libelle) {
      final choisie = session.langue == code;
      return Semantics(
        selected: choisie,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => session.changerLangue(code),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: choisie ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              libelle,
              style: TextStyle(
                color: choisie ? encre : Colors.white.withValues(alpha: 0.8),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [bouton('fr', 'Français'), bouton('ar', 'العربية')],
      ),
    );
  }
}

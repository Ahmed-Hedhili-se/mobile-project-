/// Système visuel de RX Care : marque, tuiles, sélecteurs, barre de navigation.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../commun.dart';
import '../langue.dart';

/// Marque RX Care : une épingle de carte percée d'une croix de pharmacie.
/// Le même dessin sert au logo dans l'application et à l'icône du téléphone (tool/icone.dart).
class PeintreMarque extends CustomPainter {
  const PeintreMarque({this.fond = true, this.echelle = 1.3, this.couleur = Colors.white, this.arrondi = 0.3});

  /// Carré arrondi en dégradé derrière l'épingle.
  final bool fond;

  /// Rayon des coins, en part du côté (0 pour iOS, qui arrondit lui-même).
  final double arrondi;

  /// Taille de l'épingle ; 1 = zone sûre d'une icône adaptative Android.
  final double echelle;
  final Color couleur;

  /// Épingle (croix découpée), dans un carré de côté [s].
  static Path epingle(double s, double echelle) {
    final c = Offset(s / 2, s / 2);
    Offset p(double x, double y) => c + Offset(x, y) * s * echelle;
    final r = 0.17 * s * echelle;
    final tete = p(0, -0.085);
    final pointe = p(0, 0.215);
    // tangentes du cercle vers la pointe
    final d = (pointe - tete).distance;
    final a = math.acos(r / d);
    final base = (pointe - tete).direction;
    final g = tete + Offset.fromDirection(base + a, r);
    final dr = tete + Offset.fromDirection(base - a, r);
    final pointeChemin = Path()
      ..moveTo(g.dx, g.dy)
      ..lineTo(pointe.dx - r * 0.08, pointe.dy - r * 0.12)
      ..quadraticBezierTo(pointe.dx, pointe.dy + r * 0.02, pointe.dx + r * 0.08, pointe.dy - r * 0.12)
      ..lineTo(dr.dx, dr.dy)
      ..close();
    final bras = r * 0.62;
    final epaisseur = r * 0.30;
    final croix = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Rect.fromCenter(center: tete, width: bras * 2, height: epaisseur), Radius.circular(epaisseur / 2)))
      ..addRRect(RRect.fromRectAndRadius(
          Rect.fromCenter(center: tete, width: epaisseur, height: bras * 2), Radius.circular(epaisseur / 2)));
    final corps = Path.combine(PathOperation.union, Path()..addOval(Rect.fromCircle(center: tete, radius: r)), pointeChemin);
    return Path.combine(PathOperation.difference, corps, croix);
  }

  @override
  void paint(Canvas canvas, Size taille) {
    final s = taille.shortestSide;
    if (fond) {
      final rect = Offset.zero & Size(s, s);
      final tuile = RRect.fromRectAndRadius(rect, Radius.circular(s * arrondi));
      canvas.drawRRect(tuile, Paint()..shader = degradeMarque.createShader(rect));
      // reflet en haut à gauche, limité à la tuile
      canvas.save();
      canvas.clipRRect(tuile);
      canvas.drawCircle(Offset(s * 0.18, s * 0.12), s * 0.45,
          Paint()..shader = RadialGradient(colors: [Colors.white.withValues(alpha: 0.28), Colors.white.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: Offset(s * 0.18, s * 0.12), radius: s * 0.45)));
      canvas.restore();
    }
    // ombre portée de l'épingle
    final sol = Offset(s / 2, s / 2 + 0.235 * s * echelle);
    canvas.drawOval(Rect.fromCenter(center: sol, width: 0.18 * s * echelle, height: 0.04 * s * echelle),
        Paint()..color = couleur.withValues(alpha: 0.3));
    canvas.drawPath(epingle(s, echelle), Paint()..color = couleur);
  }

  @override
  bool shouldRepaint(PeintreMarque ancien) =>
      ancien.fond != fond || ancien.echelle != echelle || ancien.couleur != couleur || ancien.arrondi != arrondi;
}

class MarqueRx extends StatelessWidget {
  const MarqueRx({super.key, this.taille = 44});
  final double taille;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: taille,
        child: const CustomPaint(painter: PeintreMarque()),
      );
}

class Logo extends StatelessWidget {
  const Logo({super.key, this.couleur = Colors.white, this.taille = 44});
  final Color couleur;
  final double taille;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        MarqueRx(taille: taille),
        SizedBox(width: taille * 0.26),
        Text('RX Care',
            style: TextStyle(color: couleur, fontSize: taille * 0.56, fontWeight: FontWeight.w800, letterSpacing: espacement(-0.5))),
      ]);
}

/// Carte stylisée (illustration, pas une vraie carte) avec la position et les rayons de recherche.
class CarteIllustree extends StatelessWidget {
  const CarteIllustree({super.key, this.hauteur = 180, this.cercles = 1, this.epingles = true, this.enfant});
  final double hauteur;
  final int cercles;
  final bool epingles;
  final Widget? enfant;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        excluding: enfant == null,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: SizedBox(
            height: hauteur,
            width: double.infinity,
            child: Stack(children: [
              Positioned.fill(
                  child: CustomPaint(painter: _PeintreCarte(cercles, Theme.of(context).brightness == Brightness.dark))),
              if (epingles) ...const [
                _Epingle(Alignment(-0.6, -0.55), Color(0xFF94A3B8)),
                _Epingle(Alignment(0.3, -0.3), turquoise),
                _Epingle(Alignment(0.65, 0.15), turquoise),
                _Epingle(Alignment(0.78, -0.75), Color(0xFFF59E0B)),
              ],
              if (enfant != null) Positioned(left: 14, right: 14, bottom: 14, child: enfant!),
            ]),
          ),
        ),
      );
}

class _Epingle extends StatelessWidget {
  const _Epingle(this.position, this.couleur);
  final Alignment position;
  final Color couleur;

  @override
  Widget build(BuildContext context) => Align(
        alignment: position,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: couleur,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [BoxShadow(color: couleur.withValues(alpha: 0.45), blurRadius: 12, offset: const Offset(0, 4))],
          ),
          child: const Icon(Icons.add, color: Colors.white, size: 16),
        ),
      );
}

class _PeintreCarte extends CustomPainter {
  _PeintreCarte(this.cercles, this.sombre);
  final int cercles;
  final bool sombre;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = sombre ? const Color(0xFF0F1B29) : const Color(0xFFE4ECEA));
    final bloc = Paint()..color = sombre ? const Color(0xFF16263A) : const Color(0xFFF6FAF9);
    for (var x = -20.0; x < s.width; x += 76) {
      for (var y = -16.0; y < s.height; y += 62) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, 62, 48), const Radius.circular(10)), bloc);
      }
    }
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(s.width * .64, s.height * .08, s.width * .26, s.height * .3), const Radius.circular(18)),
        Paint()..color = sombre ? const Color(0xFF15372F) : const Color(0xFFCDEEE0));
    void route(Offset a, Offset b, Color c, double l) => canvas.drawLine(
        a,
        b,
        Paint()
          ..color = c
          ..strokeWidth = l
          ..strokeCap = StrokeCap.round);
    final rue = sombre ? const Color(0xFF223449) : Colors.white;
    route(Offset(0, s.height * .33), Offset(s.width, s.height * .2), rue, 12);
    route(Offset(0, s.height * .66), Offset(s.width, s.height * .6), sombre ? const Color(0xFF3B3420) : const Color(0xFFFDE9B5), 12);
    route(Offset(s.width * .3, 0), Offset(s.width * .4, s.height), rue, 10);
    route(Offset(s.width * .78, 0), Offset(s.width * .7, s.height), rue, 10);

    final centre = Offset(s.width * .4, s.height * .52);
    for (var i = cercles; i >= 1; i--) {
      final r = s.height * .28 * i;
      canvas.drawCircle(centre, r, Paint()..color = turquoise.withValues(alpha: 0.10));
      canvas.drawCircle(
          centre,
          r,
          Paint()
            ..color = turquoise.withValues(alpha: 0.7)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }
    canvas.drawCircle(centre, 18, Paint()..color = const Color(0x332563EB));
    canvas.drawCircle(centre, 9, Paint()..color = Colors.white);
    canvas.drawCircle(centre, 6, Paint()..color = const Color(0xFF2563EB));
  }

  @override
  bool shouldRepaint(_PeintreCarte ancien) => ancien.cercles != cercles || ancien.sombre != sombre;
}

/// 1 Photo — 2 Vérification — 3 Envoi
class Etapes extends StatelessWidget {
  const Etapes(this.courante, {super.key, this.surFondSombre = false, this.noms});
  final int courante;
  final bool surFondSombre;

  /// Trois noms d'étape ; par défaut, ceux du scan d'ordonnance.
  final List<String>? noms;

  @override
  Widget build(BuildContext context) {
    final noms = this.noms ?? [tr('Photo'), tr('Vérification'), tr('Envoi')];
    final cs = Theme.of(context).colorScheme;
    final texte = surFondSombre ? Colors.white : cs.onSurface;
    final piste = surFondSombre ? Colors.white24 : cs.surfaceContainerHighest;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(children: [
        for (var i = 1; i <= 3; i++) ...[
          if (i > 1) const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                height: 6,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  color: i <= courante ? null : piste,
                  gradient: i <= courante ? degradeMarque : null,
                ),
              ),
              const SizedBox(height: 6),
              Text('$i · ${noms[i - 1]}',
                  style: TextStyle(
                    fontSize: 12,
                    color: i <= courante ? texte : texte.withValues(alpha: 0.55),
                    fontWeight: i == courante ? FontWeight.w800 : FontWeight.w500,
                  )),
            ]),
          ),
        ],
      ]),
    );
  }
}

class IconeTuile extends StatelessWidget {
  const IconeTuile(this.icone, {super.key, this.couleur = turquoise, this.plein = false});
  final IconData icone;
  final Color couleur;
  final bool plein;

  @override
  Widget build(BuildContext context) {
    final sombre = Theme.of(context).brightness == Brightness.dark;
    final encre = sombre ? Color.lerp(couleur, Colors.white, 0.35)! : couleur;
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: plein ? null : encre.withValues(alpha: sombre ? 0.16 : 0.11),
        gradient: plein ? degradeMarque : null,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(icone, color: plein ? Colors.white : encre, size: 24),
    );
  }
}

/// Carte cliquable : icône, sur-titre, titre, sous-titre.
class Tuile extends StatelessWidget {
  const Tuile({
    super.key,
    this.icone,
    required this.titre,
    this.surtitre,
    this.sousTitre,
    this.fin,
    this.onTap,
    this.selectionnee = false,
    this.couleurIcone = turquoise,
  });

  final IconData? icone;
  final String titre;
  final String? surtitre, sousTitre;
  final Widget? fin;
  final VoidCallback? onTap;
  final bool selectionnee;
  final Color couleurIcone;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: selectionnee ? Color.alphaBlend(turquoise.withValues(alpha: 0.08), cs.surface) : null,
      shape: selectionnee
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: turquoise, width: 2))
          : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            if (icone != null) ...[IconeTuile(icone!, couleur: couleurIcone), const SizedBox(width: 14)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (surtitre != null)
                  Text(surtitre!.toUpperCase(),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: espacement(0.6), color: cs.onSurfaceVariant)),
                Text(titre, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                if (sousTitre != null) ...[
                  const SizedBox(height: 2),
                  Text(sousTitre!, style: TextStyle(color: cs.onSurfaceVariant, height: 1.3)),
                ],
              ]),
            ),
            if (fin != null) ...[const SizedBox(width: 8), fin!],
          ]),
        ),
      ),
    );
  }
}

/// Sélecteur à segments (Patient / Pharmacien, Liste / Carte…) : une pastille glisse sous le choix.
class Segments<T> extends StatelessWidget {
  const Segments({super.key, required this.choix, required this.valeur, required this.onChange});
  final Map<T, String> choix;
  final T valeur;
  final ValueChanged<T> onChange;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final entrees = choix.entries.toList();
    final rang = entrees.indexWhere((e) => e.key == valeur);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        height: 50,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(25)),
        child: LayoutBuilder(builder: (context, boite) {
          final largeur = boite.maxWidth / entrees.length;
          return Stack(children: [
            if (rang >= 0)
              AnimatedPositionedDirectional(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                start: largeur * rang,
                top: 0,
                bottom: 0,
                width: largeur,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(21),
                    boxShadow: const [BoxShadow(color: Color(0x190A1A2F), blurRadius: 10, offset: Offset(0, 3))],
                  ),
                ),
              ),
            Row(children: [
              for (final e in entrees)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: e.key == valeur,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(21),
                      onTap: () => onChange(e.key),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            e.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: e.key == valeur ? FontWeight.w800 : FontWeight.w600,
                              color: e.key == valeur ? cs.onSurface : cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ]);
        }),
      ),
    );
  }
}

class ElementNav {
  const ElementNav(this.icone, this.iconeActive, this.libelle);
  final IconData icone, iconeActive;
  final String libelle;
}

/// Barre de navigation flottante, commune aux deux espaces.
class BarreNavigation extends StatelessWidget {
  const BarreNavigation({super.key, required this.elements, required this.index, required this.onChange});
  final List<ElementNav> elements;
  final int index;
  final ValueChanged<int> onChange;

  @override
  Widget build(BuildContext context) {
    final sombre = Theme.of(context).brightness == Brightness.dark;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Container(
          height: 70,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: sombre ? const Color(0xFF16263A) : bleuMarine,
            borderRadius: BorderRadius.circular(28),
            boxShadow: const [BoxShadow(color: Color(0x400A1A2F), blurRadius: 30, offset: Offset(0, 12))],
          ),
          child: Row(children: [
            for (var i = 0; i < elements.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == index,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChange(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      decoration: BoxDecoration(
                        color: i == index ? menthe : Colors.transparent,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(i == index ? elements[i].iconeActive : elements[i].icone,
                            size: 23, color: i == index ? bleuMarine : Colors.white.withValues(alpha: 0.72)),
                        const SizedBox(height: 2),
                        Text(
                          elements[i].libelle,
                          maxLines: 1,
                          overflow: TextOverflow.fade,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: i == index ? FontWeight.w800 : FontWeight.w600,
                            color: i == index ? bleuMarine : Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class TitreSection extends StatelessWidget {
  const TitreSection(this.texte, {super.key, this.action});
  final String texte;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Row(children: [
          Expanded(
              child: Text(texte, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: espacement(-0.2)))),
          ?action,
        ]),
      );
}

/// Grand titre en tête des écrans à onglets.
class GrandTitre extends StatelessWidget {
  const GrandTitre(this.titre, {super.key, this.surtitre, this.fin});
  final String titre;
  final String? surtitre;
  final Widget? fin;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 18),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (surtitre != null)
                Text(surtitre!,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600, fontSize: 13)),
              Text(titre, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: espacement(-0.6), height: 1.15)),
            ]),
          ),
          ?fin,
        ]),
      );
}

/// Bouton rond discret (cloche, fermer…).
class BoutonRond extends StatelessWidget {
  const BoutonRond(this.icone, {super.key, required this.onPressed, required this.tooltip, this.pastille = false});
  final IconData icone;
  final VoidCallback onPressed;
  final String tooltip;
  final bool pastille;

  @override
  Widget build(BuildContext context) => Stack(children: [
        IconButton.filledTonal(
          tooltip: tooltip,
          style: IconButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.surface,
            fixedSize: const Size(48, 48),
            shadowColor: const Color(0x330A1A2F),
            elevation: Theme.of(context).brightness == Brightness.dark ? 0 : 2,
          ),
          onPressed: onPressed,
          icon: Icon(icone),
        ),
        if (pastille)
          const PositionedDirectional(end: 12, top: 12, child: CircleAvatar(radius: 4, backgroundColor: Color(0xFFF97316))),
      ]);
}

/// Écran ou liste vide : grande icône, titre, explication, action éventuelle.
class EtatVide extends StatelessWidget {
  const EtatVide({super.key, required this.icone, required this.titre, this.texte, this.action});
  final IconData icone;
  final String titre;
  final String? texte;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 8),
      child: Column(children: [
        Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [turquoise.withValues(alpha: 0.22), const Color(0xFF0E7490).withValues(alpha: 0.10)],
            ),
          ),
          child: Icon(icone, size: 42, color: cs.primary),
        ),
        const SizedBox(height: 18),
        Text(titre,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: espacement(-0.2))),
        if (texte != null) ...[
          const SizedBox(height: 6),
          Text(texte!, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
        ],
        if (action != null) ...[const SizedBox(height: 20), action!],
      ]),
    );
  }
}

/// FR | تونسي : change la langue de toute l'application.
class ChoixLangue extends StatelessWidget {
  const ChoixLangue({super.key, this.surFondSombre = false});
  final bool surFondSombre;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget option(String code, String libelle, String nomComplet) {
      final actif = reglages.langue == code;
      return Semantics(
        button: true,
        selected: actif,
        label: nomComplet,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () => reglages.changer(langue: code),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: actif ? menthe : Colors.transparent, borderRadius: BorderRadius.circular(16)),
            child: Text(libelle,
                style: TextStyle(
                  fontFamily: code == 'aeb' ? policeArabe : police,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: actif ? bleuMarine : (surFondSombre ? Colors.white : cs.onSurface),
                )),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: surFondSombre ? Colors.white.withValues(alpha: 0.08) : cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        border: surFondSombre ? Border.all(color: Colors.white.withValues(alpha: 0.14)) : null,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        option('fr', 'FR', 'Français'),
        option('aeb', 'تونسي', 'Derja tunisienne'),
      ]),
    );
  }
}

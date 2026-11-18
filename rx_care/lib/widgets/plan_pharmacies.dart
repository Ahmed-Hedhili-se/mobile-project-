import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';

/// Plan schématique : les officines placées autour du centre de la zone, avec des cercles de distance.
/// (Aucune tuile de carte à télécharger : le plan s'affiche aussi hors connexion.)
class PlanPharmacies extends StatelessWidget {
  const PlanPharmacies({
    super.key,
    required this.zone,
    required this.pharmacies,
    required this.selection,
    required this.onSelection,
  });

  final ZoneRecherche zone;
  final List<Pharmacie> pharmacies;
  final Pharmacie? selection;
  final ValueChanged<Pharmacie> onSelection;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final taille = Size(c.maxWidth, math.min(c.maxWidth, 420));
        final projection = _Projection(zone, pharmacies, taille);
        return SizedBox(
          width: taille.width,
          height: taille.height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _Fond(projection))),
                for (final p in pharmacies)
                  _Repere(
                    position: projection.point(p.lat, p.lng),
                    pharmacie: p,
                    choisie: selection?.id == p.id,
                    onTap: () => onSelection(p),
                  ),
                PositionedDirectional(start: 12, top: 12, child: _Legende()),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Projection {
  _Projection(this.zone, List<Pharmacie> pharmacies, this.taille) {
    final km = [
      for (final p in pharmacies) _kmDepuisCentre(p.lat, p.lng).distance,
    ];
    final plusLoin = km.isEmpty ? 2.0 : km.reduce(math.max);
    rayonKm = math.max(1.5, plusLoin * 1.15);
  }

  final ZoneRecherche zone;
  final Size taille;
  late final double rayonKm;

  Offset _kmDepuisCentre(double lat, double lng) {
    final dx =
        (lng - zone.centreLng) *
        111.32 *
        math.cos(zone.centreLat * math.pi / 180);
    final dy = (lat - zone.centreLat) * 110.57;
    return Offset(dx, -dy);
  }

  Offset get centre => Offset(taille.width / 2, taille.height / 2);
  double get pixelsParKm =>
      (math.min(taille.width, taille.height) / 2 - 22) / rayonKm;

  Offset point(double lat, double lng) =>
      centre + _kmDepuisCentre(lat, lng) * pixelsParKm;
}

class _Fond extends CustomPainter {
  _Fond(this.p);

  final _Projection p;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFE4EEEA),
    );
    // Quadrillage léger, comme un plan de quartier
    final grille = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 28) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grille);
    }
    for (var y = 0.0; y < size.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grille);
    }
    // Cercles de distance
    final cercle = Paint()
      ..style = PaintingStyle.stroke
      ..color = bleuZone.withValues(alpha: 0.25)
      ..strokeWidth = 1.2;
    for (final km in [1, 2, 5, 10, 20, 50]) {
      if (km > p.rayonKm) break;
      canvas.drawCircle(p.centre, km * p.pixelsParKm, cercle);
      final texte = TextPainter(
        text: TextSpan(
          text: '$km km',
          style: const TextStyle(
            fontSize: 10,
            color: bleuZone,
            fontFamily: policeRxCare,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      texte.paint(canvas, p.centre + Offset(4, -km * p.pixelsParKm - 13));
    }
    // Centre de la zone recherchée
    canvas.drawCircle(
      p.centre,
      9,
      Paint()..color = bleuZone.withValues(alpha: 0.2),
    );
    canvas.drawCircle(p.centre, 5, Paint()..color = bleuZone);
  }

  @override
  bool shouldRepaint(_Fond ancien) =>
      ancien.p.rayonKm != p.rayonKm || ancien.p.taille != p.taille;
}

Color couleurNiveau(String? niveau) => switch (niveau) {
  'disponible' => vertCroix,
  'peu' => ambrePartiel,
  'rupture' => briqueNon,
  _ => texteDoux,
};

class _Repere extends StatelessWidget {
  const _Repere({
    required this.position,
    required this.pharmacie,
    required this.choisie,
    required this.onTap,
  });

  final Offset position;
  final Pharmacie pharmacie;
  final bool choisie;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final couleur = couleurNiveau(pharmacie.niveauStock);
    final d = choisie ? 34.0 : 26.0;
    return Positioned(
      left: position.dx - d / 2,
      top: position.dy - d / 2,
      child: Semantics(
        button: true,
        label: '${pharmacie.nom}, ${niveauTexte(pharmacie.niveauStock)}',
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: d,
            height: d,
            decoration: BoxDecoration(
              color: couleur,
              shape: BoxShape.circle,
              border: Border.all(
                color: pharmacie.deGarde ? encre : Colors.white,
                width: choisie ? 3 : 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: couleur.withValues(alpha: 0.4),
                  blurRadius: choisie ? 12 : 6,
                ),
              ],
            ),
            child: Icon(Icons.add, color: Colors.white, size: d * 0.62),
          ),
        ),
      ),
    );
  }
}

class _Legende extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    Widget ligne(Color c, String t) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(t, style: const TextStyle(fontSize: 11.5)),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ligne(vertCroix, tr('Disponible')),
          ligne(ambrePartiel, tr('Peu de stock')),
          ligne(briqueNon, tr('Rupture')),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: encre, width: 2),
                ),
              ),
              const SizedBox(width: 6),
              Text(tr('De garde'), style: const TextStyle(fontSize: 11.5)),
            ],
          ),
        ],
      ),
    );
  }
}

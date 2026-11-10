import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// La croix verte à LED des pharmacies tunisiennes.
///
/// [animee] : une onde lumineuse part du centre, comme sur les enseignes.
/// Le mouvement est coupé si l'utilisateur a demandé moins d'animations.
class CroixLed extends StatefulWidget {
  const CroixLed({
    super.key,
    this.taille = 120,
    this.animee = true,
    this.allumee = true,
  });

  final double taille;
  final bool animee;

  /// Éteinte : les LED restent sombres (aucun résultat pour l'instant).
  final bool allumee;

  @override
  State<CroixLed> createState() => _CroixLedState();
}

class _CroixLedState extends State<CroixLed>
    with SingleTickerProviderStateMixin {
  late final AnimationController _onde = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _mettreAJour();
  }

  @override
  void didUpdateWidget(CroixLed ancien) {
    super.didUpdateWidget(ancien);
    _mettreAJour();
  }

  void _mettreAJour() {
    final reduire = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.animee && !reduire) {
      if (!_onde.isAnimating) _onde.repeat();
    } else {
      _onde.stop();
      _onde.value = 0.55;
    }
  }

  @override
  void dispose() {
    _onde.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Croix de pharmacie',
      child: SizedBox.square(
        dimension: widget.taille,
        child: AnimatedBuilder(
          animation: _onde,
          builder: (_, _) => CustomPaint(
            painter: _PeintreCroix(phase: _onde.value, allumee: widget.allumee),
          ),
        ),
      ),
    );
  }
}

class _PeintreCroix extends CustomPainter {
  _PeintreCroix({required this.phase, required this.allumee});

  final double phase;
  final bool allumee;

  static const _n = 13; // LED par côté
  static const _bras = 2; // demi-largeur des bras

  @override
  void paint(Canvas canvas, Size size) {
    final pas = size.width / _n;
    final rayon = pas * 0.36;
    const c = _n ~/ 2;
    final front = phase * (c + 3) - 1.5;

    final eteinte = Paint()..color = vertNeon.withValues(alpha: 0.10);
    final halo = Paint()
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, pas * 0.55);
    final led = Paint();

    for (var i = 0; i < _n; i++) {
      for (var j = 0; j < _n; j++) {
        final di = (i - c).abs();
        final dj = (j - c).abs();
        if (di > _bras && dj > _bras) continue;

        final centre = Offset((i + 0.5) * pas, (j + 0.5) * pas);
        if (!allumee) {
          canvas.drawCircle(centre, rayon, eteinte);
          continue;
        }
        final distance = math.max(di, dj).toDouble();
        final onde = math.exp(-math.pow(distance - front, 2) / 2.2);
        final intensite = (0.55 + 0.45 * onde).clamp(0.0, 1.0);

        halo.color = vertNeon.withValues(alpha: 0.45 * intensite);
        canvas.drawCircle(centre, rayon * 1.6, halo);
        led.color = Color.lerp(vertCroix, const Color(0xFFC9FFE0), onde * 0.7)!;
        canvas.drawCircle(centre, rayon, led);
      }
    }
  }

  @override
  bool shouldRepaint(_PeintreCroix ancien) =>
      ancien.phase != phase || ancien.allumee != allumee;
}

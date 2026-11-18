import 'dart:async';

import 'package:flutter/material.dart';

/// Se reconstruit chaque seconde avec le temps restant jusqu'à [limite].
class CompteARebours extends StatefulWidget {
  const CompteARebours({
    super.key,
    required this.limite,
    required this.builder,
    this.onFini,
  });

  final DateTime limite;
  final Widget Function(BuildContext context, Duration reste) builder;
  final VoidCallback? onFini;

  @override
  State<CompteARebours> createState() => _CompteAReboursState();
}

class _CompteAReboursState extends State<CompteARebours> {
  Timer? _minuterie;
  bool _signale = false;

  @override
  void initState() {
    super.initState();
    _minuterie = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (!_signale && _reste <= Duration.zero) {
        _signale = true;
        widget.onFini?.call();
      }
    });
  }

  @override
  void dispose() {
    _minuterie?.cancel();
    super.dispose();
  }

  Duration get _reste {
    final r = widget.limite.difference(DateTime.now());
    return r.isNegative ? Duration.zero : r;
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _reste);
}

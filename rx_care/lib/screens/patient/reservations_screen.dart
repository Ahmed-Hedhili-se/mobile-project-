import 'package:flutter/material.dart';

import '../../api.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../widgets/communs.dart';
import 'patient_accueil_screen.dart';
import 'reservation_screen.dart';

/// Toutes les réservations du compte (en cours et passées).
class ReservationsScreen extends StatefulWidget {
  const ReservationsScreen({super.key});

  @override
  State<ReservationsScreen> createState() => _ReservationsScreenState();
}

class _ReservationsScreenState extends State<ReservationsScreen> {
  late Future<List<Reservation>> _liste = api.mesReservations();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              EnTeteEncre(children: [TitreEnTete(tr('Mes réservations'))]),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: FutureBuilder<List<Reservation>>(
                  future: _liste,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return MessageErreur(
                        snap.error!,
                        reessayer: () =>
                            setState(() => _liste = api.mesReservations()),
                      );
                    }
                    if (!snap.hasData) return const Chargement();
                    if (snap.data!.isEmpty) {
                      return MessageEtat(
                        icone: Icons.history_rounded,
                        titre: tr('Aucune réservation'),
                      );
                    }
                    return Column(
                      children: [
                        for (final r in snap.data!)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: CarteReservation(
                              reservation: r,
                              onTap: () => Navigator.of(context)
                                  .push(
                                    MaterialPageRoute(
                                      builder: (_) => ReservationScreen(
                                        reservationId: r.id,
                                        initiale: r,
                                      ),
                                    ),
                                  )
                                  .then(
                                    (_) => setState(
                                      () => _liste = api.mesReservations(),
                                    ),
                                  ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

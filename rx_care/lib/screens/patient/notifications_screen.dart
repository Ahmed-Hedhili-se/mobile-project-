import 'package:flutter/material.dart';

import '../../api.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import 'reservation_screen.dart';
import 'resultats_screen.dart';

/// Notifications : réservation confirmée / refusée / expirée, médicament de retour en stock.
/// Visibles sans compte pour les alertes de cet appareil.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<Notifications> _notifs = api.notifications();

  @override
  void initState() {
    super.initState();
    _notifs.then((_) => api.notificationsLues()).ignore();
  }

  Future<void> _ouvrir(NotificationRx n) async {
    final lien = n.lien;
    Widget? ecran;
    if (lien['reservation_id'] is String) {
      ecran = ReservationScreen(
        reservationId: lien['reservation_id'] as String,
      );
    } else if (lien['medicament_id'] is String) {
      final meds = await api.medicaments('');
      final m = meds.where((x) => x.id == lien['medicament_id']).firstOrNull;
      if (m != null) {
        ecran = ResultatsScreen(
          medicament: m,
          delegation: lien['delegation'] as String,
          niveau: lien['niveau'] as int? ?? 1,
        );
      }
    }
    if (ecran != null && mounted) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran!));
    }
  }

  static (IconData, Color) _style(String type) => switch (type) {
    'retour_en_stock' => (Icons.inventory_2_outlined, vertCroix),
    'reservation_confirmee' => (Icons.qr_code_2_rounded, vertCroix),
    'reservation_refusee' ||
    'reservation_sans_reponse' => (Icons.error_outline_rounded, briqueNon),
    _ => (Icons.schedule_rounded, ambrePartiel),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              EnTeteEncre(children: [TitreEnTete(tr('Notifications'))]),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: FutureBuilder<Notifications>(
                  future: _notifs,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return MessageErreur(
                        snap.error!,
                        reessayer: () =>
                            setState(() => _notifs = api.notifications()),
                      );
                    }
                    if (!snap.hasData) return const Chargement();
                    final liste = snap.data!.liste;
                    if (liste.isEmpty) {
                      return MessageEtat(
                        icone: Icons.notifications_none_rounded,
                        titre: tr('Rien pour l\'instant'),
                        texte: tr(
                          'Vous serez prévenu ici quand une pharmacie répond ou qu\'un médicament suivi revient.',
                        ),
                      );
                    }
                    return Panneau(
                      lignes: [
                        for (final n in liste)
                          ListTile(
                            contentPadding:
                                const EdgeInsetsDirectional.fromSTEB(
                                  14,
                                  10,
                                  14,
                                  10,
                                ),
                            leading: Icon(
                              _style(n.type).$1,
                              color: _style(n.type).$2,
                              size: 28,
                            ),
                            title: Text(
                              tr(n.titre),
                              style: TextStyle(
                                fontWeight: n.lu
                                    ? FontWeight.w500
                                    : FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '${tr(n.texte)}\n${ilYa(n.creeLe)}',
                              style: const TextStyle(color: texteDoux),
                            ),
                            isThreeLine: true,
                            onTap: () => _ouvrir(n),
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

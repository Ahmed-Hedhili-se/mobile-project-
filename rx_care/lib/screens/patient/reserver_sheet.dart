import 'package:flutter/material.dart';

import '../../api.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../session.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/connexion.dart';
import 'reservation_screen.dart';

/// Réserver : choisir la quantité (plafond = ordonnance), se connecter si besoin, envoyer.
/// Ouvre ensuite l'écran de suivi de la réservation.
Future<void> reserverDans(
  BuildContext context, {
  required Pharmacie pharmacie,
  required Medicament medicament,
  Ordonnance? ordonnance,
  String? delegation,
  int niveau = 1,
}) async {
  final plafond = ordonnance?.quantitePour(medicament.id) ?? 1;
  final quantite = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _FeuilleReservation(
      pharmacie: pharmacie,
      medicament: medicament,
      plafond: plafond,
      avecOrdonnance: ordonnance != null,
    ),
  );
  if (quantite == null || !context.mounted) return;
  if (!await assurerConnexionPatient(context) || !context.mounted) return;
  try {
    final r = await api.reserver(
      pharmacie: pharmacie,
      medicament: medicament,
      quantite: quantite,
      profil: session.profilActif,
      ordonnanceId: ordonnance?.id,
      delegation: delegation,
      niveau: niveau,
    );
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReservationScreen(reservationId: r.id, initiale: r),
      ),
    );
  } on ApiException catch (e) {
    if (!context.mounted) return;
    if (!e.indisponible) {
      afficherMessage(context, e.message, erreur: true);
      return;
    }
    final zone = delegation ?? pharmacie.delegation;
    final autre = await showModalBottomSheet<(Pharmacie, int)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FeuilleIndisponible(
        motif: e.message,
        exclue: pharmacie,
        medicament: medicament,
        delegation: zone,
        niveau: niveau,
      ),
    );
    if (autre != null && context.mounted) {
      await reserverDans(
        context,
        pharmacie: autre.$1,
        medicament: medicament,
        ordonnance: ordonnance,
        delegation: zone,
        niveau: autre.$2,
      );
    }
  } catch (e) {
    if (context.mounted) afficherMessage(context, e.toString(), erreur: true);
  }
}

/// DS4, étape 7 : « Indisponible » et les autres officines, en élargissant si besoin.
class _FeuilleIndisponible extends StatefulWidget {
  const _FeuilleIndisponible({
    required this.motif,
    required this.exclue,
    required this.medicament,
    required this.delegation,
    required this.niveau,
  });

  final String motif;
  final Pharmacie exclue;
  final Medicament medicament;
  final String delegation;
  final int niveau;

  @override
  State<_FeuilleIndisponible> createState() => _FeuilleIndisponibleState();
}

class _FeuilleIndisponibleState extends State<_FeuilleIndisponible> {
  late final Future<(List<Pharmacie>, int)> _autres = _chercher();

  Future<(List<Pharmacie>, int)> _chercher() async {
    var niveau = widget.niveau;
    while (true) {
      final r = await api.rechercher(
        widget.medicament.id,
        widget.delegation,
        niveau: niveau,
      );
      final libres = [
        for (final p in r.pharmacies)
          if (p.reservable && p.id != widget.exclue.id) p,
      ];
      if (libres.isNotEmpty || !r.zone.peutElargir) {
        return (libres.take(4).toList(), niveau);
      }
      niveau++;
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Indisponible'),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: briqueNon,
            ),
          ),
          const SizedBox(height: 4),
          Text(tr(widget.motif), style: const TextStyle(color: texteDoux)),
          const SizedBox(height: 14),
          FutureBuilder<(List<Pharmacie>, int)>(
            future: _autres,
            builder: (context, snap) {
              if (snap.hasError) return Text(snap.error.toString());
              if (!snap.hasData) return const Chargement();
              final (liste, niveau) = snap.data!;
              if (liste.isEmpty) {
                return Text(
                  tr('Aucune autre officine ouverte ne l\'a pour l\'instant.'),
                );
              }
              return Panneau(
                lignes: [
                  for (final p in liste)
                    ListTile(
                      leading: const Icon(
                        Icons.local_pharmacy_rounded,
                        color: vertCroix,
                      ),
                      title: Text(
                        p.nom,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${p.adresse} · ${distance(p.distanceKm ?? 0)}',
                      ),
                      trailing: FilledButton(
                        onPressed: () => Navigator.of(context).pop((p, niveau)),
                        child: Text(tr('Réserver')),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

class _FeuilleReservation extends StatefulWidget {
  const _FeuilleReservation({
    required this.pharmacie,
    required this.medicament,
    required this.plafond,
    required this.avecOrdonnance,
  });

  final Pharmacie pharmacie;
  final Medicament medicament;
  final int plafond;
  final bool avecOrdonnance;

  @override
  State<_FeuilleReservation> createState() => _FeuilleReservationState();
}

class _FeuilleReservationState extends State<_FeuilleReservation> {
  late int _quantite = widget.plafond.clamp(1, 6);

  @override
  Widget build(BuildContext context) {
    final p = widget.pharmacie;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Réserver'),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    BoiteMedicament(widget.medicament.forme),
                    const SizedBox(width: 12),
                    Expanded(child: NomMedicament(widget.medicament)),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    const Icon(Icons.local_pharmacy_rounded, color: vertCroix),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.nom,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            p.adresse,
                            style: const TextStyle(
                              color: texteDoux,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (p.niveauStock != null) PastilleStatut(p.niveauStock!),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    const Icon(Icons.person_outline_rounded, color: encre),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        trf('Pour : {p}', {'p': tr(session.profilActif.nom)}),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Quantité'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton.filledTonal(
                onPressed: _quantite > 1
                    ? () => setState(() => _quantite--)
                    : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              SizedBox(
                width: 72,
                child: Text(
                  boites(_quantite),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton.filledTonal(
                onPressed: _quantite < widget.plafond
                    ? () => setState(() => _quantite++)
                    : null,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            widget.avecOrdonnance
                ? trf('Au plus {b}, la quantité de l\'ordonnance.', {
                    'b': boites(widget.plafond),
                  })
                : tr('Sans ordonnance scannée : 1 boîte au plus.'),
            style: const TextStyle(color: texteDoux, fontSize: 13),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: bleuZone.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Regle(
                  Icons.timer_outlined,
                  tr('La pharmacie confirme en 15 min au plus.'),
                ),
                _Regle(
                  Icons.qr_code_2_rounded,
                  tr('Ensuite, vous avez 2 h pour retirer avec votre QR code.'),
                ),
                _Regle(
                  Icons.payments_outlined,
                  tr('Vous payez au comptoir. Apportez l\'ordonnance.'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_quantite),
            child: Text(trf('Réserver {b}', {'b': boites(_quantite)})),
          ),
        ],
      ),
    );
  }
}

class _Regle extends StatelessWidget {
  const _Regle(this.icone, this.texte);

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Icon(icone, size: 18, color: bleuZone),
        const SizedBox(width: 10),
        Expanded(child: Text(texte, style: const TextStyle(fontSize: 13.5))),
      ],
    ),
  );
}

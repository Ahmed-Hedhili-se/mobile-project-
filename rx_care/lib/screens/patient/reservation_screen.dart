import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../api.dart';
import '../../config.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/compte_a_rebours.dart';
import '../../widgets/croix_led.dart';
import 'pharmacie_sheet.dart';
import 'reserver_sheet.dart';

/// Suivi d'une réservation : attente (15 min) → QR + 2 h pour retirer → récupérée.
class ReservationScreen extends StatefulWidget {
  const ReservationScreen({
    super.key,
    required this.reservationId,
    this.initiale,
  });

  final String reservationId;
  final Reservation? initiale;

  @override
  State<ReservationScreen> createState() => _ReservationScreenState();
}

class _ReservationScreenState extends State<ReservationScreen> {
  late Reservation? _r = widget.initiale;
  Object? _erreur;
  Timer? _minuterie;
  List<Pharmacie>? _alternatives;
  bool _action = false;

  @override
  void initState() {
    super.initState();
    _charger();
    _minuterie = Timer.periodic(intervalleRafraichissement, (_) => _charger());
  }

  @override
  void dispose() {
    _minuterie?.cancel();
    super.dispose();
  }

  Future<void> _charger() async {
    try {
      final r = await api.reservation(widget.reservationId);
      if (!mounted) return;
      setState(() {
        _r = r;
        _erreur = null;
      });
      if (r.echec && _alternatives == null) {
        final alt = await api.alternatives(r.id);
        if (mounted) setState(() => _alternatives = alt);
      }
      if (!r.active) _minuterie?.cancel();
    } catch (e) {
      if (mounted && _r == null) setState(() => _erreur = e);
    }
  }

  Future<void> _agir(
    Future<Reservation> Function() action,
    String message,
  ) async {
    setState(() => _action = true);
    try {
      final r = await action();
      if (!mounted) return;
      setState(() => _r = r);
      afficherMessage(context, message);
    } catch (e) {
      if (mounted) afficherMessage(context, e.toString(), erreur: true);
    } finally {
      if (mounted) setState(() => _action = false);
    }
  }

  void _partager(Reservation r) {
    final p = r.pharmacie!;
    final texte = trf(
      'Réservation RX Care {code} : {m} ×{q} chez {ph} ({a}). À retirer avant {h} : présentez ce code et l\'ordonnance au comptoir.',
      {
        'code': r.code!,
        'm': r.medicament.libelle,
        'q': r.quantite,
        'ph': p.nom,
        'a': p.adresse,
        'h': heure(r.limiteRetrait!),
      },
    );
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Envoyer à un proche'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              tr('Le proche présente le code au comptoir à votre place.'),
              style: const TextStyle(color: texteDoux),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(texte),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: texte));
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) {
                  afficherMessage(
                    context,
                    tr('Message copié : collez-le dans SMS ou Messenger.'),
                  );
                }
              },
              icon: const Icon(Icons.copy_rounded),
              label: Text(tr('Copier le message')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => ouvrirLien(
                context,
                Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texte)}'),
              ),
              icon: const Icon(Icons.chat_outlined),
              label: Text(tr('Envoyer par WhatsApp (facultatif)')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: r == null
              ? (_erreur != null
                    ? MessageErreur(_erreur!, reessayer: _charger)
                    : const Chargement())
              : ListView(
                  padding: const EdgeInsets.only(bottom: 40),
                  children: [
                    _EnTete(r),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: switch (r.statut) {
                          'en_attente' => _enAttente(r),
                          'confirmee' => _confirmee(r),
                          'cloturee' => _cloturee(r),
                          _ => _terminee(r),
                        },
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  List<Widget> _enAttente(Reservation r) => [
    _Carte(
      child: Column(
        children: [
          const CroixLed(taille: 76),
          const SizedBox(height: 14),
          Text(
            trf('{p} vérifie son rayon', {'p': r.pharmacie!.nom}),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'Elle a 15 minutes pour confirmer. Sans réponse, on vous propose la pharmacie suivante.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: texteDoux),
          ),
          const SizedBox(height: 16),
          CompteARebours(
            limite: r.limiteConfirmation,
            onFini: _charger,
            builder: (_, reste) =>
                _GrosChrono(reste, tr('pour confirmer'), ambrePartiel),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    _RecapPharmacie(r),
    const SizedBox(height: 12),
    TextButton.icon(
      onPressed: _action
          ? null
          : () => _agir(() => api.annuler(r.id), tr('Réservation annulée')),
      style: TextButton.styleFrom(foregroundColor: briqueNon),
      icon: const Icon(Icons.close_rounded),
      label: Text(tr('Annuler la réservation')),
    ),
  ];

  List<Widget> _confirmee(Reservation r) => [
    _Carte(
      child: Column(
        children: [
          Text(
            tr('Présentez ce QR code au comptoir'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            tr(
              'avec l\'ordonnance. Le pharmacien le scanne et vous remet les boîtes.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: texteDoux),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: trait, width: 2),
            ),
            child: QrImageView(
              data: r.qr!,
              size: 210,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: encre,
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: encre,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SelectableText(
            r.code!.split('').join(' '),
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 14),
          CompteARebours(
            limite: r.limiteRetrait!,
            onFini: _charger,
            builder: (_, reste) => _GrosChrono(
              reste,
              trf('pour retirer, avant {h}', {'h': heure(r.limiteRetrait!)}),
              vertCroix,
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    _RecapPharmacie(r),
    const SizedBox(height: 12),
    Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => ouvrirLien(context, lienItineraire(r.pharmacie!)),
            icon: const Icon(Icons.directions_rounded),
            label: Text(tr('Itinéraire')),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _partager(r),
            icon: const Icon(Icons.ios_share_rounded),
            label: Text(tr('Envoyer au proche')),
          ),
        ),
      ],
    ),
    const SizedBox(height: 10),
    FilledButton.icon(
      onPressed: _action
          ? null
          : () => _agir(() => api.recupere(r.id), tr('Bonne guérison !')),
      icon: const Icon(Icons.check_rounded),
      label: Text(tr('J\'ai récupéré')),
    ),
    TextButton.icon(
      onPressed: _action
          ? null
          : () => _agir(() => api.annuler(r.id), tr('Réservation annulée')),
      style: TextButton.styleFrom(foregroundColor: briqueNon),
      icon: const Icon(Icons.close_rounded),
      label: Text(tr('Annuler')),
    ),
  ];

  List<Widget> _cloturee(Reservation r) => [
    _Carte(
      child: MessageEtat(
        icone: Icons.check_circle_outline_rounded,
        titre: tr('Médicament récupéré'),
        texte: trf('{m} ×{q}, {p}. La réservation est terminée.', {
          'm': r.medicament.libelle,
          'q': r.quantite,
          'p': r.pharmacie!.nom,
        }),
      ),
    ),
  ];

  List<Widget> _terminee(Reservation r) => [
    _Carte(
      child: MessageEtat(
        icone: r.statut == 'annulee'
            ? Icons.cancel_outlined
            : Icons.error_outline_rounded,
        couleur: r.statut == 'annulee' ? texteDoux : briqueNon,
        titre: statutTexte(r.statut),
        texte: r.motif == null ? null : tr(r.motif!),
      ),
    ),
    if (r.echec) ...[
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Text(
          tr('Pharmacies suivantes qui l\'ont en stock'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      if (_alternatives == null)
        const Chargement()
      else if (_alternatives!.isEmpty)
        Text(
          tr('Aucune autre officine ouverte ne l\'a pour l\'instant.'),
          style: const TextStyle(color: texteDoux),
        )
      else
        Panneau(
          lignes: [
            for (final p in _alternatives!)
              ListTile(
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  14,
                  8,
                  12,
                  8,
                ),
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
                  style: const TextStyle(color: texteDoux),
                ),
                trailing: FilledButton(
                  onPressed: () => reserverDans(
                    context,
                    pharmacie: p,
                    medicament: r.medicament,
                    delegation: r.delegation,
                    niveau: r.niveau,
                  ),
                  child: Text(tr('Réserver')),
                ),
              ),
          ],
        ),
    ],
  ];
}

class _EnTete extends StatelessWidget {
  const _EnTete(this.r);

  final Reservation r;

  @override
  Widget build(BuildContext context) {
    final couleur = switch (r.statut) {
      'confirmee' => vertNeon,
      'en_attente' => const Color(0xFFFFC56B),
      'cloturee' => Colors.white,
      _ => const Color(0xFFFF9C8F),
    };
    return EnTeteEncre(
      action: Etiquette(statutTexte(r.statut), couleur: couleur, point: true),
      children: [
        Text(
          '${r.medicament.libelle}  ×${r.quantite}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          trf('Pour {p}{o}', {
            'p': tr(r.profilNom ?? 'Moi'),
            'o': r.avecOrdonnance ? tr(', avec ordonnance') : '',
          }),
          style: TextStyle(color: Colors.white.withValues(alpha: 0.75)),
        ),
      ],
    );
  }
}

class _Carte extends StatelessWidget {
  const _Carte({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
    ),
    child: child,
  );
}

class _GrosChrono extends StatelessWidget {
  const _GrosChrono(this.reste, this.legende, this.couleur);

  final Duration reste;
  final String legende;
  final Color couleur;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        compteARebours(reste),
        style: TextStyle(
          fontSize: 44,
          fontWeight: FontWeight.w700,
          color: couleur,
          letterSpacing: -1,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      Text(legende, style: const TextStyle(color: texteDoux)),
    ],
  );
}

class _RecapPharmacie extends StatelessWidget {
  const _RecapPharmacie(this.r);

  final Reservation r;

  @override
  Widget build(BuildContext context) {
    final p = r.pharmacie!;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 8, 12, 8),
        leading: const Icon(
          Icons.local_pharmacy_rounded,
          color: vertCroix,
          size: 30,
        ),
        title: Text(p.nom, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          '${p.adresse}\n${horairesTexte(p)}',
          style: const TextStyle(color: texteDoux),
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.info_outline_rounded),
        onTap: () => afficherPharmacie(context, p),
      ),
    );
  }
}

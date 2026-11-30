import 'dart:async';

import 'package:flutter/material.dart';

import '../../api.dart';
import '../../config.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/compte_a_rebours.dart';
import 'pharmacien_accueil_screen.dart';
import 'profil_officine_screen.dart';
import 'scan_screen.dart';

/// Tableau de l'officine : réservations à confirmer (15 min), à remettre (2 h), pause, logiciel.
class OfficineScreen extends StatefulWidget {
  const OfficineScreen({super.key});

  @override
  State<OfficineScreen> createState() => _OfficineScreenState();
}

class _OfficineScreenState extends State<OfficineScreen> {
  Officine? _officine;
  ReservationsOfficine? _reservations;
  Object? _erreur;
  Timer? _minuterie;
  final Set<String> _envois = {};
  List<NotificationRx> _notifications = [];
  int _nonLues = 0;
  Set<String>? _vues;

  @override
  void initState() {
    super.initState();
    _rafraichir();
    _minuterie = Timer.periodic(
      intervalleRafraichissement,
      (_) => _rafraichir(),
    );
  }

  @override
  void dispose() {
    _minuterie?.cancel();
    super.dispose();
  }

  Future<void> _rafraichir() async {
    try {
      final resultats = await Future.wait([
        api.officine(),
        api.reservationsOfficine(),
        api.notificationsOfficine(),
      ]);
      if (!mounted) return;
      _annoncer(resultats[2] as Notifications);
      setState(() {
        _officine = resultats[0] as Officine;
        _reservations = resultats[1] as ReservationsOfficine;
        _erreur = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 401) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const PharmacienAccueilScreen()),
        );
        return;
      }
      setState(() => _erreur = e);
    } catch (e) {
      if (mounted) setState(() => _erreur = e);
    }
  }

  /// « Nouvelle réservation », « Remettez les boîtes en stock » : annoncées à leur arrivée.
  /// (Tiendra lieu de notification push tant que FCM n'est pas branché.)
  void _annoncer(Notifications n) {
    final vues = _vues;
    final nouvelles = [
      for (final x in n.liste)
        if (!x.lu && !(vues?.contains(x.id) ?? false)) x,
    ];
    _vues = {for (final x in n.liste) x.id};
    _notifications = n.liste;
    _nonLues = n.nonLues;
    // Au premier chargement, la pastille suffit
    if (vues != null && nouvelles.isNotEmpty) {
      final x = nouvelles.first;
      afficherMessage(context, '${tr(x.titre)} · ${x.texte}');
    }
  }

  Future<void> _voirNotifications() async {
    final liste = _notifications;
    setState(() => _nonLues = 0);
    api.notificationsOfficineLues().ignore();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(
              tr('Notifications'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            if (liste.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(tr('Rien pour l\'instant')),
              ),
            for (final x in liste)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  tr(x.titre),
                  style: TextStyle(
                    fontWeight: x.lu ? FontWeight.w500 : FontWeight.w700,
                  ),
                ),
                subtitle: Text('${x.texte}\n${ilYa(x.creeLe)}'),
                isThreeLine: true,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _agir(
    String id,
    Future<void> Function() action,
    String message,
  ) async {
    setState(() => _envois.add(id));
    try {
      await action();
      if (mounted) afficherMessage(context, message);
      await _rafraichir();
    } catch (e) {
      if (mounted) afficherMessage(context, e.toString(), erreur: true);
    } finally {
      if (mounted) setState(() => _envois.remove(id));
    }
  }

  Future<void> _refuser(Reservation r) async {
    final motif = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Motif du refus'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              tr(
                'Le patient le voit et l\'application lui propose la pharmacie suivante.',
              ),
              style: const TextStyle(color: texteDoux),
            ),
            const SizedBox(height: 12),
            for (final m in const {
              'plus_en_rayon': 'Plus en rayon',
              'ordonnance_requise': 'Ordonnance originale requise',
              'quantite': 'Quantité trop importante',
              'autre': 'Indisponible pour le moment',
            }.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  onPressed: () => Navigator.of(ctx).pop(m.key),
                  child: Text(tr(m.value)),
                ),
              ),
          ],
        ),
      ),
    );
    if (motif != null) {
      await _agir(
        r.id,
        () => api.refuser(r.id, motif),
        tr('Réservation refusée'),
      );
    }
  }

  Future<void> _scanner() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ScanScreen()));
    _rafraichir();
  }

  @override
  Widget build(BuildContext context) {
    final o = _officine;
    final res = _reservations;
    if (o == null || res == null) {
      return Scaffold(
        body: _erreur != null
            ? Center(child: MessageErreur(_erreur!, reessayer: _rafraichir))
            : const Chargement(),
      );
    }
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _scanner,
          backgroundColor: vertCroix,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: Text(
            tr('Scanner un QR'),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                EnTeteEncre(
                  action: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: tr('Notifications'),
                        onPressed: _voirNotifications,
                        icon: Badge(
                          isLabelVisible: _nonLues > 0,
                          label: Text('$_nonLues'),
                          backgroundColor: vertNeon,
                          textColor: encre,
                          child: const Icon(
                            Icons.notifications_none_rounded,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(
                          Icons.more_vert_rounded,
                          color: Colors.white,
                        ),
                        onSelected: (v) async {
                          if (v == 'profil') {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    ProfilOfficineScreen(officine: o),
                              ),
                            );
                            _rafraichir();
                          } else {
                            _minuterie?.cancel();
                            await api.seDeconnecter(Role.pharmacien);
                            if (context.mounted) Navigator.of(context).pop();
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'profil',
                            child: Text(tr('Profil de l\'officine')),
                          ),
                          PopupMenuItem(
                            value: 'deconnexion',
                            child: Text(tr('Se déconnecter')),
                          ),
                        ],
                      ),
                    ],
                  ),
                  children: [
                    TitreEnTete(
                      o.pharmacie.nom,
                      sousTitre: o.pharmacie.adresse,
                    ),
                    const SizedBox(height: 14),
                    _BarreEtat(
                      officine: o,
                      onPause: (v) => _agir(
                        'pause',
                        () => api.pause(v),
                        v
                            ? tr('Réservations en pause')
                            : tr('Réservations rouvertes'),
                      ),
                      onSynchro: () =>
                          _agir('synchro', api.synchroniser, tr('Stock relu')),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      height: 48,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: TabBar(
                        dividerColor: Colors.transparent,
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicator: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        labelColor: encre,
                        unselectedLabelColor: Colors.white.withValues(
                          alpha: 0.8,
                        ),
                        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                        labelStyle: const TextStyle(
                          fontFamily: policeRxCare,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                        tabs: [
                          Tab(
                            text: trf('À confirmer ({n})', {
                              'n': res.aConfirmer.length,
                            }),
                          ),
                          Tab(
                            text: trf('À remettre ({n})', {
                              'n': res.aRemettre.length,
                            }),
                          ),
                          Tab(text: tr('Aujourd\'hui')),
                        ],
                      ),
                    ),
                  ],
                ),
                if (o.logiciel == null)
                  _Bandeau(
                    texte: tr(
                      'Logiciel non connecté : vos stocks ne sont pas visibles des patients.',
                    ),
                    action: tr('Connecter'),
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ProfilOfficineScreen(officine: o),
                        ),
                      );
                      _rafraichir();
                    },
                  ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _liste(
                        res.aConfirmer,
                        vide: MessageEtat(
                          icone: Icons.inbox_rounded,
                          titre: tr('Aucune réservation à confirmer'),
                          texte: tr(
                            'Les nouvelles réservations arrivent ici. Vous avez 15 min pour répondre.',
                          ),
                        ),
                        carte: (r) => _CarteAConfirmer(
                          r: r,
                          enCours: _envois.contains(r.id),
                          onConfirmer: () => _agir(
                            r.id,
                            () => api.confirmer(r.id),
                            tr('Confirmée : mettez les boîtes de côté'),
                          ),
                          onRefuser: () => _refuser(r),
                        ),
                      ),
                      _liste(
                        res.aRemettre,
                        vide: MessageEtat(
                          icone: Icons.inventory_2_outlined,
                          titre: tr('Rien à remettre'),
                          texte: tr(
                            'Les réservations confirmées attendent ici le passage du patient (2 h).',
                          ),
                        ),
                        carte: (r) =>
                            _CarteARemettre(r: r, onScanner: _scanner),
                      ),
                      _liste(
                        res.terminees,
                        vide: MessageEtat(
                          icone: Icons.history_rounded,
                          titre: tr('Rien aujourd\'hui pour l\'instant'),
                        ),
                        carte: (r) => _CarteTerminee(r: r),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _liste(
    List<Reservation> liste, {
    required Widget vide,
    required Widget Function(Reservation) carte,
  }) {
    return RefreshIndicator(
      onRefresh: _rafraichir,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        children: liste.isEmpty
            ? [vide]
            : [
                for (final r in liste)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: carte(r),
                  ),
              ],
      ),
    );
  }
}

class _BarreEtat extends StatelessWidget {
  const _BarreEtat({
    required this.officine,
    required this.onPause,
    required this.onSynchro,
  });

  final Officine officine;
  final ValueChanged<bool> onPause;
  final VoidCallback onSynchro;

  @override
  Widget build(BuildContext context) {
    final pause = officine.pharmacie.enPause;
    final blancDoux = Colors.white.withValues(alpha: 0.72);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                pause
                    ? Icons.pause_circle_filled_rounded
                    : Icons.play_circle_fill_rounded,
                color: pause ? const Color(0xFFFFC56B) : vertNeon,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pause
                          ? tr('Réservations en pause')
                          : tr('Réservations ouvertes'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      pause
                          ? tr(
                              'Les patients voient votre stock mais ne peuvent pas réserver.',
                            )
                          : tr('Pause aux heures de pointe'),
                      style: TextStyle(color: blancDoux, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Switch(
                value: pause,
                onChanged: onPause,
                activeThumbColor: const Color(0xFFFFC56B),
              ),
            ],
          ),
          Divider(color: Colors.white.withValues(alpha: 0.1)),
          Row(
            children: [
              Icon(
                Icons.sync_lock_rounded,
                color: officine.logiciel != null ? vertNeon : blancDoux,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  officine.logiciel == null
                      ? tr('Logiciel non connecté')
                      : trf('{l}, lecture seule · lu {t}', {
                          'l': officine.logiciel!,
                          't': officine.synchroLe == null
                              ? '—'
                              : ilYa(officine.synchroLe!),
                        }),
                  style: TextStyle(color: blancDoux, fontSize: 12.5),
                ),
              ),
              if (officine.logiciel != null)
                IconButton(
                  tooltip: tr('Synchroniser maintenant'),
                  onPressed: onSynchro,
                  icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bandeau extends StatelessWidget {
  const _Bandeau({
    required this.texte,
    required this.action,
    required this.onTap,
  });

  final String texte;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 6),
    decoration: BoxDecoration(
      color: ambrePartiel.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        Expanded(child: Text(texte)),
        TextButton(onPressed: onTap, child: Text(action)),
      ],
    ),
  );
}

class _Carte extends StatelessWidget {
  const _Carte({required this.child, this.bord});

  final Widget child;
  final Color? bord;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: bord == null ? null : Border.all(color: bord!, width: 1.5),
    ),
    child: child,
  );
}

/// « Glucophage 850 ×2 » : seulement les médicaments, jamais le nom du patient.
class _EnTeteMedicament extends StatelessWidget {
  const _EnTeteMedicament(this.r, {this.droite});

  final Reservation r;
  final Widget? droite;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      BoiteMedicament(r.medicament.forme),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: r.medicament.libelle,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextSpan(
                    text: '  ×${r.quantite}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: vertCroix,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Text(
                  '${r.medicament.forme} · ${r.reference ?? ''}',
                  style: const TextStyle(color: texteDoux, fontSize: 13),
                ),
                if (r.avecOrdonnance)
                  Etiquette(
                    tr('Ordonnance scannée'),
                    couleur: bleuZone,
                    icone: Icons.receipt_long_rounded,
                  ),
              ],
            ),
          ],
        ),
      ),
      ?droite,
    ],
  );
}

class _CarteAConfirmer extends StatelessWidget {
  const _CarteAConfirmer({
    required this.r,
    required this.enCours,
    required this.onConfirmer,
    required this.onRefuser,
  });

  final Reservation r;
  final bool enCours;
  final VoidCallback onConfirmer;
  final VoidCallback onRefuser;

  @override
  Widget build(BuildContext context) {
    return _Carte(
      bord: ambrePartiel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EnTeteMedicament(
            r,
            droite: CompteARebours(
              limite: r.limiteConfirmation,
              builder: (_, reste) => Column(
                children: [
                  Text(
                    compteARebours(reste),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: ambrePartiel,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    tr('pour répondre'),
                    style: const TextStyle(color: texteDoux, fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            trf('Si vous confirmez : retrait avant {h}', {
              'h': heure(DateTime.now().add(const Duration(hours: 2))),
            }),
            style: const TextStyle(fontSize: 13.5),
          ),
          const SizedBox(height: 12),
          if (enCours)
            const LinearProgressIndicator()
          else
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: FilledButton.icon(
                    onPressed: onConfirmer,
                    icon: const Icon(Icons.check_rounded),
                    label: Text(tr('Confirmer')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: briqueNon,
                      side: const BorderSide(color: briqueNon),
                    ),
                    onPressed: onRefuser,
                    child: Text(tr('Refuser')),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _CarteARemettre extends StatelessWidget {
  const _CarteARemettre({required this.r, required this.onScanner});

  final Reservation r;
  final VoidCallback onScanner;

  @override
  Widget build(BuildContext context) {
    return _Carte(
      bord: vertCroix,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EnTeteMedicament(
            r,
            droite: CompteARebours(
              limite: r.limiteRetrait!,
              builder: (_, reste) => Column(
                children: [
                  Text(
                    heure(r.limiteRetrait!),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: vertCroix,
                    ),
                  ),
                  Text(
                    trf('dans {t}', {'t': compteARebours(reste)}),
                    style: const TextStyle(color: texteDoux, fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: papier,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.inventory_2_outlined, size: 18, color: encre),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr(
                      'Boîtes mises de côté ? Retirez-les aussi de votre logiciel : RX Care ne peut pas écrire.',
                    ),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onScanner,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: Text(tr('Le patient est là : scanner son QR')),
          ),
        ],
      ),
    );
  }
}

class _CarteTerminee extends StatelessWidget {
  const _CarteTerminee({required this.r});

  final Reservation r;

  @override
  Widget build(BuildContext context) {
    final couleur = r.statut == 'retiree' ? vertCroix : texteDoux;
    return _Carte(
      child: _EnTeteMedicament(
        r,
        droite: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Etiquette(statutTexte(r.statut), couleur: couleur),
            if (r.termineLe != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  heure(r.termineLe!),
                  style: const TextStyle(color: texteDoux, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

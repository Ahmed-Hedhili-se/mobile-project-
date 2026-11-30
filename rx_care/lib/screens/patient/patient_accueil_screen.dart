import 'dart:async';

import 'package:flutter/material.dart';

import '../../api.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../session.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';
import '../../widgets/compte_a_rebours.dart';
import '../../widgets/connexion.dart';
import 'garde_screen.dart';
import 'notifications_screen.dart';
import 'ordonnance_screen.dart';
import 'profils_screen.dart';
import 'recherche_screen.dart';
import 'reservation_screen.dart';
import 'reservations_screen.dart';
import 'resultats_screen.dart';

/// Accueil du patient : pour qui on cherche, comment on cherche, ce qui est en cours.
class PatientAccueilScreen extends StatefulWidget {
  const PatientAccueilScreen({super.key});

  @override
  State<PatientAccueilScreen> createState() => _PatientAccueilScreenState();
}

class _PatientAccueilScreenState extends State<PatientAccueilScreen> {
  Timer? _minuterie;
  List<Reservation> _reservations = [];
  List<Alerte> _alertes = [];
  int _nonLues = 0;

  @override
  void initState() {
    super.initState();
    session.addListener(_sessionChangee);
    _rafraichir();
    _minuterie = Timer.periodic(
      const Duration(seconds: 8),
      (_) => _rafraichir(),
    );
  }

  @override
  void dispose() {
    session.removeListener(_sessionChangee);
    _minuterie?.cancel();
    super.dispose();
  }

  void _sessionChangee() {
    if (mounted) setState(() {});
    _rafraichir();
  }

  Future<void> _rafraichir() async {
    final connecte = session.patientConnecte;
    if (!connecte && _reservations.isNotEmpty && mounted) {
      setState(() => _reservations = []);
    }
    try {
      // Alertes et notifications marchent sans compte (jeton de l'appareil)
      final resultats = await Future.wait([
        connecte ? api.mesReservations() : Future.value(<Reservation>[]),
        api.alertes(),
        api.notifications(),
      ]);
      if (!mounted) return;
      setState(() {
        _reservations = resultats[0] as List<Reservation>;
        _alertes = resultats[1] as List<Alerte>;
        _nonLues = (resultats[2] as Notifications).nonLues;
      });
    } catch (_) {
      // Réseau indisponible : on garde le dernier état connu
    }
  }

  void _ouvrir(Widget ecran) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => ecran)).then((_) => _rafraichir());

  @override
  Widget build(BuildContext context) {
    final profil = session.profilActif;
    final enCours = _reservations.where((r) => r.active).toList();
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: RefreshIndicator(
            onRefresh: _rafraichir,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                EnTeteEncre(
                  action: _Cloche(
                    nonLues: _nonLues,
                    onTap: () => _ouvrir(const NotificationsScreen()),
                  ),
                  children: [
                    TitreEnTete(
                      tr('Pour qui cherchez-vous ?'),
                      sousTitre: profil.aUneZone
                          ? trf('Recherche autour de {z}', {'z': profil.zone})
                          : tr(
                              'Ajoutez une région à ce profil pour aller plus vite.',
                            ),
                    ),
                    const SizedBox(height: 16),
                    _ChoixProfil(onGerer: () => _ouvrir(const ProfilsScreen())),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _GrandeAction(
                        principal: true,
                        icone: Icons.document_scanner_outlined,
                        titre: tr('Scanner l\'ordonnance'),
                        texte: tr(
                          'L\'IA lit les médicaments, le dosage et la quantité. Vous vérifiez chaque ligne.',
                        ),
                        onTap: () => _ouvrir(const OrdonnanceScreen()),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _PetiteAction(
                              icone: Icons.search_rounded,
                              titre: tr('Taper ou dire le nom'),
                              onTap: () => _ouvrir(const RechercheScreen()),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _PetiteAction(
                              icone: Icons.nightlight_round,
                              titre: tr('Pharmacies de garde'),
                              onTap: () => _ouvrir(const GardeScreen()),
                            ),
                          ),
                        ],
                      ),
                      if (enCours.isNotEmpty) ...[
                        _TitreSection(
                          tr('Réservations en cours'),
                          action: tr('Historique'),
                          onAction: () => _ouvrir(const ReservationsScreen()),
                        ),
                        for (final r in enCours)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: CarteReservation(
                              reservation: r,
                              onTap: () => _ouvrir(
                                ReservationScreen(reservationId: r.id),
                              ),
                            ),
                          ),
                      ] else if (_reservations.isNotEmpty)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            onPressed: () =>
                                _ouvrir(const ReservationsScreen()),
                            icon: const Icon(Icons.history_rounded),
                            label: Text(tr('Mes réservations passées')),
                          ),
                        ),
                      if (_alertes.isNotEmpty) ...[
                        _TitreSection(tr('Médicaments suivis')),
                        Panneau(
                          lignes: [
                            for (final a in _alertes)
                              ListTile(
                                contentPadding:
                                    const EdgeInsetsDirectional.fromSTEB(
                                      14,
                                      6,
                                      6,
                                      6,
                                    ),
                                leading: BoiteMedicament(
                                  a.medicament.forme,
                                  taille: 42,
                                ),
                                title: Text(
                                  a.medicament.libelle,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  trf(
                                    'Pour {p}, {z}. Vous serez prévenu dès son retour.',
                                    {'p': tr(a.profilNom), 'z': a.zone},
                                  ),
                                  style: const TextStyle(
                                    color: texteDoux,
                                    fontSize: 13,
                                  ),
                                ),
                                trailing: IconButton(
                                  tooltip: tr('Ne plus suivre'),
                                  icon: const Icon(
                                    Icons.notifications_off_outlined,
                                  ),
                                  onPressed: () async {
                                    await api.nePlusSuivre(a.id);
                                    _rafraichir();
                                  },
                                ),
                                onTap: () => _ouvrir(
                                  ResultatsScreen(
                                    medicament: a.medicament,
                                    delegation: a.delegation,
                                    niveau: a.niveau,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 24),
                      _PiedCompte(
                        onChange: _rafraichir,
                        // DS1, étape 15 : après l'inscription, l'écran « Rechercher »
                        onInscrit: () => _ouvrir(const RechercheScreen()),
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
}

class _Cloche extends StatelessWidget {
  const _Cloche({required this.nonLues, required this.onTap});

  final int nonLues;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tr('Notifications'),
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.08),
      ),
      icon: Badge(
        isLabelVisible: nonLues > 0,
        label: Text('$nonLues'),
        backgroundColor: vertNeon,
        textColor: encre,
        child: const Icon(
          Icons.notifications_none_rounded,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Rangée de puces : « Moi », « Papa · Ariana », … et un bouton pour gérer les proches.
class _ChoixProfil extends StatelessWidget {
  const _ChoixProfil({required this.onGerer});

  final VoidCallback onGerer;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final p in session.profils)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: _PuceProfil(
                profil: p,
                choisi: p.id == session.profilActifId,
                onTap: () => session.choisirProfil(p.id),
              ),
            ),
          Material(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onGerer,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 13, 14, 13),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.group_add_outlined,
                      size: 18,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      tr('Proches'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PuceProfil extends StatelessWidget {
  const _PuceProfil({
    required this.profil,
    required this.choisi,
    required this.onTap,
  });

  final Profil profil;
  final bool choisi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: choisi ? Colors.white : Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AvatarProfil(profil, taille: 28, inverse: !choisi),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tr(profil.nom),
                    style: TextStyle(
                      color: choisi ? encre : Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (profil.delegationNom != null)
                    Text(
                      profil.delegationNom!,
                      style: TextStyle(
                        color: choisi
                            ? texteDoux
                            : Colors.white.withValues(alpha: 0.6),
                        fontSize: 11.5,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pastille ronde avec l'initiale du proche.
class AvatarProfil extends StatelessWidget {
  const AvatarProfil(
    this.profil, {
    super.key,
    this.taille = 36,
    this.inverse = false,
  });

  final Profil profil;
  final double taille;
  final bool inverse;

  static Color couleur(String relation) => switch (relation) {
    'moi' => vertCroix,
    'parent' => bleuZone,
    'enfant' => ambrePartiel,
    'conjoint' => const Color(0xFF8E44AD),
    _ => encre,
  };

  @override
  Widget build(BuildContext context) {
    final c = couleur(profil.relation);
    final nom = tr(profil.nom);
    return Container(
      width: taille,
      height: taille,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: inverse
            ? Colors.white.withValues(alpha: 0.15)
            : c.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      child: Text(
        nom.isEmpty ? '?' : nom.characters.first.toUpperCase(),
        style: TextStyle(
          color: inverse ? Colors.white : c,
          fontWeight: FontWeight.w700,
          fontSize: taille * 0.45,
        ),
      ),
    );
  }
}

class _GrandeAction extends StatelessWidget {
  const _GrandeAction({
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
    final rayon = BorderRadius.circular(22);
    return Material(
      color: vertCroix,
      borderRadius: rayon,
      child: InkWell(
        borderRadius: rayon,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(icone, color: Colors.white, size: 30),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titre,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      texte,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w300,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_rounded, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

class _PetiteAction extends StatelessWidget {
  const _PetiteAction({
    required this.icone,
    required this.titre,
    required this.onTap,
  });

  final IconData icone;
  final String titre;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rayon = BorderRadius.circular(20);
    return Material(
      color: Colors.white,
      borderRadius: rayon,
      child: InkWell(
        borderRadius: rayon,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFE3F3EA),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icone, color: vertCroix, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  titre,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TitreSection extends StatelessWidget {
  const _TitreSection(this.texte, {this.action, this.onAction});

  final String texte;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 24, 0, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              texte,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

/// Carte compacte d'une réservation, avec son compte à rebours.
class CarteReservation extends StatelessWidget {
  const CarteReservation({
    super.key,
    required this.reservation,
    required this.onTap,
  });

  final Reservation reservation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = reservation;
    final confirmee = r.statut == 'confirmee';
    final limite = confirmee ? r.limiteRetrait! : r.limiteConfirmation;
    final couleur = switch (r.statut) {
      'confirmee' => vertCroix,
      'en_attente' => ambrePartiel,
      'retiree' => encre,
      _ => briqueNon,
    };
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              BoiteMedicament(r.medicament.forme),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${r.medicament.libelle}  ×${r.quantite}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${r.pharmacie?.nom ?? ''} · ${tr(r.profilNom ?? 'Moi')}',
                      style: const TextStyle(color: texteDoux, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Etiquette(
                      statutTexte(r.statut),
                      couleur: couleur,
                      point: true,
                    ),
                  ],
                ),
              ),
              if (r.active)
                CompteARebours(
                  limite: limite,
                  builder: (_, reste) => Column(
                    children: [
                      Text(
                        compteARebours(reste),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: couleur,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        confirmee ? tr('pour retirer') : tr('pour confirmer'),
                        style: const TextStyle(
                          color: texteDoux,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PiedCompte extends StatelessWidget {
  const _PiedCompte({required this.onChange, required this.onInscrit});

  final VoidCallback onChange;
  final VoidCallback onInscrit;

  Future<void> _acces(BuildContext context, {bool inscription = false}) async {
    final acces = await demanderAccesPatient(context, inscription: inscription);
    if (acces == Acces.inscrit) onInscrit();
  }

  @override
  Widget build(BuildContext context) {
    if (!session.patientConnecte) {
      return Column(
        children: [
          Text(
            tr(
              'Pas besoin de compte pour chercher. Il en faut un seulement pour réserver.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: texteDoux, fontSize: 13),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => _acces(context),
                child: Text(tr('Se connecter')),
              ),
              TextButton(
                onPressed: () => _acces(context, inscription: true),
                child: Text(tr('S\'inscrire')),
              ),
            ],
          ),
        ],
      );
    }
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Icon(Icons.verified_user_outlined, size: 16, color: texteDoux),
        const SizedBox(width: 6),
        Text(
          trf('Connecté : {t}', {
            't':
                '${session.prenomPatient ?? ''} · ${session.telephonePatient ?? ''}',
          }),
          style: const TextStyle(color: texteDoux, fontSize: 13),
        ),
        TextButton(
          onPressed: () async {
            await api.seDeconnecter(Role.patient);
            onChange();
          },
          child: Text(tr('Se déconnecter')),
        ),
      ],
    );
  }
}

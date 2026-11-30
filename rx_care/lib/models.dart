/// Objets renvoyés par l'API RX Care.
library;

typedef Json = Map<String, dynamic>;

DateTime _date(Object? v) => DateTime.parse(v as String).toLocal();
DateTime? _dateOuNull(Object? v) => v == null ? null : _date(v);
double _reel(Object? v) => (v as num?)?.toDouble() ?? 0;

class Medicament {
  const Medicament({
    required this.id,
    required this.nom,
    required this.dosage,
    required this.forme,
    this.marques = const [],
  });

  final String id;
  final String nom;
  final String dosage;
  final String forme;
  final List<String> marques;

  String get libelle => '$nom $dosage';

  factory Medicament.fromJson(Json j) => Medicament(
    id: j['id'] as String,
    nom: j['nom'] as String,
    dosage: j['dosage'] as String? ?? '',
    forme: j['forme'] as String? ?? '',
    marques: [for (final m in (j['marques'] as List? ?? const [])) m as String],
  );
}

class Delegation {
  const Delegation(this.code, this.nom);

  final String code;
  final String nom;

  factory Delegation.fromJson(Json j) =>
      Delegation(j['code'] as String, j['nom'] as String);
}

class Gouvernorat {
  const Gouvernorat(this.code, this.nom, this.delegations);

  final String code;
  final String nom;
  final List<Delegation> delegations;

  factory Gouvernorat.fromJson(Json j) => Gouvernorat(
    j['code'] as String,
    j['nom'] as String,
    [for (final d in j['delegations'] as List) Delegation.fromJson(d as Json)],
  );
}

/// Officine, avec son niveau de stock quand elle vient d'une recherche.
class Pharmacie {
  const Pharmacie({
    required this.id,
    required this.nom,
    required this.adresse,
    required this.telephone,
    required this.delegation,
    required this.delegationNom,
    required this.lat,
    required this.lng,
    required this.texteHoraires,
    this.ouverture = '08:00',
    this.fermeture = '20:00',
    required this.deGarde,
    required this.ouverte,
    required this.enPause,
    this.distanceKm,
    this.niveauStock,
    this.stockMajLe,
  });

  final String id;
  final String nom;
  final String adresse;
  final String telephone;
  final String delegation;
  final String delegationNom;
  final double lat;
  final double lng;
  final String texteHoraires;
  final String ouverture;
  final String fermeture;
  final bool deGarde;
  final bool ouverte;
  final bool enPause;
  final double? distanceKm;

  /// disponible, peu, rupture ou inconnu
  final String? niveauStock;
  final DateTime? stockMajLe;

  bool get aDuStock => niveauStock == 'disponible' || niveauStock == 'peu';
  bool get reservable => aDuStock && ouverte && !enPause;

  factory Pharmacie.fromJson(Json j) => Pharmacie(
    id: j['id'] as String,
    nom: j['nom'] as String,
    adresse: j['adresse'] as String? ?? '',
    telephone: j['telephone'] as String? ?? '',
    delegation: j['delegation'] as String? ?? '',
    delegationNom: j['delegation_nom'] as String? ?? '',
    lat: _reel(j['lat']),
    lng: _reel(j['lng']),
    texteHoraires: j['texte_horaires'] as String? ?? '',
    ouverture: (j['horaires'] as Json?)?['ouverture'] as String? ?? '08:00',
    fermeture: (j['horaires'] as Json?)?['fermeture'] as String? ?? '20:00',
    deGarde: j['de_garde'] as bool? ?? false,
    ouverte: j['ouverte'] as bool? ?? true,
    enPause: j['en_pause'] as bool? ?? false,
    distanceKm: (j['distance_km'] as num?)?.toDouble(),
    niveauStock: j['niveau_stock'] as String?,
    stockMajLe: _dateOuNull(j['stock_maj_le']),
  );
}

class ZoneRecherche {
  const ZoneRecherche({
    required this.delegation,
    this.delegationNom = '',
    this.centreLat = 0,
    this.centreLng = 0,
    required this.niveau,
    required this.niveauMax,
    required this.zone,
    this.zoneSuivante,
  });

  final String delegation;
  final String delegationNom;
  final double centreLat;
  final double centreLng;
  final int niveau;
  final int niveauMax;
  final String zone;
  final String? zoneSuivante;

  bool get peutElargir => niveau < niveauMax;

  factory ZoneRecherche.fromJson(Json j) => ZoneRecherche(
    delegation: j['delegation'] as String,
    delegationNom: j['delegation_nom'] as String? ?? '',
    centreLat: _reel((j['centre'] as Json?)?['lat']),
    centreLng: _reel((j['centre'] as Json?)?['lng']),
    niveau: j['niveau'] as int,
    niveauMax: j['niveau_max'] as int,
    zone: j['zone'] as String,
    zoneSuivante: j['zone_suivante'] as String?,
  );
}

class Recherche {
  const Recherche(this.medicament, this.zone, this.enStock, this.pharmacies);

  final Medicament medicament;
  final ZoneRecherche zone;
  final int enStock;
  final List<Pharmacie> pharmacies;

  factory Recherche.fromJson(Json j) => Recherche(
    Medicament.fromJson(j['medicament'] as Json),
    ZoneRecherche.fromJson(j),
    j['en_stock'] as int? ?? 0,
    [for (final p in j['pharmacies'] as List) Pharmacie.fromJson(p as Json)],
  );
}

/// Un médicament d'une recherche à plusieurs, avec les officines qui l'ont.
class StockMedicament {
  const StockMedicament(this.medicament, this.pharmacies);

  final Medicament medicament;
  final List<Pharmacie> pharmacies;

  bool get rupture => pharmacies.isEmpty;

  factory StockMedicament.fromJson(Json j) => StockMedicament(
    Medicament.fromJson(j['medicament'] as Json),
    [for (final p in j['pharmacies'] as List) Pharmacie.fromJson(p as Json)],
  );
}

enum CasRecherche { complet, partiel, rupture }

/// Recherche des médicaments d'une ordonnance (trois cas du diagramme DS3).
class RechercheMultiple {
  const RechercheMultiple(
    this.zone,
    this.cas,
    this.officinesCompletes,
    this.medicaments,
  );

  final ZoneRecherche zone;
  final CasRecherche cas;
  final List<Pharmacie> officinesCompletes;
  final List<StockMedicament> medicaments;

  List<Medicament> get manquants => [
    for (final m in medicaments)
      if (m.rupture) m.medicament,
  ];

  factory RechercheMultiple.fromJson(Json j) => RechercheMultiple(
    ZoneRecherche.fromJson(j),
    CasRecherche.values.byName(j['cas'] as String),
    [
      for (final p in j['officines_completes'] as List)
        Pharmacie.fromJson(p as Json),
    ],
    [
      for (final m in j['medicaments'] as List)
        StockMedicament.fromJson(m as Json),
    ],
  );
}

class Garde {
  const Garde(this.zone, this.pharmacies);

  final ZoneRecherche zone;
  final List<Pharmacie> pharmacies;

  factory Garde.fromJson(Json j) => Garde(ZoneRecherche.fromJson(j), [
    for (final p in j['pharmacies'] as List) Pharmacie.fromJson(p as Json),
  ]);
}

/// Ligne d'ordonnance lue par l'IA, à confirmer ou corriger par le patient.
class LigneLue {
  LigneLue({
    required this.texteLu,
    required this.medicament,
    required this.quantite,
    required this.confiance,
    required this.aVerifier,
    this.autres = const [],
  });

  final String texteLu;
  Medicament medicament;
  int quantite;
  final double confiance;
  bool aVerifier;
  final List<Medicament> autres;

  factory LigneLue.fromJson(Json j) => LigneLue(
    texteLu: j['texte_lu'] as String? ?? '',
    medicament: Medicament.fromJson(j['medicament'] as Json),
    quantite: j['quantite'] as int? ?? 1,
    confiance: _reel(j['confiance']),
    aVerifier: j['a_verifier'] as bool? ?? false,
    autres: [
      for (final m in (j['autres_possibilites'] as List? ?? const []))
        Medicament.fromJson(m as Json),
    ],
  );
}

class LigneOrdonnance {
  const LigneOrdonnance(this.medicament, this.quantite);

  final Medicament medicament;
  final int quantite;
}

class Ordonnance {
  const Ordonnance(this.id, this.lignes);

  final String id;
  final List<LigneOrdonnance> lignes;

  int? quantitePour(String medicamentId) {
    for (final l in lignes) {
      if (l.medicament.id == medicamentId) return l.quantite;
    }
    return null;
  }

  factory Ordonnance.fromJson(Json j) => Ordonnance(j['id'] as String, [
    for (final l in j['lignes'] as List)
      LigneOrdonnance(
        Medicament.fromJson((l as Json)['medicament'] as Json),
        l['quantite'] as int,
      ),
  ]);
}

/// Réservation vue par le patient (avec le QR) ou par l'officine (sans le patient).
class Reservation {
  const Reservation({
    required this.id,
    required this.statut,
    required this.medicament,
    required this.quantite,
    required this.avecOrdonnance,
    required this.creeLe,
    required this.limiteConfirmation,
    this.limiteRetrait,
    this.termineLe,
    this.motif,
    this.code,
    this.qr,
    this.profilId,
    this.profilNom,
    this.pharmacie,
    this.delegation,
    this.niveau = 1,
    this.reference,
    this.sansReponse = false,
  });

  final String id;

  /// en_attente, confirmee, retiree, refusee, annulee, expiree
  final String statut;
  final Medicament medicament;
  final int quantite;
  final bool avecOrdonnance;
  final DateTime creeLe;
  final DateTime limiteConfirmation;
  final DateTime? limiteRetrait;
  final DateTime? termineLe;
  final String? motif;
  final String? code;
  final String? qr;
  final String? profilId;
  final String? profilNom;
  final Pharmacie? pharmacie;
  final String? delegation;
  final int niveau;
  final String? reference;

  bool get active => statut == 'en_attente' || statut == 'confirmee';

  /// Annulée par le serveur : la pharmacie n'a pas répondu en 15 min.
  final bool sansReponse;

  /// La pharmacie n'a pas servi : on propose la suivante.
  bool get echec => statut == 'refusee' || sansReponse;

  factory Reservation.fromJson(Json j) => Reservation(
    id: j['id'] as String,
    statut: j['statut'] as String,
    medicament: Medicament.fromJson(j['medicament'] as Json),
    quantite: j['quantite'] as int,
    avecOrdonnance: j['avec_ordonnance'] as bool? ?? false,
    creeLe: _date(j['cree_le']),
    limiteConfirmation: _date(j['limite_confirmation']),
    limiteRetrait: _dateOuNull(j['limite_retrait']),
    termineLe: _dateOuNull(j['termine_le']),
    motif: j['motif'] as String?,
    code: j['code'] as String?,
    qr: j['qr'] as String?,
    profilId: j['profil_id'] as String?,
    profilNom: j['profil_nom'] as String?,
    pharmacie: j['pharmacie'] == null
        ? null
        : Pharmacie.fromJson(j['pharmacie'] as Json),
    delegation: j['delegation'] as String?,
    niveau: j['niveau'] as int? ?? 1,
    reference: j['reference'] as String?,
    sansReponse: j['sans_reponse'] as bool? ?? false,
  );
}

class Alerte {
  const Alerte({
    required this.id,
    required this.medicament,
    required this.delegation,
    required this.niveau,
    required this.zone,
    required this.profilId,
    required this.profilNom,
  });

  final String id;
  final Medicament medicament;
  final String delegation;
  final int niveau;
  final String zone;
  final String profilId;
  final String profilNom;

  factory Alerte.fromJson(Json j) => Alerte(
    id: j['id'] as String,
    medicament: Medicament.fromJson(j['medicament'] as Json),
    delegation: j['delegation'] as String,
    niveau: j['niveau'] as int,
    zone: j['zone'] as String,
    profilId: j['profil_id'] as String,
    profilNom: j['profil_nom'] as String,
  );
}

class NotificationRx {
  const NotificationRx({
    required this.id,
    required this.type,
    required this.titre,
    required this.texte,
    required this.lien,
    required this.lu,
    required this.creeLe,
  });

  final String id;
  final String type;
  final String titre;
  final String texte;
  final Json lien;
  final bool lu;
  final DateTime creeLe;

  factory NotificationRx.fromJson(Json j) => NotificationRx(
    id: j['id'] as String,
    type: j['type'] as String,
    titre: j['titre'] as String,
    texte: j['texte'] as String,
    lien: (j['lien'] as Json?) ?? const {},
    lu: j['lu'] as bool? ?? false,
    creeLe: _date(j['cree_le']),
  );
}

class Notifications {
  const Notifications(this.nonLues, this.liste);

  final int nonLues;
  final List<NotificationRx> liste;

  factory Notifications.fromJson(Json j) =>
      Notifications(j['non_lues'] as int, [
        for (final n in j['notifications'] as List)
          NotificationRx.fromJson(n as Json),
      ]);
}

/// L'officine du pharmacien connecté.
class Officine {
  const Officine({
    required this.pharmacienNom,
    required this.numeroOrdre,
    required this.email,
    required this.pharmacie,
    required this.logiciel,
    required this.synchroLe,
    required this.gardes,
    this.medicamentsLus,
  });

  final String pharmacienNom;
  final String numeroOrdre;
  final String email;
  final Pharmacie pharmacie;
  final String? logiciel;
  final DateTime? synchroLe;
  final List<String> gardes;
  final int? medicamentsLus;

  factory Officine.fromJson(Json j) {
    final ph = j['pharmacien'] as Json;
    return Officine(
      pharmacienNom: ph['nom'] as String,
      numeroOrdre: ph['numero_ordre'] as String,
      email: ph['email'] as String,
      pharmacie: Pharmacie.fromJson(j['pharmacie'] as Json),
      logiciel: (j['logiciel'] as Json?)?['nom'] as String?,
      synchroLe: _dateOuNull(j['synchro_le']),
      gardes: [for (final g in (j['gardes'] as List? ?? const [])) g as String],
      medicamentsLus: j['medicaments_lus'] as int?,
    );
  }
}

class ReservationsOfficine {
  const ReservationsOfficine(this.aConfirmer, this.aRemettre, this.terminees);

  final List<Reservation> aConfirmer;
  final List<Reservation> aRemettre;
  final List<Reservation> terminees;

  factory ReservationsOfficine.fromJson(Json j) {
    List<Reservation> liste(String cle) => [
      for (final r in j[cle] as List) Reservation.fromJson(r as Json),
    ];
    return ReservationsOfficine(
      liste('a_confirmer'),
      liste('a_remettre'),
      liste('terminees'),
    );
  }
}

class InfoOrdre {
  const InfoOrdre(this.numeroOrdre, this.titulaire, this.pharmacie);

  final String numeroOrdre;
  final String titulaire;
  final Pharmacie pharmacie;

  factory InfoOrdre.fromJson(Json j) => InfoOrdre(
    j['numero_ordre'] as String,
    j['titulaire'] as String,
    Pharmacie.fromJson(j['pharmacie'] as Json),
  );
}

/// Objets renvoyés par l'API RX Care.
library;

typedef Json = Map<String, dynamic>;

class Medicament {
  const Medicament({
    required this.id,
    required this.nom,
    required this.dosage,
    required this.forme,
  });

  factory Medicament.fromJson(Json j) => Medicament(
    id: j['id'] as String,
    nom: j['nom'] as String,
    dosage: j['dosage'] as String,
    forme: j['forme'] as String,
  );

  final String id;
  final String nom;
  final String dosage;
  final String forme;

  String get libelle => dosage.isEmpty ? nom : '$nom $dosage';
}

class Delegation {
  const Delegation({required this.code, required this.nom});

  factory Delegation.fromJson(Json j) =>
      Delegation(code: j['code'] as String, nom: j['nom'] as String);

  final String code;
  final String nom;
}

class Gouvernorat {
  const Gouvernorat({
    required this.code,
    required this.nom,
    required this.delegations,
  });

  factory Gouvernorat.fromJson(Json j) => Gouvernorat(
    code: j['code'] as String,
    nom: j['nom'] as String,
    delegations: (j['delegations'] as List)
        .map((d) => Delegation.fromJson(d as Json))
        .toList(),
  );

  final String code;
  final String nom;
  final List<Delegation> delegations;
}

class Pharmacie {
  const Pharmacie({
    required this.id,
    required this.nom,
    required this.adresse,
    required this.delegation,
    required this.delegationNom,
  });

  factory Pharmacie.fromJson(Json j) => Pharmacie(
    id: j['id'] as String,
    nom: j['nom'] as String,
    adresse: j['adresse'] as String,
    delegation: j['delegation'] as String,
    delegationNom: j['delegation_nom'] as String,
  );

  final String id;
  final String nom;
  final String adresse;
  final String delegation;
  final String delegationNom;
}

/// Une ligne du tableau en direct : une pharmacie qui a confirmé le médicament.
class Disponibilite {
  const Disponibilite({
    required this.pharmacieId,
    required this.pharmacieNom,
    required this.adresse,
    required this.statut,
    required this.confirmeLe,
    required this.distanceKm,
  });

  factory Disponibilite.fromJson(Json j) => Disponibilite(
    pharmacieId: j['pharmacie_id'] as String,
    pharmacieNom: j['pharmacie_nom'] as String,
    adresse: j['adresse'] as String,
    statut: j['statut'] as String,
    confirmeLe: DateTime.parse(j['confirme_le'] as String),
    distanceKm: (j['distance_km'] as num).toDouble(),
  );

  final String pharmacieId;
  final String pharmacieNom;
  final String adresse;

  /// `disponible` ou `partiel`
  final String statut;
  final DateTime confirmeLe;
  final double distanceKm;
}

class Demande {
  const Demande({
    required this.id,
    required this.medicament,
    required this.niveau,
    required this.niveauMax,
    required this.zone,
    required this.zoneSuivante,
    required this.pharmaciesContactees,
    required this.reponsesTotal,
    required this.disponibilites,
  });

  factory Demande.fromJson(Json j) => Demande(
    id: j['id'] as String,
    medicament: Medicament.fromJson(j['medicament'] as Json),
    niveau: j['niveau'] as int,
    niveauMax: j['niveau_max'] as int,
    zone: j['zone'] as String,
    zoneSuivante: j['zone_suivante'] as String?,
    pharmaciesContactees: j['pharmacies_contactees'] as int,
    reponsesTotal: (j['reponses'] as Json)['total'] as int,
    disponibilites: (j['disponibilites'] as List)
        .map((d) => Disponibilite.fromJson(d as Json))
        .toList(),
  );

  final String id;
  final Medicament medicament;
  final int niveau;
  final int niveauMax;
  final String zone;
  final String? zoneSuivante;
  final int pharmaciesContactees;
  final int reponsesTotal;
  final List<Disponibilite> disponibilites;

  bool get peutElargir => niveau < niveauMax;
}

/// Ce que voit le pharmacien : un médicament demandé dans sa zone.
class DemandeRecue {
  const DemandeRecue({
    required this.medicament,
    required this.nbDemandes,
    required this.derniereDemande,
    required this.delegations,
  });

  factory DemandeRecue.fromJson(Json j) => DemandeRecue(
    medicament: Medicament.fromJson(j['medicament'] as Json),
    nbDemandes: j['nb_demandes'] as int,
    derniereDemande: DateTime.parse(j['derniere_demande'] as String),
    delegations: (j['delegations'] as List).cast<String>(),
  );

  final Medicament medicament;
  final int nbDemandes;
  final DateTime derniereDemande;
  final List<String> delegations;
}

/// Une disponibilité publiée par la pharmacie connectée.
class MaDisponibilite {
  const MaDisponibilite({
    required this.medicament,
    required this.statut,
    required this.confirmeLe,
    required this.expireLe,
  });

  factory MaDisponibilite.fromJson(Json j) => MaDisponibilite(
    medicament: Medicament.fromJson(j['medicament'] as Json),
    statut: j['statut'] as String,
    confirmeLe: DateTime.parse(j['confirme_le'] as String),
    expireLe: DateTime.parse(j['expire_le'] as String),
  );

  final Medicament medicament;
  final String statut;
  final DateTime confirmeLe;
  final DateTime expireLe;
}

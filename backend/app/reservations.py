"""Ordonnances confirmées et réservations.

Cycle de vie : en_attente → confirmee (QR + 2 h) → cloturee
               en_attente → refusee | expiree (15 min sans réponse) | annulee
               confirmee  → expiree (2 h) | annulee

Règles anti-erreur et anti-accaparement :
- quantité réservable ≤ quantité de l'ordonnance scannée (1 boîte sans ordonnance) ;
- une seule réservation active par médicament et par patient (profil) ;
- 15 min pour confirmer, 2 h pour récupérer, puis libération automatique ;
- jamais plus que le stock affiché (stock lu − réservations actives).
"""
import secrets
from datetime import timedelta

from bson import ObjectId
from fastapi import HTTPException
from pymongo.database import Database

from . import horloge, logiciel_officine
from .alertes import notifier
from .stock import (
    STATUTS_ACTIFS,
    est_ouverte,
    medicament_public,
    pharmacie_publique,
    stock_affiche,
    synchroniser,
    synchroniser_pharmacie,
)

DELAI_CONFIRMATION = timedelta(minutes=15)
DELAI_RETRAIT = timedelta(hours=2)
DUREE_ORDONNANCE = timedelta(days=30)
QUANTITE_MAX_LIGNE = 6
SANS_ORDONNANCE_MAX = 1
ALPHABET_CODE = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # sans 0/O ni 1/I

MOTIFS_REFUS = {
    "plus_en_rayon": "Plus en rayon",
    "ordonnance_requise": "Ordonnance originale requise",
    "quantite": "Quantité trop importante",
    "autre": "Indisponible pour le moment",
}


# ------------------------------------------------------------------ ordonnances


def enregistrer_ordonnance(db: Database, lignes: list[dict]) -> dict:
    """Ordonnance confirmée ligne par ligne par le patient. Seule la liste des médicaments est gardée."""
    propres: dict[str, int] = {}
    for ligne in lignes:
        if db.medicaments.find_one({"_id": ligne["medicament_id"]}) is None:
            raise HTTPException(422, f"Médicament inconnu : {ligne['medicament_id']}")
        q = max(1, min(QUANTITE_MAX_LIGNE, int(ligne["quantite"])))
        propres[ligne["medicament_id"]] = max(q, propres.get(ligne["medicament_id"], 0))
    if not propres:
        raise HTTPException(422, "L'ordonnance ne contient aucun médicament")
    now = horloge.maintenant()
    doc = {
        "lignes": [{"medicament_id": k, "quantite": v} for k, v in propres.items()],
        "cree_le": now,
        "expire_le": now + DUREE_ORDONNANCE,
    }
    doc["_id"] = db.ordonnances.insert_one(doc).inserted_id
    return ordonnance_publique(db, doc)


def ordonnance_publique(db: Database, o: dict) -> dict:
    lignes = []
    for ligne in o["lignes"]:
        m = db.medicaments.find_one({"_id": ligne["medicament_id"]})
        lignes.append({"medicament": medicament_public(m), "quantite": ligne["quantite"]})
    return {"id": str(o["_id"]), "lignes": lignes, "cree_le": o["cree_le"].isoformat()}


def trouver_ordonnance(db: Database, ordonnance_id: str) -> dict:
    o = db.ordonnances.find_one({"_id": ObjectId(ordonnance_id)}) if ObjectId.is_valid(ordonnance_id) else None
    if o is None:
        raise HTTPException(404, "Ordonnance introuvable ou expirée")
    return o


# ------------------------------------------------------------------ cycle de vie


def mettre_a_jour_statuts(db: Database) -> None:
    """Expire les réservations dont le délai est dépassé et prévient le patient."""
    now = horloge.maintenant()
    for r in list(db.reservations.find({"statut": "en_attente", "limite_confirmation": {"$lt": now}})):
        db.reservations.update_one(
            {"_id": r["_id"], "statut": "en_attente"},
            {"$set": {"statut": "expiree", "motif": "Sans réponse de la pharmacie en 15 min", "termine_le": now}},
        )
        _notifier_patient(db, r, "sans_reponse")
    for r in list(db.reservations.find({"statut": "confirmee", "limite_retrait": {"$lt": now}})):
        db.reservations.update_one(
            {"_id": r["_id"], "statut": "confirmee"},
            {"$set": {"statut": "expiree", "motif": "Non récupérée dans les 2 h", "termine_le": now}},
        )
        _notifier_patient(db, r, "expiree")


def _notifier_patient(db: Database, r: dict, evenement: str) -> None:
    m = db.medicaments.find_one({"_id": r["medicament_id"]})
    p = db.pharmacies.find_one({"_id": r["pharmacie_id"]})
    nom = f"{m['nom']} {m['dosage']}"
    textes = {
        "confirmee": ("Réservation confirmée", f"{p['nom']} a mis {nom} de côté. Retrait dans les 2 h avec votre QR code."),
        "refusee": ("Réservation refusée", f"{p['nom']} ne peut pas servir {nom} : {r.get('motif', '')}. Essayez la pharmacie suivante."),
        "sans_reponse": ("Pas de réponse en 15 min", f"{p['nom']} n'a pas confirmé {nom}. Essayez la pharmacie suivante."),
        "expiree": ("Réservation expirée", f"Les 2 h pour retirer {nom} chez {p['nom']} sont passées."),
    }
    titre, texte = textes[evenement]
    notifier(db, r["utilisateur_id"], f"reservation_{evenement}", titre, texte, reservation_id=str(r["_id"]))


def _nouveau_code(db: Database) -> str:
    while True:
        code = "".join(secrets.choice(ALPHABET_CODE) for _ in range(6))
        if db.reservations.find_one({"code": code}) is None:
            return code


def reserver(db: Database, utilisateur: dict, donnees: dict) -> dict:
    mettre_a_jour_statuts(db)
    synchroniser(db)
    p = db.pharmacies.find_one({"_id": donnees["pharmacie_id"]})
    m = db.medicaments.find_one({"_id": donnees["medicament_id"]})
    if p is None or m is None:
        raise HTTPException(404, "Pharmacie ou médicament inconnu")
    if p.get("en_pause"):
        raise HTTPException(409, "Cette pharmacie a mis les réservations en pause. Essayez une autre officine.")
    if not est_ouverte(p):
        raise HTTPException(409, "Cette pharmacie est fermée. Choisissez une pharmacie ouverte ou de garde.")

    quantite = int(donnees["quantite"])
    if quantite < 1:
        raise HTTPException(422, "Quantité invalide")

    # Plafond : quantité de l'ordonnance (déjà réservée ou retirée comprise)
    plafond = SANS_ORDONNANCE_MAX
    ordonnance_id = donnees.get("ordonnance_id")
    if ordonnance_id:
        o = trouver_ordonnance(db, ordonnance_id)
        ligne = next((lg for lg in o["lignes"] if lg["medicament_id"] == m["_id"]), None)
        if ligne is None:
            raise HTTPException(422, "Ce médicament n'est pas sur l'ordonnance scannée")
        deja = sum(
            r["quantite"]
            for r in db.reservations.find(
                {"ordonnance_id": o["_id"], "medicament_id": m["_id"], "statut": {"$in": [*STATUTS_ACTIFS, "cloturee"]}}
            )
        )
        plafond = ligne["quantite"] - deja
        if plafond <= 0:
            raise HTTPException(409, "Toute la quantité de l'ordonnance est déjà réservée ou retirée")
    if quantite > plafond:
        raise HTTPException(
            422,
            f"Au plus {plafond} boîte{'s' if plafond > 1 else ''} "
            + ("selon l'ordonnance" if ordonnance_id else "sans ordonnance scannée"),
        )

    # Une réservation active par médicament et par patient
    if db.reservations.find_one(
        {
            "utilisateur_id": utilisateur["_id"],
            "profil_id": donnees["profil_id"],
            "medicament_id": m["_id"],
            "statut": {"$in": STATUTS_ACTIFS},
        }
    ):
        raise HTTPException(409, "Une réservation est déjà en cours pour ce médicament et ce profil")

    disponible, _ = stock_affiche(db, p["_id"], m["_id"])
    if disponible < quantite:
        raise HTTPException(409, "Plus assez de stock dans cette pharmacie")

    now = horloge.maintenant()
    doc = {
        "code": _nouveau_code(db),
        "utilisateur_id": utilisateur["_id"],
        "profil_id": donnees["profil_id"],
        "profil_nom": donnees.get("profil_nom", "Moi")[:40],
        "pharmacie_id": p["_id"],
        "medicament_id": m["_id"],
        "quantite": quantite,
        "ordonnance_id": ObjectId(ordonnance_id) if ordonnance_id else None,
        "delegation": donnees.get("delegation") or p["delegation"],
        "niveau": int(donnees.get("niveau") or 1),
        "statut": "en_attente",
        "cree_le": now,
        "limite_confirmation": now + DELAI_CONFIRMATION,
    }
    doc["_id"] = db.reservations.insert_one(doc).inserted_id
    return reservation_publique(db, doc, pour="patient")


def reservation_publique(db: Database, r: dict, pour: str) -> dict:
    m = db.medicaments.find_one({"_id": r["medicament_id"]})
    p = db.pharmacies.find_one({"_id": r["pharmacie_id"]})
    out = {
        "id": str(r["_id"]),
        "statut": r["statut"],
        "medicament": medicament_public(m),
        "quantite": r["quantite"],
        "avec_ordonnance": r.get("ordonnance_id") is not None,
        "cree_le": r["cree_le"].isoformat(),
        "limite_confirmation": r["limite_confirmation"].isoformat(),
        "limite_retrait": r["limite_retrait"].isoformat() if r.get("limite_retrait") else None,
        "termine_le": r["termine_le"].isoformat() if r.get("termine_le") else None,
        "motif": r.get("motif"),
    }
    if pour == "patient":
        out.update(
            {
                "code": r["code"],
                "qr": f"RXCARE:{r['code']}",
                "profil_id": r["profil_id"],
                "profil_nom": r["profil_nom"],
                "pharmacie": pharmacie_publique(p),
                "delegation": r.get("delegation"),
                "niveau": r.get("niveau", 1),
            }
        )
    else:
        # Côté pharmacien : pas de nom ni de téléphone du patient, seulement le médicament
        out["reference"] = r["code"][:2] + "••••"
    return out


def trouver_reservation(db: Database, reservation_id: str) -> dict:
    r = db.reservations.find_one({"_id": ObjectId(reservation_id)}) if ObjectId.is_valid(reservation_id) else None
    if r is None:
        raise HTTPException(404, "Réservation introuvable")
    return r


def reservation_du_patient(db: Database, utilisateur: dict, reservation_id: str) -> dict:
    mettre_a_jour_statuts(db)
    r = trouver_reservation(db, reservation_id)
    if r["utilisateur_id"] != utilisateur["_id"]:
        raise HTTPException(404, "Réservation introuvable")
    return r


def mes_reservations(db: Database, utilisateur: dict) -> list[dict]:
    mettre_a_jour_statuts(db)
    docs = db.reservations.find({"utilisateur_id": utilisateur["_id"]}).sort("cree_le", -1).limit(40)
    return [reservation_publique(db, r, pour="patient") for r in docs]


def annuler(db: Database, utilisateur: dict, reservation_id: str) -> dict:
    r = reservation_du_patient(db, utilisateur, reservation_id)
    if r["statut"] not in STATUTS_ACTIFS:
        raise HTTPException(409, "Cette réservation n'est plus active")
    db.reservations.update_one(
        {"_id": r["_id"]},
        {"$set": {"statut": "annulee", "motif": "Annulée par le patient", "termine_le": horloge.maintenant()}},
    )
    return reservation_publique(db, trouver_reservation(db, reservation_id), pour="patient")


def recupere_par_patient(db: Database, utilisateur: dict, reservation_id: str) -> dict:
    r = reservation_du_patient(db, utilisateur, reservation_id)
    if r["statut"] != "confirmee":
        raise HTTPException(409, "Seule une réservation confirmée peut être marquée récupérée")
    _cloturer(db, r, "J'ai récupéré (déclaré par le patient)")
    return reservation_publique(db, trouver_reservation(db, reservation_id), pour="patient")


def _cloturer(db: Database, r: dict, motif: str) -> None:
    db.reservations.update_one(
        {"_id": r["_id"]},
        {"$set": {"statut": "cloturee", "motif": motif, "termine_le": horloge.maintenant()}},
    )
    # Démo : on imite le pharmacien qui retire les boîtes de son logiciel, puis on relit le stock.
    logiciel_officine.enregistrer_vente(db, r["pharmacie_id"], r["medicament_id"], r["quantite"])
    synchroniser_pharmacie(db, db.pharmacies.find_one({"_id": r["pharmacie_id"]}))


# ------------------------------------------------------------------ côté pharmacien


def reservations_officine(db: Database, pharmacien: dict) -> dict:
    mettre_a_jour_statuts(db)
    pid = pharmacien["pharmacie_id"]
    def liste(filtre, tri):
        return [reservation_publique(db, r, pour="pharmacien") for r in db.reservations.find({"pharmacie_id": pid, **filtre}).sort(*tri).limit(50)]
    debut_jour = horloge.maintenant_tunis().replace(hour=0, minute=0, second=0, microsecond=0)
    return {
        "a_confirmer": liste({"statut": "en_attente"}, ("limite_confirmation", 1)),
        "a_remettre": liste({"statut": "confirmee"}, ("limite_retrait", 1)),
        "terminees": liste(
            {"statut": {"$nin": STATUTS_ACTIFS}, "cree_le": {"$gte": debut_jour}}, ("termine_le", -1)
        ),
    }


def _reservation_officine(db: Database, pharmacien: dict, reservation_id: str) -> dict:
    mettre_a_jour_statuts(db)
    r = trouver_reservation(db, reservation_id)
    if r["pharmacie_id"] != pharmacien["pharmacie_id"]:
        raise HTTPException(404, "Réservation introuvable")
    return r


def confirmer(db: Database, pharmacien: dict, reservation_id: str) -> dict:
    r = _reservation_officine(db, pharmacien, reservation_id)
    if r["statut"] != "en_attente":
        raise HTTPException(409, "Trop tard : la réservation n'est plus en attente")
    now = horloge.maintenant()
    db.reservations.update_one(
        {"_id": r["_id"]},
        {"$set": {"statut": "confirmee", "confirmee_le": now, "limite_retrait": now + DELAI_RETRAIT}},
    )
    _notifier_patient(db, r, "confirmee")
    return reservation_publique(db, trouver_reservation(db, reservation_id), pour="pharmacien")


def refuser(db: Database, pharmacien: dict, reservation_id: str, motif: str) -> dict:
    r = _reservation_officine(db, pharmacien, reservation_id)
    if r["statut"] != "en_attente":
        raise HTTPException(409, "Trop tard : la réservation n'est plus en attente")
    texte = MOTIFS_REFUS.get(motif, MOTIFS_REFUS["autre"])
    db.reservations.update_one(
        {"_id": r["_id"]},
        {"$set": {"statut": "refusee", "motif": texte, "termine_le": horloge.maintenant()}},
    )
    r["motif"] = texte
    _notifier_patient(db, r, "refusee")
    return reservation_publique(db, trouver_reservation(db, reservation_id), pour="pharmacien")


def lire_qr(db: Database, pharmacien: dict, contenu: str) -> dict:
    """Le pharmacien scanne le QR (ou tape le code) : on retrouve la réservation de son officine."""
    mettre_a_jour_statuts(db)
    code = contenu.strip().upper().removeprefix("RXCARE:")
    r = db.reservations.find_one({"code": code})
    if r is None or r["pharmacie_id"] != pharmacien["pharmacie_id"]:
        raise HTTPException(404, "Aucune réservation de votre officine avec ce code")
    if r["statut"] == "en_attente":
        raise HTTPException(409, "Réservation pas encore confirmée : confirmez-la d'abord")
    if r["statut"] != "confirmee":
        raise HTTPException(409, f"Réservation déjà terminée ({r['statut']})")
    return reservation_publique(db, r, pour="pharmacien") | {"code": r["code"]}


def remettre(db: Database, pharmacien: dict, reservation_id: str) -> dict:
    r = _reservation_officine(db, pharmacien, reservation_id)
    if r["statut"] != "confirmee":
        raise HTTPException(409, "Seule une réservation confirmée peut être remise")
    _cloturer(db, r, "Remis au patient (QR scanné)")
    return reservation_publique(db, trouver_reservation(db, reservation_id), pour="pharmacien")

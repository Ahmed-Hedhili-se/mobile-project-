"""Alerte « de retour en stock » et notifications dans l'application.

Les notifications push (FCM) viendront plus tard : pour le MVP, l'application interroge
/api/notifications toutes les quelques secondes.
"""
from datetime import timedelta

from bson import ObjectId
from fastapi import HTTPException
from pymongo.database import Database

from . import horloge
from .stock import niveau, quantites_reservees
from .zones import filtre_zone, libelle_zone

DUREE_NOTIFICATION = timedelta(days=30)


def notifier(db: Database, utilisateur_id: ObjectId, type_: str, titre: str, texte: str, **lien) -> None:
    now = horloge.maintenant()
    db.notifications.insert_one(
        {
            "utilisateur_id": utilisateur_id,
            "type": type_,
            "titre": titre,
            "texte": texte,
            "lien": lien,
            "lu": False,
            "cree_le": now,
            "expire_le": now + DUREE_NOTIFICATION,
        }
    )


def notifications(db: Database, utilisateur: dict) -> dict:
    docs = list(db.notifications.find({"utilisateur_id": utilisateur["_id"]}).sort("cree_le", -1).limit(50))
    return {
        "non_lues": sum(1 for n in docs if not n["lu"]),
        "notifications": [
            {
                "id": str(n["_id"]),
                "type": n["type"],
                "titre": n["titre"],
                "texte": n["texte"],
                "lien": n.get("lien", {}),
                "lu": n["lu"],
                "cree_le": n["cree_le"].isoformat(),
            }
            for n in docs
        ],
    }


def marquer_lues(db: Database, utilisateur: dict) -> None:
    db.notifications.update_many({"utilisateur_id": utilisateur["_id"], "lu": False}, {"$set": {"lu": True}})


# ------------------------------------------------------------------ alertes


def creer_alerte(db: Database, utilisateur: dict, medicament_id: str, delegation: str, niveau_zone: int,
                 profil_id: str, profil_nom: str) -> dict:
    if db.medicaments.find_one({"_id": medicament_id}) is None:
        raise HTTPException(404, "Médicament inconnu")
    existante = db.alertes.find_one(
        {"utilisateur_id": utilisateur["_id"], "medicament_id": medicament_id, "profil_id": profil_id, "active": True}
    )
    if existante:
        db.alertes.update_one(
            {"_id": existante["_id"]}, {"$set": {"delegation": delegation, "niveau": niveau_zone}}
        )
        return alerte_publique(db, db.alertes.find_one({"_id": existante["_id"]}))
    doc = {
        "utilisateur_id": utilisateur["_id"],
        "medicament_id": medicament_id,
        "delegation": delegation,
        "niveau": niveau_zone,
        "profil_id": profil_id,
        "profil_nom": profil_nom,
        "active": True,
        "cree_le": horloge.maintenant(),
    }
    doc["_id"] = db.alertes.insert_one(doc).inserted_id
    return alerte_publique(db, doc)


def alerte_publique(db: Database, a: dict) -> dict:
    m = db.medicaments.find_one({"_id": a["medicament_id"]})
    return {
        "id": str(a["_id"]),
        "medicament": {"id": m["_id"], "nom": m["nom"], "dosage": m["dosage"], "forme": m["forme"]},
        "delegation": a["delegation"],
        "niveau": a["niveau"],
        "zone": libelle_zone(a["delegation"], a["niveau"]),
        "profil_id": a["profil_id"],
        "profil_nom": a["profil_nom"],
        "active": a["active"],
        "cree_le": a["cree_le"].isoformat(),
    }


def alertes(db: Database, utilisateur: dict) -> list[dict]:
    return [
        alerte_publique(db, a)
        for a in db.alertes.find({"utilisateur_id": utilisateur["_id"], "active": True}).sort("cree_le", -1)
    ]


def supprimer_alerte(db: Database, utilisateur: dict, alerte_id: str) -> None:
    if not ObjectId.is_valid(alerte_id):
        raise HTTPException(404, "Alerte introuvable")
    r = db.alertes.update_one(
        {"_id": ObjectId(alerte_id), "utilisateur_id": utilisateur["_id"]}, {"$set": {"active": False}}
    )
    if r.matched_count == 0:
        raise HTTPException(404, "Alerte introuvable")


def verifier_alertes(db: Database) -> None:
    """Après chaque synchronisation : prévenir dès qu'une officine de la zone a de nouveau le médicament."""
    for a in list(db.alertes.find({"active": True})):
        zone = filtre_zone(a["delegation"], a["niveau"])
        ids = [p["_id"] for p in db.pharmacies.find({**zone, "en_pause": {"$ne": True}}, {"_id": 1})]
        reserve = quantites_reservees(db, a["medicament_id"], ids)
        trouve = None
        for s in db.stocks.find({"medicament_id": a["medicament_id"], "pharmacie_id": {"$in": ids}}):
            if niveau(s["quantite"] - reserve.get(s["pharmacie_id"], 0)) != "rupture":
                trouve = s
                break
        if trouve is None:
            continue
        m = db.medicaments.find_one({"_id": a["medicament_id"]})
        p = db.pharmacies.find_one({"_id": trouve["pharmacie_id"]})
        db.alertes.update_one({"_id": a["_id"]}, {"$set": {"active": False, "declenchee_le": horloge.maintenant()}})
        notifier(
            db,
            a["utilisateur_id"],
            "retour_en_stock",
            f"{m['nom']} {m['dosage']} est de retour",
            f"{p['nom']} ({p['adresse']}) l'a en stock. Réservez-le avant qu'il reparte.",
            medicament_id=m["_id"],
            delegation=a["delegation"],
            niveau=a["niveau"],
            profil_id=a["profil_id"],
        )

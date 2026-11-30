"""Alerte « de retour en stock » (classe « Alerte ») et notifications.

DS3 : on peut suivre un médicament sans compte ; l'alerte est alors rattachée au jeton de
l'appareil. Les notifications push (FCM) ne sont pas encore branchées : l'application
interroge /api/notifications (patient) et /api/pharmacien/notifications toutes les quelques secondes.
"""
from datetime import timedelta

from bson import ObjectId
from fastapi import HTTPException
from pymongo.database import Database

from . import horloge
from .stock import OFFICINE_ACTIVE, niveau, quantites_en_attente
from .zones import DELEGATIONS, filtre_zone, libelle_zone

DUREE_NOTIFICATION = timedelta(days=30)


def notifier(
    db: Database,
    type_: str,
    titre: str,
    texte: str,
    *,
    utilisateur_id: ObjectId | None = None,
    jeton_appareil: str | None = None,
    pharmacien_id: str | None = None,
    **lien,
) -> None:
    now = horloge.maintenant()
    db.notifications.insert_one(
        {
            "utilisateur_id": utilisateur_id,
            "jeton_appareil": jeton_appareil,
            "pharmacien_id": pharmacien_id,
            "type": type_,
            "titre": titre,
            "texte": texte,
            "lien": lien,
            "lu": False,
            "cree_le": now,
            "expire_le": now + DUREE_NOTIFICATION,
        }
    )


def notifier_officine(db: Database, pharmacie_id: str, type_: str, titre: str, texte: str, **lien) -> None:
    for ph in db.pharmaciens.find({"pharmacie_id": pharmacie_id}, {"_id": 1}):
        notifier(db, type_, titre, texte, pharmacien_id=ph["_id"], **lien)


def proprietaire(utilisateur: dict | None, jeton_appareil: str | None) -> dict:
    """Filtre MongoDB : ce qui appartient au compte connecté ou à cet appareil."""
    choix = []
    if utilisateur is not None:
        choix.append({"utilisateur_id": utilisateur["_id"]})
    if jeton_appareil:
        choix.append({"jeton_appareil": jeton_appareil})
    if not choix:
        raise HTTPException(401, "Connexion requise")
    return {"$or": choix}


def notifications(db: Database, filtre: dict) -> dict:
    docs = list(db.notifications.find(filtre).sort("cree_le", -1).limit(50))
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


def marquer_lues(db: Database, filtre: dict) -> None:
    db.notifications.update_many({**filtre, "lu": False}, {"$set": {"lu": True}})


# ------------------------------------------------------------------ alertes


def creer_alerte(db: Database, utilisateur: dict | None, jeton_appareil: str | None, donnees: dict) -> dict:
    """DS3, étapes 19 à 21."""
    proprio = proprietaire(utilisateur, jeton_appareil)
    if db.medicaments.find_one({"_id": donnees["medicament_id"]}) is None:
        raise HTTPException(404, "Médicament inconnu")
    zone = {"delegation": donnees["delegation"], "niveau": donnees["niveau"]}
    centre = DELEGATIONS[donnees["delegation"]]
    gps = donnees.get("latitude") is not None and donnees.get("longitude") is not None
    position = {
        "latitude": donnees["latitude"] if gps else centre["lat"],
        "longitude": donnees["longitude"] if gps else centre["lng"],
    }
    existante = db.alertes.find_one(
        {**proprio, "medicament_id": donnees["medicament_id"], "profil_id": donnees["profil_id"], "active": True}
    )
    if existante:
        db.alertes.update_one({"_id": existante["_id"]}, {"$set": {**zone, **position}})
        return alerte_publique(db, db.alertes.find_one({"_id": existante["_id"]}))
    doc = {
        "utilisateur_id": utilisateur["_id"] if utilisateur else None,
        "jeton_appareil": jeton_appareil,
        "medicament_id": donnees["medicament_id"],
        **zone,
        **position,
        "profil_id": donnees["profil_id"],
        "profil_nom": donnees["profil_nom"],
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


def alertes(db: Database, filtre: dict) -> list[dict]:
    return [alerte_publique(db, a) for a in db.alertes.find({**filtre, "active": True}).sort("cree_le", -1)]


def supprimer_alerte(db: Database, filtre: dict, alerte_id: str) -> None:
    if not ObjectId.is_valid(alerte_id):
        raise HTTPException(404, "Alerte introuvable")
    r = db.alertes.update_one({**filtre, "_id": ObjectId(alerte_id)}, {"$set": {"active": False}})
    if r.matched_count == 0:
        raise HTTPException(404, "Alerte introuvable")


def verifier_alertes(db: Database) -> None:
    """Après chaque synchronisation : prévenir dès qu'une officine de la zone a de nouveau le médicament."""
    for a in list(db.alertes.find({"active": True})):
        zone = filtre_zone(a["delegation"], a["niveau"])
        ids = [p["_id"] for p in db.pharmacies.find({**zone, **OFFICINE_ACTIVE, "en_pause": {"$ne": True}}, {"_id": 1})]
        reserve = quantites_en_attente(db, a["medicament_id"], ids)
        trouve = None
        for s in db.stocks.find({"medicament_id": a["medicament_id"], "pharmacie_id": {"$in": ids}}):
            if niveau(s["quantite_lue"] - reserve.get(s["pharmacie_id"], 0)) != "rupture":
                trouve = s
                break
        if trouve is None:
            continue
        # Mise à jour atomique : l'horloge et une requête ne doivent pas prévenir deux fois
        pris = db.alertes.update_one(
            {"_id": a["_id"], "active": True}, {"$set": {"active": False, "declenchee_le": horloge.maintenant()}}
        )
        if not pris.modified_count:
            continue
        m = db.medicaments.find_one({"_id": a["medicament_id"]})
        p = db.pharmacies.find_one({"_id": trouve["pharmacie_id"]})
        notifier(
            db,
            "retour_en_stock",
            f"{m['nom']} {m['dosage']} est de retour",
            f"{p['nom']} ({p['adresse']}) l'a en stock. Réservez-le avant qu'il reparte.",
            utilisateur_id=a.get("utilisateur_id"),
            jeton_appareil=a.get("jeton_appareil"),
            medicament_id=m["_id"],
            delegation=a["delegation"],
            niveau=a["niveau"],
            profil_id=a["profil_id"],
        )

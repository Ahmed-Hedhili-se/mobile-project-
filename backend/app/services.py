"""Logique métier : tableau des disponibilités, détail d'une demande, boîte de réception du pharmacien."""
from datetime import timedelta

from bson import ObjectId
from fastapi import HTTPException
from pymongo.database import Database

from .db import DUREE_VALIDITE_HEURES, maintenant
from .zones import DELEGATIONS, NIVEAU_MAX, dans_zone, filtre_zone, libelle_zone


def iso(dt) -> str:
    return dt.isoformat()


def medicament_public(m: dict) -> dict:
    return {"id": m["_id"], "nom": m["nom"], "dosage": m["dosage"], "forme": m["forme"]}


def pharmacie_publique(p: dict) -> dict:
    lng, lat = p["location"]["coordinates"]
    return {
        "id": p["_id"],
        "nom": p["nom"],
        "adresse": p["adresse"],
        "delegation": p["delegation"],
        "delegation_nom": DELEGATIONS[p["delegation"]]["nom"],
        "gouvernorat": p["gouvernorat"],
        "lat": lat,
        "lng": lng,
    }


def trouver_medicament(db: Database, medicament_id: str) -> dict:
    m = db.medicaments.find_one({"_id": medicament_id})
    if m is None:
        raise HTTPException(404, "Médicament inconnu")
    return m


def trouver_pharmacie(db: Database, pharmacie_id: str) -> dict:
    p = db.pharmacies.find_one({"_id": pharmacie_id})
    if p is None:
        raise HTTPException(404, "Pharmacie inconnue")
    return p


def verifier_delegation(delegation: str) -> dict:
    if delegation not in DELEGATIONS:
        raise HTTPException(422, "Délégation inconnue")
    return DELEGATIONS[delegation]


def trouver_demande(db: Database, demande_id: str) -> dict:
    if not ObjectId.is_valid(demande_id):
        raise HTTPException(404, "Demande introuvable")
    d = db.demandes.find_one({"_id": ObjectId(demande_id), "expire_le": {"$gt": maintenant()}})
    if d is None:
        raise HTTPException(404, "Demande introuvable ou expirée")
    return d


def tableau_disponibilites(db: Database, medicament_id: str, delegation: str, niveau: int) -> list[dict]:
    """Pharmacies de la zone qui ont confirmé le médicament, de la plus proche à la plus lointaine."""
    centre = DELEGATIONS[delegation]
    requete = {"medicament_id": medicament_id, "expire_le": {"$gt": maintenant()}, **filtre_zone(delegation, niveau)}
    pipeline = [
        {
            "$geoNear": {
                "near": {"type": "Point", "coordinates": [centre["lng"], centre["lat"]]},
                "distanceField": "distance_m",
                "spherical": True,
                "query": requete,
            }
        },
        {"$limit": 50},
    ]
    resultats = []
    for d in db.disponibilites.aggregate(pipeline):
        lng, lat = d["location"]["coordinates"]
        resultats.append(
            {
                "pharmacie_id": d["pharmacie_id"],
                "pharmacie_nom": d["pharmacie_nom"],
                "adresse": d["adresse"],
                "delegation_nom": DELEGATIONS[d["delegation"]]["nom"],
                "statut": d["statut"],
                "confirme_le": iso(d["confirme_le"]),
                "distance_km": round(d["distance_m"] / 1000, 1),
                "lat": lat,
                "lng": lng,
            }
        )
    return resultats


def detail_demande(db: Database, demande: dict) -> dict:
    delegation, niveau = demande["delegation"], demande["niveau"]
    reponses = demande.get("reponses", [])
    return {
        "id": str(demande["_id"]),
        "medicament": demande["medicament"],
        "delegation": {"code": delegation, "nom": DELEGATIONS[delegation]["nom"]},
        "niveau": niveau,
        "niveau_max": NIVEAU_MAX,
        "zone": libelle_zone(delegation, niveau),
        "zone_suivante": libelle_zone(delegation, niveau + 1) if niveau < NIVEAU_MAX else None,
        "cree_le": iso(demande["cree_le"]),
        "pharmacies_contactees": db.pharmacies.count_documents(filtre_zone(delegation, niveau)),
        "reponses": {
            "total": len(reponses),
            "disponible": sum(r["statut"] == "disponible" for r in reponses),
            "partiel": sum(r["statut"] == "partiel" for r in reponses),
            "non": sum(r["statut"] == "non" for r in reponses),
        },
        "disponibilites": tableau_disponibilites(db, demande["medicament_id"], delegation, niveau),
    }


def creer_demande(db: Database, medicament_id: str, delegation: str) -> dict:
    m = trouver_medicament(db, medicament_id)
    d = verifier_delegation(delegation)
    now = maintenant()
    demande = {
        "medicament_id": medicament_id,
        "medicament": medicament_public(m),
        "delegation": delegation,
        "gouvernorat": d["gouvernorat"],
        "niveau": 1,
        "cree_le": now,
        "maj_le": now,
        "expire_le": now + timedelta(hours=DUREE_VALIDITE_HEURES),
        "reponses": [],
    }
    demande["_id"] = db.demandes.insert_one(demande).inserted_id
    return demande


def elargir_demande(db: Database, demande: dict) -> dict:
    if demande["niveau"] >= NIVEAU_MAX:
        raise HTTPException(409, "La recherche couvre déjà toute la Tunisie")
    now = maintenant()
    db.demandes.update_one({"_id": demande["_id"]}, {"$inc": {"niveau": 1}, "$set": {"maj_le": now}})
    demande["niveau"] += 1
    demande["maj_le"] = now
    return demande


def demandes_en_attente(db: Database, pharmacie: dict) -> list[dict]:
    """Demandes de la zone auxquelles la pharmacie n'a pas encore répondu, regroupées par médicament."""
    now = maintenant()
    deja_publies = set(
        db.disponibilites.distinct("medicament_id", {"pharmacie_id": pharmacie["_id"], "expire_le": {"$gt": now}})
    )
    curseur = (
        db.demandes.find({"expire_le": {"$gt": now}, "reponses.pharmacie_id": {"$ne": pharmacie["_id"]}})
        .sort("maj_le", -1)
        .limit(500)
    )
    groupes: dict[str, dict] = {}
    for dem in curseur:
        if dem["medicament_id"] in deja_publies:
            continue
        if not dans_zone(pharmacie["delegation"], pharmacie["gouvernorat"], dem["delegation"], dem["niveau"]):
            continue
        g = groupes.setdefault(
            dem["medicament_id"],
            {
                "medicament": dem["medicament"],
                "nb_demandes": 0,
                "derniere_demande": iso(dem["maj_le"]),
                "delegations": [],
            },
        )
        g["nb_demandes"] += 1
        nom_delegation = DELEGATIONS[dem["delegation"]]["nom"]
        if nom_delegation not in g["delegations"]:
            g["delegations"].append(nom_delegation)
    return list(groupes.values())


def publier_disponibilite(db: Database, pharmacie: dict, medicament_id: str, statut: str) -> dict:
    now = maintenant()
    doc = {
        "pharmacie_id": pharmacie["_id"],
        "medicament_id": medicament_id,
        "pharmacie_nom": pharmacie["nom"],
        "adresse": pharmacie["adresse"],
        "delegation": pharmacie["delegation"],
        "gouvernorat": pharmacie["gouvernorat"],
        "location": pharmacie["location"],
        "statut": statut,
        "confirme_le": now,
        "expire_le": now + timedelta(hours=DUREE_VALIDITE_HEURES),
    }
    db.disponibilites.update_one(
        {"pharmacie_id": pharmacie["_id"], "medicament_id": medicament_id}, {"$set": doc}, upsert=True
    )
    return doc


def repondre(db: Database, pharmacie: dict, medicament_id: str, statut: str) -> int:
    """Enregistre la réponse de la pharmacie sur toutes les demandes ouvertes de sa zone pour ce médicament.

    Disponible / partiel : la pharmacie apparaît sur le tableau des patients pendant 48 h.
    Non : elle en est retirée.
    """
    trouver_medicament(db, medicament_id)
    now = maintenant()
    concernees = [
        dem["_id"]
        for dem in db.demandes.find({"medicament_id": medicament_id, "expire_le": {"$gt": now}})
        if dans_zone(pharmacie["delegation"], pharmacie["gouvernorat"], dem["delegation"], dem["niveau"])
    ]
    if concernees:
        db.demandes.update_many({"_id": {"$in": concernees}}, {"$pull": {"reponses": {"pharmacie_id": pharmacie["_id"]}}})
        db.demandes.update_many(
            {"_id": {"$in": concernees}},
            {"$push": {"reponses": {"pharmacie_id": pharmacie["_id"], "statut": statut, "repondu_le": now}}},
        )
    if statut == "non":
        db.disponibilites.delete_one({"pharmacie_id": pharmacie["_id"], "medicament_id": medicament_id})
    else:
        publier_disponibilite(db, pharmacie, medicament_id, statut)
    return len(concernees)


def disponibilites_pharmacie(db: Database, pharmacie_id: str) -> list[dict]:
    now = maintenant()
    noms = {m["_id"]: medicament_public(m) for m in db.medicaments.find()}
    return [
        {
            "medicament": noms.get(d["medicament_id"], {"id": d["medicament_id"], "nom": d["medicament_id"], "dosage": "", "forme": ""}),
            "statut": d["statut"],
            "confirme_le": iso(d["confirme_le"]),
            "expire_le": iso(d["expire_le"]),
        }
        for d in db.disponibilites.find({"pharmacie_id": pharmacie_id, "expire_le": {"$gt": now}}).sort("confirme_le", -1)
    ]

"""Recherche : catalogue, pharmacies d'une zone avec leur niveau de stock, pharmacies de garde."""
import re

from fastapi import HTTPException
from pymongo.database import Database

from . import horloge
from .seed_data import normaliser
from .stock import (
    OFFICINE_ACTIVE,
    de_garde,
    medicament_public,
    niveau,
    pharmacie_publique,
    quantites_en_attente,
    synchroniser,
)
from .zones import DELEGATIONS, NIVEAU_MAX, filtre_zone, libelle_zone

ORDRE_NIVEAU = {"disponible": 0, "peu": 1, "rupture": 2}


def chercher_medicaments(db: Database, q: str, limite: int = 30) -> list[dict]:
    termes = normaliser(q).split()
    filtre = {"$and": [{"recherche": {"$regex": re.escape(t)}} for t in termes]} if termes else {}
    return [medicament_public(m) for m in db.medicaments.find(filtre).sort("nom").limit(limite)]


def trouver_medicament(db: Database, medicament_id: str) -> dict:
    m = db.medicaments.find_one({"_id": medicament_id})
    if m is None:
        raise HTTPException(404, "Médicament inconnu")
    return m


def verifier_zone(delegation: str, niveau_zone: int) -> None:
    if delegation not in DELEGATIONS:
        raise HTTPException(422, "Délégation inconnue")
    if not 1 <= niveau_zone <= NIVEAU_MAX:
        raise HTTPException(422, f"Niveau de zone entre 1 et {NIVEAU_MAX}")


def _pharmacies_proches(db: Database, delegation: str, niveau_zone: int, extra: dict | None = None):
    d = DELEGATIONS[delegation]
    filtre = {**filtre_zone(delegation, niveau_zone), **OFFICINE_ACTIVE, **(extra or {})}
    return list(
        db.pharmacies.aggregate(
            [
                {
                    "$geoNear": {
                        "near": {"type": "Point", "coordinates": [d["lng"], d["lat"]]},
                        "distanceField": "distance_m",
                        "query": filtre,
                        "spherical": True,
                    }
                }
            ]
        )
    )


def zone_info(delegation: str, niveau_zone: int) -> dict:
    d = DELEGATIONS[delegation]
    return {
        "delegation": delegation,
        "delegation_nom": d["nom"],
        "centre": {"lat": d["lat"], "lng": d["lng"]},
        "niveau": niveau_zone,
        "niveau_max": NIVEAU_MAX,
        "zone": libelle_zone(delegation, niveau_zone),
        "zone_suivante": libelle_zone(delegation, niveau_zone + 1) if niveau_zone < NIVEAU_MAX else None,
    }


def rechercher(
    db: Database,
    medicament_id: str,
    delegation: str,
    niveau_zone: int = 1,
    garde_seulement: bool = False,
    exclure: str | None = None,
) -> dict:
    """Pharmacies de la zone triées : en stock d'abord, puis par distance."""
    verifier_zone(delegation, niveau_zone)
    m = trouver_medicament(db, medicament_id)
    synchroniser(db)
    pharmacies = _pharmacies_proches(db, delegation, niveau_zone)
    ids = [p["_id"] for p in pharmacies]
    stocks = {
        s["pharmacie_id"]: s
        for s in db.stocks.find({"medicament_id": medicament_id, "pharmacie_id": {"$in": ids}})
    }
    reserve = quantites_en_attente(db, medicament_id, ids)
    aujourd_hui = horloge.maintenant_tunis().date()

    resultats = []
    for p in pharmacies:
        if p["_id"] == exclure:
            continue
        if garde_seulement and not de_garde(p, aujourd_hui):
            continue
        s = stocks.get(p["_id"])
        quantite = max(0, (s["quantite_lue"] if s else 0) - reserve.get(p["_id"], 0))
        resultats.append(
            {
                **pharmacie_publique(p),
                "distance_km": round(p["distance_m"] / 1000, 1),
                "niveau_stock": niveau(quantite) if s else "inconnu",
                "stock_maj_le": s["mis_a_jour_le"].isoformat() if s else None,
            }
        )
    resultats.sort(key=lambda r: (ORDRE_NIVEAU.get(r["niveau_stock"], 3), r["distance_km"]))
    en_stock = sum(1 for r in resultats if r["niveau_stock"] in ("disponible", "peu"))
    return {
        "medicament": medicament_public(m),
        **zone_info(delegation, niveau_zone),
        "en_stock": en_stock,
        "pharmacies": resultats,
    }


def rechercher_plusieurs(db: Database, medicament_ids: list[str], delegation: str, niveau_zone: int = 1) -> dict:
    """DS3 : plusieurs médicaments (ordonnance). Trois cas pour l'application :
    des officines ont tout ; les médicaments sont trouvés en partie ; rupture dans la zone.
    """
    ids = list(dict.fromkeys(medicament_ids))
    if not 1 <= len(ids) <= 15:
        raise HTTPException(422, "Entre 1 et 15 médicaments par recherche")
    resultats = [rechercher(db, mid, delegation, niveau_zone) for mid in ids]

    # Officines qui ont tous les médicaments : le niveau affiché est le plus faible
    en_stock = [
        {p["id"]: p for p in r["pharmacies"] if p["niveau_stock"] in ("disponible", "peu")} for r in resultats
    ]
    communes = set(en_stock[0]).intersection(*en_stock[1:])
    completes = []
    for pid in communes:
        versions = [stock[pid] for stock in en_stock]
        pire = max(versions, key=lambda p: ORDRE_NIVEAU[p["niveau_stock"]])
        completes.append({**pire, "stock_maj_le": min(p["stock_maj_le"] for p in versions)})
    completes.sort(key=lambda p: p["distance_km"])

    trouves = sum(1 for r in resultats if r["en_stock"])
    if completes:
        cas = "complet"
    elif trouves:
        cas = "partiel"
    else:
        cas = "rupture"
    return {
        **zone_info(delegation, niveau_zone),
        "cas": cas,
        "officines_completes": completes,
        "medicaments": [
            {
                "medicament": r["medicament"],
                "en_stock": r["en_stock"],
                "rupture": r["en_stock"] == 0,
                "pharmacies": [p for p in r["pharmacies"] if p["niveau_stock"] in ("disponible", "peu")],
            }
            for r in resultats
        ],
    }


def pharmacies_de_garde(db: Database, delegation: str, niveau_zone: int = 2) -> dict:
    verifier_zone(delegation, niveau_zone)
    aujourd_hui = horloge.maintenant_tunis().date()
    pharmacies = [
        {**pharmacie_publique(p), "distance_km": round(p["distance_m"] / 1000, 1)}
        for p in _pharmacies_proches(db, delegation, niveau_zone)
        if de_garde(p, aujourd_hui)
    ]
    return {**zone_info(delegation, niveau_zone), "pharmacies": pharmacies}


def alternatives(db: Database, reservation: dict, limite: int = 3) -> list[dict]:
    """Pharmacies suivantes pour une réservation refusée ou sans réponse."""
    for n in range(reservation.get("niveau", 1), NIVEAU_MAX + 1):
        r = rechercher(db, reservation["medicament_id"], reservation["delegation"], n, exclure=reservation["pharmacie_id"])
        possibles = [
            p
            for p in r["pharmacies"]
            if p["niveau_stock"] in ("disponible", "peu") and p["ouverte"] and not p["en_pause"]
        ]
        if possibles:
            return possibles[:limite]
    return []


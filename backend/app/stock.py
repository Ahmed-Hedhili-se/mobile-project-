"""Stock affiché par RX Care.

Règle anti-erreur : stock affiché = stock lu par l'API du logiciel − réservations en attente ou confirmées.
On n'affiche jamais une quantité, seulement un niveau : Disponible (≥ 3), Peu de stock (1–2), Rupture (0).
"""
from datetime import date, datetime, timedelta

from pymongo import UpdateOne
from pymongo.database import Database

from . import horloge, logiciel_officine
from .zones import DELEGATIONS

SYNCHRO_MINUTES = 5
STATUTS_ACTIFS = ["en_attente", "confirmee"]


def niveau(quantite: int) -> str:
    if quantite >= 3:
        return "disponible"
    if quantite >= 1:
        return "peu"
    return "rupture"


# ------------------------------------------------------------------ synchronisation


def synchroniser_pharmacie(db: Database, pharmacie: dict) -> datetime:
    """Lit le logiciel d'une officine (lecture seule) et met à jour la copie RX Care."""
    now = horloge.maintenant()
    medicaments = [m["_id"] for m in db.medicaments.find({}, {"_id": 1})]
    lu = logiciel_officine.lire_stock(db, pharmacie["_id"], medicaments)
    db.stocks.bulk_write(
        [
            UpdateOne(
                {"pharmacie_id": pharmacie["_id"], "medicament_id": med},
                {
                    "$set": {
                        "quantite": q,
                        "synchro_le": now,
                        "delegation": pharmacie["delegation"],
                        "gouvernorat": pharmacie["gouvernorat"],
                    }
                },
                upsert=True,
            )
            for med, q in lu.items()
        ]
    )
    db.pharmacies.update_one({"_id": pharmacie["_id"]}, {"$set": {"synchro_le": now}})
    return now


def synchroniser(db: Database, forcer: bool = False) -> None:
    """Synchronise toutes les officines connectées si la dernière lecture date de plus de 5 min."""
    now = horloge.maintenant()
    meta = db.meta.find_one({"_id": "synchro"})
    if not forcer and meta and now - meta["le"] < timedelta(minutes=SYNCHRO_MINUTES):
        return
    db.meta.update_one({"_id": "synchro"}, {"$set": {"le": now}}, upsert=True)
    for p in db.pharmacies.find({"logiciel": {"$ne": None}}):
        synchroniser_pharmacie(db, p)
    # Import local pour éviter un import circulaire
    from .alertes import verifier_alertes

    verifier_alertes(db)


def quantites_reservees(db: Database, medicament_id: str, pharmacies: list[str] | None = None) -> dict[str, int]:
    filtre: dict = {"medicament_id": medicament_id, "statut": {"$in": STATUTS_ACTIFS}}
    if pharmacies is not None:
        filtre["pharmacie_id"] = {"$in": pharmacies}
    reserve: dict[str, int] = {}
    for r in db.reservations.find(filtre, {"pharmacie_id": 1, "quantite": 1}):
        reserve[r["pharmacie_id"]] = reserve.get(r["pharmacie_id"], 0) + r["quantite"]
    return reserve


def stock_affiche(db: Database, pharmacie_id: str, medicament_id: str) -> tuple[int, datetime | None]:
    s = db.stocks.find_one({"pharmacie_id": pharmacie_id, "medicament_id": medicament_id})
    if s is None:
        return 0, None
    reserve = quantites_reservees(db, medicament_id, [pharmacie_id]).get(pharmacie_id, 0)
    return max(0, s["quantite"] - reserve), s["synchro_le"]


# ------------------------------------------------------------------ horaires et gardes


def de_garde(pharmacie: dict, jour: date) -> bool:
    """Garde par roulement : chaque jour, une officine par délégation (ou les dates saisies par l'officine)."""
    if pharmacie.get("gardes"):
        return jour.isoformat() in pharmacie["gardes"]
    nb = 3 if pharmacie["gouvernorat"] == "ariana" else 2
    return jour.toordinal() % nb == pharmacie.get("rang", 0)


def _minutes(hhmm: str) -> int:
    h, m = hhmm.split(":")
    return int(h) * 60 + int(m)


def est_ouverte(pharmacie: dict, instant: datetime | None = None) -> bool:
    t = (instant or horloge.maintenant()).astimezone(horloge.TUNIS)
    if de_garde(pharmacie, t.date()):
        return True  # garde : ouverte jour et nuit
    if t.weekday() == 6:  # dimanche
        return False
    h = pharmacie.get("horaires") or {"ouverture": "08:00", "fermeture": "20:00"}
    m = t.hour * 60 + t.minute
    return _minutes(h["ouverture"]) <= m < _minutes(h["fermeture"])


def texte_horaires(pharmacie: dict) -> str:
    aujourd_hui = horloge.maintenant_tunis().date()
    if de_garde(pharmacie, aujourd_hui):
        return "De garde aujourd'hui, jour et nuit"
    h = pharmacie.get("horaires") or {"ouverture": "08:00", "fermeture": "20:00"}
    return f"{h['ouverture']} – {h['fermeture']}, du lundi au samedi"


# ------------------------------------------------------------------ représentation


def pharmacie_publique(p: dict) -> dict:
    lng, lat = p["location"]["coordinates"]
    aujourd_hui = horloge.maintenant_tunis().date()
    return {
        "id": p["_id"],
        "nom": p["nom"],
        "adresse": p["adresse"],
        "telephone": p.get("telephone", ""),
        "delegation": p["delegation"],
        "delegation_nom": DELEGATIONS[p["delegation"]]["nom"],
        "gouvernorat": p["gouvernorat"],
        "lat": lat,
        "lng": lng,
        "horaires": p.get("horaires"),
        "texte_horaires": texte_horaires(p),
        "de_garde": de_garde(p, aujourd_hui),
        "ouverte": est_ouverte(p),
        "en_pause": bool(p.get("en_pause")),
    }


def medicament_public(m: dict) -> dict:
    return {
        "id": m["_id"],
        "nom": m["nom"],
        "dosage": m["dosage"],
        "forme": m["forme"],
        "marques": m.get("marques", []),
    }

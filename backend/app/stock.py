"""Stock affiché par RX Care (classe « Stock »).

DS7 : stock affiché = quantité lue par l'API du logiciel − réservations EN_ATTENTE.
Une réservation confirmée n'est plus déduite : en confirmant, le pharmacien retire les boîtes
de son logiciel, la quantité lue les exclut donc déjà.
On n'affiche jamais une quantité, seulement un niveau : Disponible (≥ 3), Peu de stock (1–2), Rupture (0).
"""
import logging
from datetime import date, datetime, timedelta

from pymongo import UpdateOne
from pymongo.database import Database

from . import horloge, logiciel_officine
from .zones import DELEGATIONS

SYNCHRO_MINUTES = 5
STATUTS_ACTIFS = ["en_attente", "confirmee"]
# Filtre des officines visibles des patients
OFFICINE_ACTIVE = {"etat": "active"}
journal = logging.getLogger("rxcare")


def niveau(quantite: int) -> str:
    if quantite >= 3:
        return "disponible"
    if quantite >= 1:
        return "peu"
    return "rupture"


# ------------------------------------------------------------------ synchronisation


def synchroniser_pharmacie(db: Database, pharmacie: dict) -> datetime:
    """DS7 : lit le logiciel d'une officine (lecture seule) et met à jour la copie RX Care.

    Lève ErreurLogiciel si l'API ne répond pas ou refuse la clé : rien n'est alors modifié,
    on garde le dernier stock et son heure.
    """
    logiciel = pharmacie.get("logiciel")
    if not logiciel:
        raise logiciel_officine.CleInvalide(pharmacie["_id"])
    medicaments = [m["_id"] for m in db.medicaments.find({}, {"_id": 1})]
    lu = logiciel_officine.lire_stock(db, pharmacie["_id"], medicaments, logiciel["cle"])
    now = horloge.maintenant()
    en_attente = quantites_en_attente_officine(db, pharmacie["_id"])
    db.stocks.bulk_write(
        [
            UpdateOne(
                {"pharmacie_id": pharmacie["_id"], "medicament_id": med},
                {
                    "$set": {
                        "quantite_lue": q,
                        "quantite_affichee": max(0, q - en_attente.get(med, 0)),
                        "mis_a_jour_le": now,
                        "delegation": pharmacie["delegation"],
                        "gouvernorat": pharmacie["gouvernorat"],
                    }
                },
                upsert=True,
            )
            for med, q in lu.items()
        ]
    )
    db.pharmacies.update_one({"_id": pharmacie["_id"]}, {"$set": {"logiciel.derniere_synchro": now}})
    return now


def synchroniser(db: Database, forcer: bool = False) -> None:
    """DS7 : toutes les 5 min, pour chaque officine active."""
    now = horloge.maintenant()
    meta = db.meta.find_one({"_id": "synchro"})
    if not forcer and meta and now - meta["le"] < timedelta(minutes=SYNCHRO_MINUTES):
        return
    db.meta.update_one({"_id": "synchro"}, {"$set": {"le": now}}, upsert=True)
    for p in db.pharmacies.find({**OFFICINE_ACTIVE, "logiciel": {"$ne": None}}):
        try:
            synchroniser_pharmacie(db, p)
        except logiciel_officine.ErreurLogiciel as e:
            journal.warning("Logiciel de %s illisible (%s) : dernier stock conservé", p["_id"], type(e).__name__)
    # Import local pour éviter un import circulaire
    from .alertes import verifier_alertes

    verifier_alertes(db)


def quantites_en_attente(db: Database, medicament_id: str, pharmacies: list[str] | None = None) -> dict[str, int]:
    """Boîtes demandées mais pas encore confirmées, par officine."""
    filtre: dict = {"medicament_id": medicament_id, "statut": "en_attente"}
    if pharmacies is not None:
        filtre["pharmacie_id"] = {"$in": pharmacies}
    reserve: dict[str, int] = {}
    for r in db.reservations.find(filtre, {"pharmacie_id": 1, "quantite": 1}):
        reserve[r["pharmacie_id"]] = reserve.get(r["pharmacie_id"], 0) + r["quantite"]
    return reserve


def quantites_en_attente_officine(db: Database, pharmacie_id: str) -> dict[str, int]:
    reserve: dict[str, int] = {}
    for r in db.reservations.find({"pharmacie_id": pharmacie_id, "statut": "en_attente"}):
        reserve[r["medicament_id"]] = reserve.get(r["medicament_id"], 0) + r["quantite"]
    return reserve


def recalculer(db: Database, pharmacie_id: str, medicament_id: str) -> None:
    """Après un changement d'état d'une réservation : met à jour le stock affiché."""
    filtre = {"pharmacie_id": pharmacie_id, "medicament_id": medicament_id}
    s = db.stocks.find_one(filtre)
    if s is None:
        return
    attente = quantites_en_attente(db, medicament_id, [pharmacie_id]).get(pharmacie_id, 0)
    db.stocks.update_one(filtre, {"$set": {"quantite_affichee": max(0, s["quantite_lue"] - attente)}})


def stock_affiche(db: Database, pharmacie_id: str, medicament_id: str) -> tuple[int, datetime | None]:
    s = db.stocks.find_one({"pharmacie_id": pharmacie_id, "medicament_id": medicament_id})
    if s is None:
        return 0, None
    attente = quantites_en_attente(db, medicament_id, [pharmacie_id]).get(pharmacie_id, 0)
    return max(0, s["quantite_lue"] - attente), s["mis_a_jour_le"]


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
        "etat": p.get("etat"),
    }


def medicament_public(m: dict) -> dict:
    return {
        "id": m["_id"],
        "nom": m["nom"],
        "dosage": m["dosage"],
        "forme": m["forme"],
        "marques": m.get("marques", []),
    }

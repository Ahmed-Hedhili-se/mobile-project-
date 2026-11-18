"""Espace pharmacien : inscription vérifiée, profil de l'officine, logiciel en lecture seule, pause."""
import re

from fastapi import HTTPException
from pymongo.database import Database

from . import auth, horloge, logiciel_officine
from .stock import pharmacie_publique, synchroniser_pharmacie


def verifier_ordre(db: Database, numero: str) -> dict:
    numero = numero.strip()
    inscrit = db.ordre.find_one({"_id": numero})
    if inscrit is None:
        raise HTTPException(404, "Ce numéro n'est pas sur la liste du Conseil de l'Ordre des pharmaciens")
    if db.pharmaciens.find_one({"numero_ordre": numero}):
        raise HTTPException(409, "Cette officine est déjà inscrite : connectez-vous avec votre téléphone")
    p = db.pharmacies.find_one({"_id": inscrit["pharmacie_id"]})
    return {"numero_ordre": numero, "titulaire": inscrit["nom"], "pharmacie": pharmacie_publique(p)}


def inscrire(db: Database, numero: str, telephone: str, code: str) -> dict:
    info = verifier_ordre(db, numero)
    telephone = auth.normaliser_telephone(telephone)
    if db.pharmaciens.find_one({"telephone": telephone}):
        raise HTTPException(409, "Ce téléphone est déjà utilisé par une autre officine")
    auth.verifier_code(db, telephone, "inscription", code)
    doc = {
        "_id": f"pharmacien-{numero}",
        "numero_ordre": numero,
        "nom": info["titulaire"],
        "telephone": telephone,
        "pharmacie_id": info["pharmacie"]["id"],
        "cree_le": horloge.maintenant(),
    }
    db.pharmaciens.insert_one(doc)
    # Nouvelle inscription : le logiciel doit être (re)branché par le pharmacien
    db.pharmacies.update_one({"_id": doc["pharmacie_id"]}, {"$set": {"logiciel": None}})
    return {"jeton": auth.ouvrir_session(db, "pharmacien", doc["_id"]), **moi(db, doc)}


def connecter(db: Database, telephone: str, code: str) -> dict:
    telephone = auth.normaliser_telephone(telephone)
    ph = db.pharmaciens.find_one({"telephone": telephone})
    if ph is None:
        raise HTTPException(404, "Aucune officine inscrite avec ce numéro")
    auth.verifier_code(db, telephone, "pharmacien", code)
    return {"jeton": auth.ouvrir_session(db, "pharmacien", ph["_id"]), **moi(db, ph)}


def moi(db: Database, pharmacien: dict) -> dict:
    p = db.pharmacies.find_one({"_id": pharmacien["pharmacie_id"]})
    logiciel = p.get("logiciel")
    return {
        "pharmacien": {
            "id": pharmacien["_id"],
            "nom": pharmacien["nom"],
            "numero_ordre": pharmacien["numero_ordre"],
            "telephone": auth.masquer_telephone(pharmacien["telephone"]),
        },
        "pharmacie": pharmacie_publique(p),
        "logiciel": {"nom": logiciel["nom"], "lecture_seule": True} if logiciel else None,
        "synchro_le": p["synchro_le"].isoformat() if p.get("synchro_le") and logiciel else None,
        "gardes": p.get("gardes", []),
    }


def _pharmacie(db: Database, pharmacien: dict) -> dict:
    return db.pharmacies.find_one({"_id": pharmacien["pharmacie_id"]})


def mettre_en_pause(db: Database, pharmacien: dict, en_pause: bool) -> dict:
    db.pharmacies.update_one({"_id": pharmacien["pharmacie_id"]}, {"$set": {"en_pause": en_pause}})
    return moi(db, pharmacien)


HEURE = re.compile(r"^([01]\d|2[0-3]):[0-5]\d$")


def modifier_profil(db: Database, pharmacien: dict, donnees: dict) -> dict:
    maj: dict = {}
    if "ouverture" in donnees or "fermeture" in donnees:
        o, f = donnees.get("ouverture", "08:00"), donnees.get("fermeture", "20:00")
        if not (HEURE.match(o) and HEURE.match(f)) or o >= f:
            raise HTTPException(422, "Horaires invalides (format HH:MM, ouverture avant fermeture)")
        maj["horaires"] = {"ouverture": o, "fermeture": f}
    if "gardes" in donnees:
        gardes = sorted({g for g in donnees["gardes"] if re.fullmatch(r"\d{4}-\d{2}-\d{2}", g)})
        maj["gardes"] = gardes[:60]
    if maj:
        db.pharmacies.update_one({"_id": pharmacien["pharmacie_id"]}, {"$set": maj})
    return moi(db, pharmacien)


def brancher_logiciel(db: Database, pharmacien: dict, nom: str, cle: str) -> dict:
    """Connexion simulée : on vérifie que la clé est une clé de LECTURE SEULE, puis on lit le stock."""
    if not logiciel_officine.cle_valide(cle):
        raise HTTPException(
            422,
            "Clé refusée : RX Care n'accepte qu'une clé en lecture seule (elle commence par « RO- »)",
        )
    db.pharmacies.update_one(
        {"_id": pharmacien["pharmacie_id"]},
        {"$set": {"logiciel": {"nom": nom[:40] or "Logiciel", "cle": cle.strip()[:8] + "…"}}},
    )
    p = _pharmacie(db, pharmacien)
    synchroniser_pharmacie(db, p)
    lus = db.stocks.count_documents({"pharmacie_id": p["_id"]})
    return {**moi(db, pharmacien), "medicaments_lus": lus}


def synchroniser_officine(db: Database, pharmacien: dict) -> dict:
    p = _pharmacie(db, pharmacien)
    if not p.get("logiciel"):
        raise HTTPException(409, "Branchez d'abord votre logiciel")
    synchroniser_pharmacie(db, p)
    return moi(db, pharmacien)

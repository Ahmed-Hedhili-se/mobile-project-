"""Espace pharmacien : inscription de l'officine (DS6), profil, logiciel en lecture seule, pause."""
import re

from fastapi import HTTPException
from pymongo.database import Database

from . import auth, horloge, logiciel_officine
from .stock import pharmacie_publique, synchroniser_pharmacie

EMAIL = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
CLE_REFUSEE = "Vérifiez la clé de votre logiciel"


def _inscrit_et_refuse(db: Database, compte: dict) -> bool:
    p = db.pharmacies.find_one({"_id": compte["pharmacie_id"]})
    return p.get("etat") != "active"


def verifier_ordre(db: Database, numero: str) -> dict:
    numero = numero.strip()
    inscrit = db.ordre.find_one({"_id": numero})
    if inscrit is None:
        raise HTTPException(404, "Ce numéro n'est pas sur la liste du Conseil de l'Ordre des pharmaciens")
    compte = db.pharmaciens.find_one({"numero_ordre": numero})
    if compte and not _inscrit_et_refuse(db, compte):
        raise HTTPException(409, "Cette officine est déjà inscrite : connectez-vous avec votre e-mail")
    p = db.pharmacies.find_one({"_id": inscrit["pharmacie_id"]})
    return {"numero_ordre": numero, "titulaire": inscrit["nom"], "pharmacie": pharmacie_publique(p)}


def _horaires(ouverture: str, fermeture: str) -> dict:
    if not (HEURE.match(ouverture) and HEURE.match(fermeture)) or ouverture >= fermeture:
        raise HTTPException(422, "Horaires invalides (format HH:MM, ouverture avant fermeture)")
    return {"ouverture": ouverture, "fermeture": fermeture}


def _gardes(jours: list[str]) -> list[str]:
    return sorted({g for g in jours if re.fullmatch(r"\d{4}-\d{2}-\d{2}", g)})[:60]


def inscrire(db: Database, donnees: dict) -> dict:
    """DS6 : compte pharmacien, officine EN_VERIFICATION, lecture du stock, puis ACTIVE ou REFUSEE."""
    info = verifier_ordre(db, donnees["numero_ordre"])
    numero, pharmacie_id = info["numero_ordre"], info["pharmacie"]["id"]
    email = donnees["email"].strip().lower()
    if not EMAIL.match(email):
        raise HTTPException(422, "Adresse e-mail invalide")
    autre = db.pharmaciens.find_one({"email": email})
    if autre and autre["numero_ordre"] != numero:
        raise HTTPException(409, "Cet e-mail est déjà utilisé par une autre officine")
    auth.exiger_mot_de_passe_solide(donnees["mot_de_passe"])
    horaires = _horaires(donnees["ouverture"], donnees["fermeture"])

    doc = {
        "_id": f"pharmacien-{numero}",
        "numero_ordre": numero,
        "nom": info["titulaire"],
        "email": email,
        "mot_de_passe_hash": auth.hacher(donnees["mot_de_passe"]),
        "pharmacie_id": pharmacie_id,
        "cree_le": horloge.maintenant(),
    }
    db.pharmaciens.replace_one({"_id": doc["_id"]}, doc, upsert=True)
    db.pharmacies.update_one(
        {"_id": pharmacie_id},
        {
            "$set": {
                "etat": "en_verification",
                "horaires": horaires,
                "gardes": _gardes(donnees["gardes"]),
                "logiciel": {"nom": donnees["logiciel"].strip() or "Logiciel", "cle": donnees["cle"].strip()},
            }
        },
    )
    try:
        synchroniser_pharmacie(db, db.pharmacies.find_one({"_id": pharmacie_id}))
    except logiciel_officine.ErreurLogiciel as e:
        db.pharmacies.update_one({"_id": pharmacie_id}, {"$set": {"etat": "refusee", "logiciel": None}})
        raise HTTPException(422, CLE_REFUSEE) from e
    db.pharmacies.update_one({"_id": pharmacie_id}, {"$set": {"etat": "active"}})
    return {"jeton": auth.ouvrir_session(db, "pharmacien", doc["_id"]), **moi(db, doc)}


def connecter(db: Database, email: str, mot_de_passe: str) -> dict:
    ph = auth.authentifier(db, "pharmacien", email, mot_de_passe)
    if _inscrit_et_refuse(db, ph):
        raise HTTPException(403, "Officine non activée : refaites l'inscription avec une clé valide")
    return {"jeton": auth.ouvrir_session(db, "pharmacien", ph["_id"]), **moi(db, ph)}


def moi(db: Database, pharmacien: dict) -> dict:
    p = db.pharmacies.find_one({"_id": pharmacien["pharmacie_id"]})
    logiciel = p.get("logiciel")
    return {
        "pharmacien": {
            "id": pharmacien["_id"],
            "nom": pharmacien["nom"],
            "numero_ordre": pharmacien["numero_ordre"],
            "email": pharmacien["email"],
        },
        "pharmacie": pharmacie_publique(p),
        "logiciel": {"nom": logiciel["nom"], "lecture_seule": True} if logiciel else None,
        "synchro_le": logiciel["derniere_synchro"].isoformat() if logiciel and logiciel.get("derniere_synchro") else None,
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
        maj["horaires"] = _horaires(donnees.get("ouverture", "08:00"), donnees.get("fermeture", "20:00"))
    if "gardes" in donnees:
        maj["gardes"] = _gardes(donnees["gardes"])
    if maj:
        db.pharmacies.update_one({"_id": pharmacien["pharmacie_id"]}, {"$set": maj})
    return moi(db, pharmacien)


def brancher_logiciel(db: Database, pharmacien: dict, nom: str, cle: str) -> dict:
    """Changer de logiciel ou de clé : la nouvelle n'est gardée que si le stock se lit."""
    if not logiciel_officine.cle_valide(cle):
        raise HTTPException(
            422,
            "Clé refusée : RX Care n'accepte qu'une clé en lecture seule (elle commence par « RO- »)",
        )
    p = _pharmacie(db, pharmacien)
    nouveau = {"nom": nom.strip() or "Logiciel", "cle": cle.strip()}
    try:
        synchroniser_pharmacie(db, {**p, "logiciel": nouveau})
    except logiciel_officine.ErreurLogiciel as e:
        raise HTTPException(503, "Le logiciel de l'officine ne répond pas. Réessayez.") from e
    db.pharmacies.update_one(
        {"_id": p["_id"]},
        {"$set": {"logiciel": {**nouveau, "derniere_synchro": horloge.maintenant()}, "etat": "active"}},
    )
    lus = db.stocks.count_documents({"pharmacie_id": p["_id"]})
    return {**moi(db, pharmacien), "medicaments_lus": lus}


def synchroniser_officine(db: Database, pharmacien: dict) -> dict:
    p = _pharmacie(db, pharmacien)
    if not p.get("logiciel"):
        raise HTTPException(409, "Branchez d'abord votre logiciel")
    try:
        synchroniser_pharmacie(db, p)
    except logiciel_officine.ErreurLogiciel as e:
        raise HTTPException(503, "Le logiciel de l'officine ne répond pas. Réessayez.") from e
    return moi(db, pharmacien)

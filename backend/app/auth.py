"""Comptes et sessions (classe « Utilisateur » : patient ou pharmacien).

Inscription du patient (DS1) : numéro → code SMS → prénom + mot de passe.
Connexion (DS2) : identifiant (téléphone du patient, e-mail du pharmacien) + mot de passe.
Le SMS ne sert qu'à vérifier le numéro lors de l'inscription.

Mode démonstration : l'envoi de SMS n'est pas branché, le code est renvoyé dans la réponse
(`code_demo`) et affiché par l'application. Mettre RXCARE_SMS_DEMO=0 pour le masquer.
"""
import hashlib
import os
import re
import secrets
from datetime import timedelta

from bson import ObjectId
from fastapi import Depends, Header, HTTPException, Request
from pymongo.database import Database

from . import horloge

SMS_DEMO = os.getenv("RXCARE_SMS_DEMO", "1") != "0"
DUREE_CODE = timedelta(minutes=5)
DUREE_SESSION = timedelta(days=30)
ESSAIS_MAX = 5
DUREE_VERIFICATION = timedelta(minutes=10)
DUREE_BLOCAGE = timedelta(minutes=15)
MOT_DE_PASSE_MIN = 8


def db_de(request: Request) -> Database:
    return request.app.state.db


def normaliser_telephone(brut: str) -> str:
    chiffres = re.sub(r"\D", "", brut)
    if chiffres.startswith("216") and len(chiffres) == 11:
        chiffres = chiffres[3:]
    if not re.fullmatch(r"[2-9]\d{7}", chiffres):
        raise HTTPException(422, "Numéro tunisien à 8 chiffres attendu")
    return chiffres


def envoyer_code(db: Database, telephone: str) -> dict:
    """DS1, étapes 2 à 6 : le numéro ne doit pas déjà avoir un compte."""
    if db.utilisateurs.find_one({"telephone": telephone}):
        raise HTTPException(409, "Un compte existe déjà avec ce numéro : connectez-vous")
    code = f"{secrets.randbelow(1_000_000):06d}"
    db.codes.delete_many({"telephone": telephone})
    db.codes.insert_one(
        {"telephone": telephone, "code": code, "essais": 0, "expire_le": horloge.maintenant() + DUREE_CODE}
    )
    print(f"[SMS simulé] {telephone} : votre code RX Care est {code}")
    reponse = {"envoye": True, "telephone": telephone, "expire_dans_s": int(DUREE_CODE.total_seconds())}
    if SMS_DEMO:
        reponse["code_demo"] = code
    return reponse


def verifier_code(db: Database, telephone: str, code: str) -> str:
    """DS1, étapes 9-10. Renvoie un jeton prouvant que le numéro est vérifié."""
    doc = db.codes.find_one({"telephone": telephone})
    if doc is None or "code" not in doc or doc["expire_le"] < horloge.maintenant():
        raise HTTPException(400, "Code expiré : demandez un nouveau code")
    if doc["essais"] >= ESSAIS_MAX:
        raise HTTPException(429, "Trop d'essais : demandez un nouveau code")
    if not secrets.compare_digest(doc["code"].encode(), code.strip().encode()):
        db.codes.update_one({"_id": doc["_id"]}, {"$inc": {"essais": 1}})
        raise HTTPException(400, "Code incorrect")
    verification = secrets.token_urlsafe(24)
    db.codes.update_one(
        {"_id": doc["_id"]},
        {
            "$set": {"verification": verification, "expire_le": horloge.maintenant() + DUREE_VERIFICATION},
            "$unset": {"code": ""},
        },
    )
    return verification


# ------------------------------------------------------------------ mots de passe


def hacher(mot_de_passe: str, sel: bytes | None = None) -> str:
    sel = sel or secrets.token_bytes(16)
    condensat = hashlib.scrypt(mot_de_passe.encode(), salt=sel, n=2**14, r=8, p=1)
    return f"{sel.hex()}${condensat.hex()}"


def mot_de_passe_correct(mot_de_passe: str, enregistre: str) -> bool:
    sel = bytes.fromhex(enregistre.split("$")[0])
    return secrets.compare_digest(hacher(mot_de_passe, sel), enregistre)


def exiger_mot_de_passe_solide(mot_de_passe: str) -> None:
    if len(mot_de_passe) < MOT_DE_PASSE_MIN:
        raise HTTPException(422, "Mot de passe : 8 caractères au moins")


def creer_patient(
    db: Database, telephone: str, verification: str, prenom: str, mot_de_passe: str, langue: str
) -> dict:
    """DS1, étapes 12 à 14 : le compte est créé (la session est ouverte par l'appelant)."""
    doc = db.codes.find_one({"telephone": telephone})
    if (
        doc is None
        or "verification" not in doc
        or doc["expire_le"] < horloge.maintenant()
        or not secrets.compare_digest(doc["verification"].encode(), verification.encode())
    ):
        raise HTTPException(400, "Numéro non vérifié : recommencez l'inscription")
    if db.utilisateurs.find_one({"telephone": telephone}):
        raise HTTPException(409, "Un compte existe déjà avec ce numéro : connectez-vous")
    prenom = prenom.strip()
    if not prenom:
        raise HTTPException(422, "Indiquez votre prénom")
    exiger_mot_de_passe_solide(mot_de_passe)
    u = {
        "telephone": telephone,
        "prenom": prenom,
        "mot_de_passe_hash": hacher(mot_de_passe),
        "langue": langue,
        "cree_le": horloge.maintenant(),
    }
    u["_id"] = db.utilisateurs.insert_one(u).inserted_id
    db.codes.delete_one({"_id": doc["_id"]})
    return u


def authentifier(db: Database, role: str, identifiant: str, mot_de_passe: str) -> dict:
    """DS2. Même message que l'identifiant soit inconnu ou que le mot de passe soit faux."""
    if role == "patient":
        identifiant = normaliser_telephone(identifiant)
        collection, champ = db.utilisateurs, "telephone"
    else:
        identifiant = identifiant.strip().lower()
        collection, champ = db.pharmaciens, "email"
    cle = f"{role}:{identifiant}"
    now = horloge.maintenant()
    db.echecs.delete_many({"_id": cle, "expire_le": {"$lte": now}})
    echecs = db.echecs.find_one({"_id": cle})
    if echecs and echecs["nombre"] >= ESSAIS_MAX:
        raise HTTPException(429, "Trop d'essais : réessayez dans 15 minutes")
    compte = collection.find_one({champ: identifiant})
    if compte is None or not mot_de_passe_correct(mot_de_passe, compte["mot_de_passe_hash"]):
        db.echecs.update_one(
            {"_id": cle},
            {"$inc": {"nombre": 1}, "$set": {"expire_le": now + DUREE_BLOCAGE}},
            upsert=True,
        )
        raise HTTPException(401, "Identifiants incorrects")
    db.echecs.delete_one({"_id": cle})
    return compte


def ouvrir_session(db: Database, role: str, sujet: str) -> str:
    jeton = secrets.token_urlsafe(32)
    db.sessions.insert_one(
        {"_id": jeton, "role": role, "sujet": sujet, "expire_le": horloge.maintenant() + DUREE_SESSION}
    )
    return jeton


def _session(db: Database, authorization: str | None, role: str) -> dict:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(401, "Connexion requise")
    s = db.sessions.find_one({"_id": authorization[7:].strip()})
    if s is None or s["expire_le"] < horloge.maintenant():
        raise HTTPException(401, "Session expirée : reconnectez-vous")
    if s["role"] != role:
        raise HTTPException(403, "Accès réservé")
    return s


def fermer_session(db: Database, authorization: str | None) -> None:
    if authorization and authorization.lower().startswith("bearer "):
        db.sessions.delete_one({"_id": authorization[7:].strip()})


def patient_facultatif(
    db: Database = Depends(db_de), authorization: str | None = Header(default=None)
) -> dict | None:
    """Pour ce qui marche avec ou sans compte (alertes, notifications, ordonnance)."""
    return None if authorization is None else patient_connecte(db, authorization)


def appareil(x_appareil: str | None = Header(default=None)) -> str | None:
    """Jeton de l'appareil : identifiant secret et aléatoire créé par l'application."""
    if x_appareil is None:
        return None
    if not re.fullmatch(r"[A-Za-z0-9_-]{24,128}", x_appareil):
        raise HTTPException(422, "Jeton d'appareil invalide")
    return x_appareil


def patient_connecte(
    db: Database = Depends(db_de), authorization: str | None = Header(default=None)
) -> dict:
    s = _session(db, authorization, "patient")
    u = db.utilisateurs.find_one({"_id": ObjectId(s["sujet"])})
    if u is None:
        raise HTTPException(401, "Compte introuvable")
    return u


def pharmacien_connecte(
    db: Database = Depends(db_de), authorization: str | None = Header(default=None)
) -> dict:
    s = _session(db, authorization, "pharmacien")
    ph = db.pharmaciens.find_one({"_id": s["sujet"]})
    if ph is None:
        raise HTTPException(401, "Compte pharmacien introuvable")
    return ph


def masquer_telephone(t: str) -> str:
    return f"{t[:2]} ••• {t[-3:]}"

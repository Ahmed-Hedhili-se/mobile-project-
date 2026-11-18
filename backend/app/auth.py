"""Connexion par numéro de téléphone et code SMS.

Le patient ne donne son numéro qu'au moment de réserver. Aucun nom, aucune donnée de santé
n'est rattachée au compte : seulement le téléphone et la langue.

Mode démonstration : l'envoi de SMS n'est pas branché, le code est renvoyé dans la réponse
(`code_demo`) et affiché par l'application. Mettre RXCARE_SMS_DEMO=0 pour le masquer.
"""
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


def db_de(request: Request) -> Database:
    return request.app.state.db


def normaliser_telephone(brut: str) -> str:
    chiffres = re.sub(r"\D", "", brut)
    if chiffres.startswith("216") and len(chiffres) == 11:
        chiffres = chiffres[3:]
    if not re.fullmatch(r"[2-9]\d{7}", chiffres):
        raise HTTPException(422, "Numéro tunisien à 8 chiffres attendu")
    return chiffres


def envoyer_code(db: Database, telephone: str, role: str) -> dict:
    code = f"{secrets.randbelow(1_000_000):06d}"
    db.codes.delete_many({"telephone": telephone, "role": role})
    db.codes.insert_one(
        {
            "telephone": telephone,
            "role": role,
            "code": code,
            "essais": 0,
            "expire_le": horloge.maintenant() + DUREE_CODE,
        }
    )
    print(f"[SMS simulé] {telephone} : votre code RX Care est {code}")
    reponse = {"envoye": True, "telephone": telephone, "expire_dans_s": int(DUREE_CODE.total_seconds())}
    if SMS_DEMO:
        reponse["code_demo"] = code
    return reponse


def verifier_code(db: Database, telephone: str, role: str, code: str) -> None:
    doc = db.codes.find_one({"telephone": telephone, "role": role})
    if doc is None or doc["expire_le"] < horloge.maintenant():
        raise HTTPException(400, "Code expiré : demandez un nouveau code")
    if doc["essais"] >= ESSAIS_MAX:
        raise HTTPException(429, "Trop d'essais : demandez un nouveau code")
    if not secrets.compare_digest(doc["code"], code.strip()):
        db.codes.update_one({"_id": doc["_id"]}, {"$inc": {"essais": 1}})
        raise HTTPException(400, "Code incorrect")
    db.codes.delete_one({"_id": doc["_id"]})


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

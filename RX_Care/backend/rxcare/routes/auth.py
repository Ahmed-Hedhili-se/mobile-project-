"""DS1 · S'identifier par SMS (patient) et connexion du pharmacien."""
from datetime import timedelta

from bson import ObjectId
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from pymongo import ReturnDocument

from .. import config, horloge, regles, securite, services
from ..db import get_db

router = APIRouter(prefix="/auth", tags=["DS1 · Identification"])

TEL = r"^\+216\d{8}$"


class DemandeCode(BaseModel):
    telephone: str = Field(pattern=TEL, examples=["+21622418412"])


class VerifCode(BaseModel):
    telephone: str = Field(pattern=TEL)
    code: str = Field(pattern=r"^\d{6}$")


class CreationCompte(BaseModel):
    jetonInscription: str
    prenom: str = Field(min_length=2, max_length=40)


class ConnexionPharmacien(BaseModel):
    email: str
    motDePasse: str


def _session_patient(p):
    return {"jeton": securite.creer_jeton("patient", p["_id"], timedelta(days=30)),
            "patient": {"id": p["_id"], "prenom": p["prenom"]}}


@router.post("/code")
def demander_code(d: DemandeCode, db=Depends(get_db)):
    now = horloge.maintenant()
    ancien = db.codes_sms.find_one({"telephone": d.telephone})
    if ancien and now - ancien["envoyeLe"] < regles.CODE_DELAI_RENVOI:
        raise HTTPException(429, "Patientez avant de renvoyer un code")
    demo = config.CODE_DEMO and d.telephone == regles.TELEPHONE_DEMO
    code = config.CODE_DEMO if demo else securite.generer_code()
    db.codes_sms.replace_one({"telephone": d.telephone},
                             {"telephone": d.telephone, "codeHash": securite.hacher_code(d.telephone, code),
                              "expireLe": now + regles.CODE_VALIDITE, "essais": 0, "envoyeLe": now}, upsert=True)
    services.envoyer_sms(d.telephone, f"RX Care : votre code est {code}")
    return {"envoye": True, "valableMinutes": int(regles.CODE_VALIDITE.total_seconds() // 60)}


@router.post("/verifier")
def verifier_code(d: VerifCode, db=Depends(get_db)):
    now = horloge.maintenant()
    c = db.codes_sms.find_one({"telephone": d.telephone})
    if not c or c["expireLe"] < now:
        raise HTTPException(400, "Code expiré : demandez un nouveau code")
    if c["codeHash"] != securite.hacher_code(d.telephone, d.code):
        c = db.codes_sms.find_one_and_update({"_id": c["_id"]}, {"$inc": {"essais": 1}}, return_document=ReturnDocument.AFTER)
        if c["essais"] >= regles.CODE_ESSAIS_MAX:
            db.codes_sms.delete_one({"_id": c["_id"]})
            raise HTTPException(429, "Trop d'essais : demandez un nouveau code")
        raise HTTPException(400, f"Code incorrect ({regles.CODE_ESSAIS_MAX - c['essais']} essais restants)")
    db.codes_sms.delete_one({"_id": c["_id"]})  # usage unique
    p = db.patients.find_one({"telephone": d.telephone})
    if p:
        return _session_patient(p)
    # première connexion : le numéro est vérifié, il reste à demander le prénom
    return {"prenomRequis": True,
            "jetonInscription": securite.creer_jeton("inscription", d.telephone, timedelta(minutes=10))}


@router.post("/compte")
def creer_compte(d: CreationCompte, db=Depends(get_db)):
    j = securite.lire_jeton(d.jetonInscription)
    if j["role"] != "inscription":
        raise HTTPException(403, "jeton d'inscription attendu")
    p = db.patients.find_one({"telephone": j["id"]})
    if not p:
        p = {"_id": str(ObjectId()), "telephone": j["id"], "prenom": d.prenom, "langue": "fr",
             "creeLe": horloge.maintenant()}
        db.patients.insert_one(p)
    return _session_patient(p)


@router.get("/notifications")
def mes_notifications(j=Depends(securite.utilisateur_courant), db=Depends(get_db)):
    """Boîte de réception (remplace le push tant que FCM n'est pas branché)."""
    cle = f"officine:{j['officineId']}" if j["role"] == "pharmacien" else f"patient:{j['id']}"
    return [{"message": n["message"], "creeeLe": n["creeeLe"]}
            for n in db.notifications.find({"destinataire": cle}).sort("creeeLe", -1).limit(30)]


@router.post("/pharmacien/connexion")
def connexion_pharmacien(d: ConnexionPharmacien, db=Depends(get_db)):
    ph = db.pharmaciens.find_one({"email": d.email.lower()})
    if not ph or not securite.verifier_mot_de_passe(d.motDePasse, ph["motDePasseHash"]):
        raise HTTPException(401, "e-mail ou mot de passe incorrect")
    off = db.officines.find_one({"pharmacienId": ph["_id"]})
    return {"jeton": securite.creer_jeton("pharmacien", ph["_id"], timedelta(hours=12), officineId=off["_id"]),
            "officine": {"id": off["_id"], "nom": off["nom"], "etat": off["etat"]}}

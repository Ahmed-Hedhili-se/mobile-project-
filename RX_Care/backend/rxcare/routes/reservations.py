"""DS3 · Réserver, DS4 · Remettre la commande au comptoir."""
import secrets

from bson import ObjectId
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from pymongo.errors import DuplicateKeyError

from .. import horloge, regles, reservations as R, securite, services, stock
from ..db import get_db

router = APIRouter(tags=["DS3 · DS4 · Réservations"])


class Ligne(BaseModel):
    medicamentId: str
    quantite: int = Field(ge=1)
    quantitePrescrite: int | None = Field(default=None, ge=1, description="ligne d'ordonnance confirmée (plafond)")


class NouvelleReservation(BaseModel):
    officineId: str
    lignes: list[Ligne] = Field(min_length=1, max_length=10)


class Motif(BaseModel):
    motif: str = Field(min_length=3, max_length=200)


class QR(BaseModel):
    code: str


def _reservation(db, rid):
    r = db.reservations.find_one({"_id": rid})
    if not r:
        raise HTTPException(404, "réservation inconnue")
    return r


def _de_mon_officine(r, ph):
    if r["officineId"] != ph["officineId"]:
        raise HTTPException(403, "réservation d'une autre officine")


# ------------------------------------------------------------------ DS3
@router.post("/reservations", status_code=201)
def creer_reservation(d: NouvelleReservation, patient=Depends(securite.patient_courant), db=Depends(get_db)):
    off = db.officines.find_one({"_id": d.officineId})
    if not off or off["etat"] != "ACTIVE":
        raise HTTPException(404, "officine introuvable")
    if off.get("enPause"):
        raise HTTPException(409, "cette officine a mis les réservations en pause")
    ids = [l.medicamentId for l in d.lignes]
    if len(set(ids)) != len(ids):
        raise HTTPException(400, "un médicament apparaît deux fois")
    for l in d.lignes:  # plafond : quantité ≤ ordonnance
        plafond = l.quantitePrescrite or regles.QUANTITE_MAX_SANS_ORDONNANCE
        if l.quantite > plafond:
            raise HTTPException(400, f"quantité supérieure à l'ordonnance ({plafond} au plus)")

    rid = str(ObjectId())
    now = horloge.maintenant()
    # une réservation active par médicament : verrou posé par un index unique (atomique)
    try:
        for mid in ids:
            db.reservations_actives.insert_one({"patientId": patient["id"], "medicamentId": mid, "reservationId": rid})
    except DuplicateKeyError:
        db.reservations_actives.delete_many({"reservationId": rid})
        raise HTTPException(409, "vous avez déjà une réservation active pour ce médicament")

    lignes = [{"medicamentId": l.medicamentId, "quantite": l.quantite} for l in d.lignes]
    manque = stock.reserver(db, d.officineId, lignes)  # contrôle + réservation en une opération
    if manque:
        db.reservations_actives.delete_many({"reservationId": rid})
        raise HTTPException(409, f"stock épuisé pour {manque}")

    r = {"_id": rid, "patientId": patient["id"], "officineId": d.officineId, "lignes": lignes,
         "etat": "EN_ATTENTE", "creeeLe": now, "reponseAvant": now + regles.DELAI_REPONSE,
         "confirmeeLe": None, "expireLe": None, "retireeLe": None, "motif": None}
    db.reservations.insert_one(r)
    services.notifier(db, f"officine:{d.officineId}", "Nouvelle réservation", reservationId=rid)
    return R.vue_patient(r, db)


@router.get("/reservations/moi")
def mes_reservations(patient=Depends(securite.patient_courant), db=Depends(get_db)):
    return [R.vue_patient(r, db) for r in db.reservations.find({"patientId": patient["id"]}).sort("creeeLe", -1)]


@router.post("/reservations/{rid}/annuler")
def annuler_par_patient(rid: str, patient=Depends(securite.patient_courant), db=Depends(get_db)):
    r = _reservation(db, rid)
    if r["patientId"] != patient["id"]:
        raise HTTPException(403, "réservation d'un autre patient")
    r = R.terminer(db, rid, regles.ETATS_ACTIFS, "ANNULEE", motif="annulée par le patient")
    if not r:
        raise HTTPException(409, "réservation déjà terminée")
    services.notifier(db, f"officine:{r['officineId']}", "Réservation annulée par le patient", reservationId=rid)
    return R.vue_patient(r, db)


@router.get("/officine/reservations")
def reservations_officine(etat: str | None = None, ph=Depends(securite.pharmacien_courant), db=Depends(get_db)):
    filtre = {"officineId": ph["officineId"], **({"etat": etat} if etat else {})}
    return [R.vue_officine(r, db) for r in db.reservations.find(filtre).sort("creeeLe", -1)]


@router.post("/reservations/{rid}/confirmer")
def confirmer(rid: str, ph=Depends(securite.pharmacien_courant), db=Depends(get_db)):
    _de_mon_officine(_reservation(db, rid), ph)
    now = horloge.maintenant()
    r = R.changer_etat(db, rid, ("EN_ATTENTE",), "CONFIRMEE", confirmeeLe=now,
                       expireLe=now + regles.DELAI_RETRAIT, codeQR=secrets.token_urlsafe(16))
    if not r:  # déjà SANS_REPONSE, ANNULEE… : on ne fait pas revivre une réservation
        raise HTTPException(409, "la réservation n'est plus en attente")
    R.notifier_patient(db, r, "Réservation confirmée : retrait avant " + r["expireLe"].strftime("%H:%M") + " (UTC)")
    return R.vue_officine(r, db)


@router.post("/reservations/{rid}/refuser")
def refuser(rid: str, m: Motif, ph=Depends(securite.pharmacien_courant), db=Depends(get_db)):
    _de_mon_officine(_reservation(db, rid), ph)
    r = R.terminer(db, rid, ("EN_ATTENTE",), "REFUSEE", motif=m.motif)
    if not r:
        raise HTTPException(409, "la réservation n'est plus en attente")
    R.notifier_patient(db, r, f"Demande refusée : {m.motif}. Essayez la pharmacie suivante.")
    return R.vue_officine(r, db)


# ------------------------------------------------------------------ DS4
@router.post("/qr/verifier")
def verifier_qr(q: QR, ph=Depends(securite.pharmacien_courant), db=Depends(get_db)):
    r = db.reservations.find_one({"codeQR": q.code})
    if not r:
        raise HTTPException(404, "QR inconnu")
    _de_mon_officine(r, ph)  # point bloquant 3 : l'officine vient du jeton, pas du client
    if r["etat"] == "RETIREE":
        raise HTTPException(409, "QR déjà utilisé : commande déjà retirée")
    if r["etat"] != "CONFIRMEE" or r["expireLe"] < horloge.maintenant():
        raise HTTPException(410, "réservation expirée ou annulée")
    return R.vue_officine(r, db)


@router.post("/reservations/{rid}/cloturer")
def cloturer(rid: str, ph=Depends(securite.pharmacien_courant), db=Depends(get_db)):
    r = _reservation(db, rid)
    _de_mon_officine(r, ph)
    if r["etat"] == "CONFIRMEE" and r["expireLe"] < horloge.maintenant():
        raise HTTPException(410, "réservation expirée")
    r = R.terminer(db, rid, ("CONFIRMEE",), "RETIREE", retireeLe=horloge.maintenant())
    if not r:
        raise HTTPException(409, "la réservation n'est pas confirmée")
    return R.vue_officine(r, db)


@router.post("/reservations/{rid}/annuler-comptoir")
def annuler_au_comptoir(rid: str, m: Motif, ph=Depends(securite.pharmacien_courant), db=Depends(get_db)):
    """Ordonnance originale non conforme : annulation avec motif."""
    _de_mon_officine(_reservation(db, rid), ph)
    r = R.terminer(db, rid, ("CONFIRMEE",), "ANNULEE", motif=m.motif)
    if not r:
        raise HTTPException(409, "la réservation n'est pas confirmée")
    R.notifier_patient(db, r, f"Réservation annulée au comptoir : {m.motif}")
    return R.vue_officine(r, db)

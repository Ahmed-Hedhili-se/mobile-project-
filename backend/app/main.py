"""API RX Care.

Patient : chercher (texte, voix, ordonnance scannée), voir le stock des officines par niveau,
réserver 2 h avec un QR code, suivre un médicament en rupture.
Pharmacien : inscription vérifiée, logiciel en lecture seule, confirmer / refuser en 15 min,
scanner le QR au comptoir, pause aux heures de pointe.
"""
from contextlib import asynccontextmanager
from pathlib import Path

from bson import ObjectId
from fastapi import Depends, FastAPI, File, HTTPException, Query, Request, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from pymongo.database import Database

from . import alertes as al
from . import auth, logiciel_officine, ocr, pharmacien as ph, recherche as rc, reservations as rs
from . import horloge
from .auth import db_de, patient_connecte, pharmacien_connecte
from .db import connecter, initialiser
from .schemas import (
    DemandeCode,
    Inscription,
    LectureQr,
    Livraison,
    Logiciel,
    NouvelleAlerte,
    NouvelleReservation,
    NumeroOrdre,
    Ordonnance,
    Pause,
    ProfilOfficine,
    Refus,
    VerificationCode,
)
from .stock import synchroniser
from .zones import GOUVERNORATS


@asynccontextmanager
async def lifespan(app: FastAPI):
    app.state.db = connecter()
    initialiser(app.state.db)
    synchroniser(app.state.db, forcer=True)
    yield


app = FastAPI(title="RX Care API", version="0.3.0 (MVP)", lifespan=lifespan)

# Autorise l'application lancée dans Chrome (flutter run -d chrome) à appeler l'API en développement
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

Db = Depends(db_de)


# ------------------------------------------------------------------ général


@app.get("/")
def accueil(db: Database = Db):
    return {
        "service": "RX Care API",
        "statut": "en ligne",
        "medicaments": db.medicaments.count_documents({}),
        "pharmacies": db.pharmacies.count_documents({}),
        "ocr": ocr.ocr_disponible(),
        "documentation": "/docs",
        "application": "/app",
    }


@app.get("/api/zones")
def zones():
    return [
        {
            "code": code,
            "nom": g["nom"],
            "delegations": [{"code": d, "nom": v[0]} for d, v in g["delegations"].items()],
        }
        for code, g in GOUVERNORATS.items()
    ]


@app.get("/api/medicaments")
def medicaments(q: str = "", db: Database = Db):
    return rc.chercher_medicaments(db, q)


# ------------------------------------------------------------------ recherche


@app.get("/api/recherche")
def rechercher(
    medicament_id: str,
    delegation: str,
    niveau: int = Query(1, ge=1, le=4),
    garde: bool = False,
    db: Database = Db,
):
    return rc.rechercher(db, medicament_id, delegation, niveau, garde_seulement=garde)


@app.get("/api/garde")
def garde(delegation: str, niveau: int = Query(2, ge=1, le=4), db: Database = Db):
    return rc.pharmacies_de_garde(db, delegation, niveau)


# ------------------------------------------------------------------ ordonnance


@app.post("/api/ordonnances/lecture")
async def lire_ordonnance(image: UploadFile = File(...), db: Database = Db):
    contenu = await image.read()
    if len(contenu) > 12 * 1024 * 1024:
        raise HTTPException(413, "Image trop lourde (12 Mo maximum)")
    lignes = ocr.lire_lignes(contenu)
    trouves = ocr.interpreter(lignes, list(db.medicaments.find()))
    return {"lignes_lues": len(lignes), "medicaments": trouves}


@app.post("/api/ordonnances", status_code=201)
def confirmer_ordonnance(corps: Ordonnance, db: Database = Db):
    return rs.enregistrer_ordonnance(db, [ligne.model_dump() for ligne in corps.lignes])


@app.get("/api/ordonnances/{ordonnance_id}")
def lire_ordonnance_confirmee(ordonnance_id: str, db: Database = Db):
    return rs.ordonnance_publique(db, rs.trouver_ordonnance(db, ordonnance_id))


# ------------------------------------------------------------------ connexion patient


@app.post("/api/auth/code")
def demander_code(corps: DemandeCode, db: Database = Db):
    telephone = auth.normaliser_telephone(corps.telephone)
    if corps.role == "pharmacien" and db.pharmaciens.find_one({"telephone": telephone}) is None:
        raise HTTPException(404, "Aucune officine inscrite avec ce numéro")
    return auth.envoyer_code(db, telephone, corps.role)


@app.post("/api/auth/patient")
def connexion_patient(corps: VerificationCode, db: Database = Db):
    telephone = auth.normaliser_telephone(corps.telephone)
    auth.verifier_code(db, telephone, "patient", corps.code)
    u = db.utilisateurs.find_one_and_update(
        {"telephone": telephone},
        {"$set": {"langue": corps.langue}, "$setOnInsert": {"cree_le": horloge.maintenant()}},
        upsert=True,
        return_document=True,
    )
    return {
        "jeton": auth.ouvrir_session(db, "patient", str(u["_id"])),
        "telephone": auth.masquer_telephone(telephone),
    }


@app.get("/api/moi")
def moi_patient(u: dict = Depends(patient_connecte)):
    return {"telephone": auth.masquer_telephone(u["telephone"]), "langue": u.get("langue", "fr")}


# ------------------------------------------------------------------ réservations (patient)


@app.post("/api/reservations", status_code=201)
def reserver(corps: NouvelleReservation, u: dict = Depends(patient_connecte), db: Database = Db):
    return rs.reserver(db, u, corps.model_dump())


@app.get("/api/reservations")
def mes_reservations(u: dict = Depends(patient_connecte), db: Database = Db):
    return rs.mes_reservations(db, u)


@app.get("/api/reservations/{reservation_id}")
def ma_reservation(reservation_id: str, u: dict = Depends(patient_connecte), db: Database = Db):
    return rs.reservation_publique(db, rs.reservation_du_patient(db, u, reservation_id), pour="patient")


@app.post("/api/reservations/{reservation_id}/annuler")
def annuler(reservation_id: str, u: dict = Depends(patient_connecte), db: Database = Db):
    return rs.annuler(db, u, reservation_id)


@app.post("/api/reservations/{reservation_id}/recupere")
def recupere(reservation_id: str, u: dict = Depends(patient_connecte), db: Database = Db):
    return rs.recupere_par_patient(db, u, reservation_id)


@app.get("/api/reservations/{reservation_id}/alternatives")
def alternatives(reservation_id: str, u: dict = Depends(patient_connecte), db: Database = Db):
    return rc.alternatives(db, rs.reservation_du_patient(db, u, reservation_id))


# ------------------------------------------------------------------ alertes et notifications


@app.post("/api/alertes", status_code=201)
def suivre(corps: NouvelleAlerte, u: dict = Depends(patient_connecte), db: Database = Db):
    rc.verifier_zone(corps.delegation, corps.niveau)
    return al.creer_alerte(db, u, corps.medicament_id, corps.delegation, corps.niveau, corps.profil_id, corps.profil_nom)


@app.get("/api/alertes")
def mes_alertes(u: dict = Depends(patient_connecte), db: Database = Db):
    return al.alertes(db, u)


@app.delete("/api/alertes/{alerte_id}", status_code=204)
def ne_plus_suivre(alerte_id: str, u: dict = Depends(patient_connecte), db: Database = Db):
    al.supprimer_alerte(db, u, alerte_id)


@app.get("/api/notifications")
def notifications(u: dict = Depends(patient_connecte), db: Database = Db):
    rs.mettre_a_jour_statuts(db)
    synchroniser(db)
    return al.notifications(db, u)


@app.post("/api/notifications/lues", status_code=204)
def notifications_lues(u: dict = Depends(patient_connecte), db: Database = Db):
    al.marquer_lues(db, u)


# ------------------------------------------------------------------ pharmacien


@app.post("/api/pharmaciens/verifier-ordre")
def verifier_ordre(corps: NumeroOrdre, db: Database = Db):
    return ph.verifier_ordre(db, corps.numero_ordre)


@app.post("/api/pharmaciens/inscription", status_code=201)
def inscription(corps: Inscription, db: Database = Db):
    return ph.inscrire(db, corps.numero_ordre, corps.telephone, corps.code)


@app.post("/api/auth/pharmacien")
def connexion_pharmacien(corps: VerificationCode, db: Database = Db):
    return ph.connecter(db, corps.telephone, corps.code)


@app.get("/api/pharmacien/moi")
def pharmacien_moi(p: dict = Depends(pharmacien_connecte), db: Database = Db):
    return ph.moi(db, p)


@app.put("/api/pharmacien/pause")
def pause(corps: Pause, p: dict = Depends(pharmacien_connecte), db: Database = Db):
    return ph.mettre_en_pause(db, p, corps.en_pause)


@app.put("/api/pharmacien/profil")
def profil_officine(corps: ProfilOfficine, p: dict = Depends(pharmacien_connecte), db: Database = Db):
    return ph.modifier_profil(db, p, corps.model_dump(exclude_none=True))


@app.get("/api/pharmacien/logiciels")
def logiciels_connus():
    return logiciel_officine.LOGICIELS_CONNUS


@app.post("/api/pharmacien/logiciel")
def brancher_logiciel(corps: Logiciel, p: dict = Depends(pharmacien_connecte), db: Database = Db):
    return ph.brancher_logiciel(db, p, corps.nom, corps.cle)


@app.post("/api/pharmacien/synchroniser")
def synchroniser_officine(p: dict = Depends(pharmacien_connecte), db: Database = Db):
    return ph.synchroniser_officine(db, p)


@app.get("/api/pharmacien/reservations")
def reservations_officine(p: dict = Depends(pharmacien_connecte), db: Database = Db):
    return rs.reservations_officine(db, p)


@app.post("/api/pharmacien/reservations/{reservation_id}/confirmer")
def confirmer(reservation_id: str, p: dict = Depends(pharmacien_connecte), db: Database = Db):
    return rs.confirmer(db, p, reservation_id)


@app.post("/api/pharmacien/reservations/{reservation_id}/refuser")
def refuser(reservation_id: str, corps: Refus, p: dict = Depends(pharmacien_connecte), db: Database = Db):
    return rs.refuser(db, p, reservation_id, corps.motif)


@app.post("/api/pharmacien/qr")
def lire_qr(corps: LectureQr, p: dict = Depends(pharmacien_connecte), db: Database = Db):
    return rs.lire_qr(db, p, corps.contenu)


@app.post("/api/pharmacien/reservations/{reservation_id}/remettre")
def remettre(reservation_id: str, p: dict = Depends(pharmacien_connecte), db: Database = Db):
    return rs.remettre(db, p, reservation_id)


# ------------------------------------------------------------------ démonstration


@app.get("/api/demo/pharmaciens")
def comptes_demo(delegation: str | None = None, db: Database = Db):
    """Comptes de démonstration (téléphone des officines) : à retirer en production."""
    filtre = {"delegation": delegation} if delegation else {}
    ids = {p["_id"]: p for p in db.pharmacies.find(filtre)}
    return [
        {"telephone": x["telephone"], "pharmacie": ids[x["pharmacie_id"]]["nom"], "adresse": ids[x["pharmacie_id"]]["adresse"]}
        for x in db.pharmaciens.find({"pharmacie_id": {"$in": list(ids)}}).sort("pharmacie_id")
    ]


@app.get("/api/demo/inscription")
def numeros_demo_inscription(db: Database = Db):
    """Numéros de l'Ordre sans compte, pour essayer l'inscription."""
    inscrits = {x["numero_ordre"] for x in db.pharmaciens.find({}, {"numero_ordre": 1})}
    return [
        {"numero_ordre": o["_id"], "titulaire": o["nom"], "pharmacie_id": o["pharmacie_id"]}
        for o in db.ordre.find().sort("_id")
        if o["_id"] not in inscrits
    ]


@app.post("/api/demo/livraison", status_code=201)
def livraison_demo(corps: Livraison, db: Database = Db):
    """Simule une livraison saisie dans le logiciel de l'officine, puis relit le stock."""
    if db.pharmacies.find_one({"_id": corps.pharmacie_id}) is None:
        raise HTTPException(404, "Pharmacie inconnue")
    logiciel_officine.enregistrer_livraison(db, corps.pharmacie_id, corps.medicament_id, corps.quantite)
    synchroniser(db, forcer=True)
    return {"ok": True}


# ------------------------------------------------------------------ application web


# Si la version web de l'application a été compilée (flutter build web --base-href /app/),
# l'API la sert aussi : http://localhost:8000/app (même adresse que l'API, aucun réglage CORS).
WEB = Path(__file__).resolve().parents[2] / "rx_care" / "build" / "web"
if WEB.is_dir():
    app.mount("/app", StaticFiles(directory=WEB, html=True), name="app")

__all__ = ["app", "ObjectId", "Request"]

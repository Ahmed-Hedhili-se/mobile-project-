"""API RX Care.

Patient : s'inscrire, se connecter, chercher (texte, voix, ordonnance scannée) sans compte,
réserver avec un QR code valable 2 h, suivre un médicament en rupture.
Pharmacien : inscrire son officine, logiciel en lecture seule, confirmer / refuser en 15 min,
scanner le QR au comptoir, pause aux heures de pointe.
Horloge système : délais chaque minute, stock toutes les 5 min.
"""
import asyncio
import logging
import os
from contextlib import asynccontextmanager, suppress
from pathlib import Path

from fastapi import Depends, FastAPI, File, Header, HTTPException, Query, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from pymongo.database import Database

from . import alertes as al
from . import auth, logiciel_officine, ocr, pharmacien as ph, recherche as rc, reservations as rs
from . import horloge
from .auth import appareil, db_de, patient_connecte, patient_facultatif, pharmacien_connecte
from .db import connecter, initialiser
from .seed_data import MOT_DE_PASSE_DEMO
from .schemas import (
    Connexion,
    DemandeCode,
    Inscription,
    LectureQr,
    Livraison,
    Logiciel,
    NouvelleAlerte,
    NouveauCompte,
    NouvelleReservation,
    NumeroOrdre,
    Ordonnance,
    Panne,
    Pause,
    ProfilOfficine,
    Refus,
    VerificationCode,
)
from .stock import synchroniser
from .zones import GOUVERNORATS


# « Horloge système » des diagrammes : désactivable (tests) avec RXCARE_HORLOGE=0
INTERVALLE_HORLOGE_S = 60


def tic(db: Database) -> None:
    rs.mettre_a_jour_statuts(db)  # DS8 : chaque minute
    synchroniser(db)  # DS7 : ne relit les logiciels que toutes les 5 min


async def horloge_systeme(db: Database) -> None:
    while True:
        await asyncio.sleep(INTERVALLE_HORLOGE_S)
        try:
            await asyncio.to_thread(tic, db)
        except Exception:  # l'horloge ne doit jamais s'arrêter
            logging.getLogger("rxcare").exception("Erreur de l'horloge système")


@asynccontextmanager
async def lifespan(app: FastAPI):
    app.state.db = connecter()
    initialiser(app.state.db)
    synchroniser(app.state.db, forcer=True)
    tache = None
    if os.getenv("RXCARE_HORLOGE", "1") != "0":
        tache = asyncio.create_task(horloge_systeme(app.state.db))
    yield
    if tache:
        tache.cancel()
        with suppress(asyncio.CancelledError):
            await tache


app = FastAPI(title="RX Care API", version="0.5.0", lifespan=lifespan)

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


@app.get("/api/recherche/ordonnance")
def rechercher_ordonnance(
    medicament_id: list[str] = Query(...),
    delegation: str = Query(...),
    niveau: int = Query(1, ge=1, le=4),
    db: Database = Db,
):
    return rc.rechercher_plusieurs(db, medicament_id, delegation, niveau)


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
def confirmer_ordonnance(corps: Ordonnance, u: dict | None = Depends(patient_facultatif), db: Database = Db):
    return rs.enregistrer_ordonnance(db, [ligne.model_dump() for ligne in corps.lignes], u)


@app.get("/api/ordonnances/{ordonnance_id}")
def lire_ordonnance_confirmee(ordonnance_id: str, db: Database = Db):
    return rs.ordonnance_publique(db, rs.trouver_ordonnance(db, ordonnance_id))


# ------------------------------------------------------------------ comptes (DS1, DS2)


def _session_patient(db: Database, u: dict) -> dict:
    return {
        "jeton": auth.ouvrir_session(db, "patient", str(u["_id"])),
        "prenom": u["prenom"],
        "telephone": auth.masquer_telephone(u["telephone"]),
    }


@app.post("/api/auth/code")
def demander_code(corps: DemandeCode, db: Database = Db):
    return auth.envoyer_code(db, auth.normaliser_telephone(corps.telephone))


@app.post("/api/auth/code/verifier")
def verifier_code(corps: VerificationCode, db: Database = Db):
    telephone = auth.normaliser_telephone(corps.telephone)
    return {"verification": auth.verifier_code(db, telephone, corps.code)}


@app.post("/api/auth/inscription", status_code=201)
def creer_compte(corps: NouveauCompte, db: Database = Db):
    u = auth.creer_patient(
        db,
        auth.normaliser_telephone(corps.telephone),
        corps.verification,
        corps.prenom,
        corps.mot_de_passe,
        corps.langue,
    )
    return _session_patient(db, u)


@app.post("/api/auth/connexion")
def se_connecter(corps: Connexion, db: Database = Db):
    if corps.role == "pharmacien":
        return ph.connecter(db, corps.identifiant, corps.mot_de_passe)
    return _session_patient(db, auth.authentifier(db, "patient", corps.identifiant, corps.mot_de_passe))


@app.post("/api/auth/deconnexion", status_code=204)
def se_deconnecter(authorization: str | None = Header(default=None), db: Database = Db):
    auth.fermer_session(db, authorization)


@app.get("/api/moi")
def moi_patient(u: dict = Depends(patient_connecte)):
    return {
        "prenom": u["prenom"],
        "telephone": auth.masquer_telephone(u["telephone"]),
        "langue": u.get("langue", "fr"),
    }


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


@app.get("/api/reservations/{reservation_id}/alternatives")
def alternatives(reservation_id: str, u: dict = Depends(patient_connecte), db: Database = Db):
    return rc.alternatives(db, rs.reservation_du_patient(db, u, reservation_id))


# ------------------------------------------------------------------ alertes et notifications


def proprietaire(
    u: dict | None = Depends(patient_facultatif), jeton: str | None = Depends(appareil)
) -> dict:
    """Le compte connecté et/ou cet appareil : suffisant pour les alertes, sans compte obligatoire."""
    return al.proprietaire(u, jeton)


@app.post("/api/alertes", status_code=201)
def suivre(
    corps: NouvelleAlerte,
    u: dict | None = Depends(patient_facultatif),
    jeton: str | None = Depends(appareil),
    db: Database = Db,
):
    rc.verifier_zone(corps.delegation, corps.niveau)
    return al.creer_alerte(db, u, jeton, corps.model_dump())


@app.get("/api/alertes")
def mes_alertes(filtre: dict = Depends(proprietaire), db: Database = Db):
    return al.alertes(db, filtre)


@app.delete("/api/alertes/{alerte_id}", status_code=204)
def ne_plus_suivre(alerte_id: str, filtre: dict = Depends(proprietaire), db: Database = Db):
    al.supprimer_alerte(db, filtre, alerte_id)


@app.get("/api/notifications")
def notifications(filtre: dict = Depends(proprietaire), db: Database = Db):
    rs.mettre_a_jour_statuts(db)
    synchroniser(db)
    return al.notifications(db, filtre)


@app.post("/api/notifications/lues", status_code=204)
def notifications_lues(filtre: dict = Depends(proprietaire), db: Database = Db):
    al.marquer_lues(db, filtre)


# ------------------------------------------------------------------ pharmacien


@app.post("/api/pharmaciens/verifier-ordre")
def verifier_ordre(corps: NumeroOrdre, db: Database = Db):
    return ph.verifier_ordre(db, corps.numero_ordre)


@app.post("/api/pharmaciens/inscription", status_code=201)
def inscription(corps: Inscription, db: Database = Db):
    return ph.inscrire(db, corps.model_dump())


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
    return rs.verifier_qr(db, p, corps.contenu)


@app.get("/api/pharmacien/notifications")
def notifications_officine(p: dict = Depends(pharmacien_connecte), db: Database = Db):
    return al.notifications(db, {"pharmacien_id": p["_id"]})


@app.post("/api/pharmacien/notifications/lues", status_code=204)
def notifications_officine_lues(p: dict = Depends(pharmacien_connecte), db: Database = Db):
    al.marquer_lues(db, {"pharmacien_id": p["_id"]})


# ------------------------------------------------------------------ démonstration


@app.get("/api/demo/pharmaciens")
def comptes_demo(delegation: str | None = None, db: Database = Db):
    """Comptes de démonstration : à retirer en production."""
    filtre = {"delegation": delegation} if delegation else {}
    ids = {p["_id"]: p for p in db.pharmacies.find({**filtre, "etat": "active"})}
    return [
        {
            "email": x["email"],
            "mot_de_passe": MOT_DE_PASSE_DEMO,
            "pharmacie": ids[x["pharmacie_id"]]["nom"],
            "adresse": ids[x["pharmacie_id"]]["adresse"],
        }
        for x in db.pharmaciens.find(
            {"pharmacie_id": {"$in": list(ids)}, "email": {"$regex": r"@demo\.rxcare\.tn$"}}
        ).sort("numero_ordre")
    ]


@app.get("/api/demo/inscription")
def numeros_demo_inscription(db: Database = Db):
    """Numéros de l'Ordre sans officine active, pour essayer l'inscription."""
    actives = {p["_id"] for p in db.pharmacies.find({"etat": "active"}, {"_id": 1})}
    return [
        {"numero_ordre": o["_id"], "titulaire": o["nom"], "pharmacie_id": o["pharmacie_id"]}
        for o in db.ordre.find().sort("_id")
        if o["pharmacie_id"] not in actives
    ]


@app.post("/api/demo/panne")
def panne_demo(corps: Panne, db: Database = Db):
    """Simule une API de logiciel injoignable (DS7) : le dernier stock est conservé."""
    logiciel_officine.simuler_panne(db, corps.pharmacie_id, corps.en_panne)
    return {"ok": True}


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

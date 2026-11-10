"""API RX Care — MVP.

Patient : chercher un médicament, envoyer une demande, suivre le tableau des disponibilités, élargir la zone.
Pharmacien : voir les demandes de sa zone, répondre en un geste, gérer ses disponibilités.
"""
import re
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, Query, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from . import services as s
from .db import connecter, initialiser
from .schemas import DemandeCreation, Disponibilite, Reponse
from .seed_data import normaliser
from .zones import GOUVERNORATS


@asynccontextmanager
async def lifespan(app: FastAPI):
    app.state.db = connecter()
    initialiser(app.state.db)
    yield


app = FastAPI(title="RX Care API", version="0.2.0 (MVP)", lifespan=lifespan)

# Autorise l'application lancée dans Chrome (flutter run -d chrome) à appeler l'API en développement
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])


def db_de(request: Request):
    return request.app.state.db


# ------------------------------------------------------------------ général


@app.get("/", tags=["Général"])
def accueil(request: Request):
    db = db_de(request)
    return {
        "service": "RX Care API",
        "statut": "en ligne",
        "medicaments": db.medicaments.count_documents({}),
        "pharmacies": db.pharmacies.count_documents({}),
    }


@app.get("/api/zones", tags=["Catalogue"])
def zones():
    """Gouvernorats et délégations couverts par le pilote."""
    return [
        {
            "code": code,
            "nom": g["nom"],
            "delegations": [{"code": c, "nom": nom} for c, (nom, _, _) in g["delegations"].items()],
        }
        for code, g in GOUVERNORATS.items()
    ]


@app.get("/api/medicaments", tags=["Catalogue"])
def medicaments(request: Request, q: str = Query("", description="Début ou partie du nom")):
    """Recherche dans le catalogue, sans tenir compte des accents ni des majuscules."""
    filtre = {"recherche": {"$regex": re.escape(normaliser(q.strip()))}} if q.strip() else {}
    docs = db_de(request).medicaments.find(filtre).sort([("nom", 1), ("dosage", 1)]).limit(30)
    return [s.medicament_public(m) for m in docs]


@app.get("/api/pharmacies", tags=["Catalogue"])
def pharmacies(request: Request, delegation: str | None = None, gouvernorat: str | None = None):
    filtre = {}
    if delegation:
        filtre["delegation"] = delegation
    if gouvernorat:
        filtre["gouvernorat"] = gouvernorat
    docs = db_de(request).pharmacies.find(filtre).sort([("delegation", 1), ("nom", 1)])
    return [s.pharmacie_publique(p) for p in docs]


# ------------------------------------------------------------------ patient


@app.post("/api/demandes", status_code=201, tags=["Patient"])
def creer_demande(corps: DemandeCreation, request: Request):
    """Envoie une demande aux pharmacies de la délégation du patient (aucune donnée personnelle enregistrée)."""
    db = db_de(request)
    demande = s.creer_demande(db, corps.medicament_id, corps.delegation)
    return s.detail_demande(db, demande)


@app.get("/api/demandes/{demande_id}", tags=["Patient"])
def suivre_demande(demande_id: str, request: Request):
    """État de la demande et tableau des pharmacies qui ont le médicament (rafraîchi par l'application)."""
    db = db_de(request)
    return s.detail_demande(db, s.trouver_demande(db, demande_id))


@app.post("/api/demandes/{demande_id}/elargir", tags=["Patient"])
def elargir(demande_id: str, request: Request):
    """Délégation → gouvernorat → gouvernorats voisins → toute la Tunisie."""
    db = db_de(request)
    demande = s.elargir_demande(db, s.trouver_demande(db, demande_id))
    return s.detail_demande(db, demande)


# ------------------------------------------------------------------ pharmacien


@app.get("/api/pharmacies/{pharmacie_id}", tags=["Pharmacien"])
def pharmacie(pharmacie_id: str, request: Request):
    return s.pharmacie_publique(s.trouver_pharmacie(db_de(request), pharmacie_id))


@app.get("/api/pharmacies/{pharmacie_id}/demandes", tags=["Pharmacien"])
def demandes_recues(pharmacie_id: str, request: Request):
    """Médicaments demandés dans la zone de la pharmacie, en attente de sa réponse."""
    db = db_de(request)
    return s.demandes_en_attente(db, s.trouver_pharmacie(db, pharmacie_id))


@app.post("/api/pharmacies/{pharmacie_id}/reponses", tags=["Pharmacien"])
def repondre(pharmacie_id: str, corps: Reponse, request: Request):
    """Réponse en un geste : disponible, partiel ou non."""
    db = db_de(request)
    n = s.repondre(db, s.trouver_pharmacie(db, pharmacie_id), corps.medicament_id, corps.statut)
    return {"ok": True, "demandes_mises_a_jour": n}


@app.get("/api/pharmacies/{pharmacie_id}/disponibilites", tags=["Pharmacien"])
def mes_disponibilites(pharmacie_id: str, request: Request):
    db = db_de(request)
    s.trouver_pharmacie(db, pharmacie_id)
    return s.disponibilites_pharmacie(db, pharmacie_id)


@app.put("/api/pharmacies/{pharmacie_id}/disponibilites/{medicament_id}", tags=["Pharmacien"])
def reconfirmer(pharmacie_id: str, medicament_id: str, corps: Disponibilite, request: Request):
    """Publie ou reconfirme une disponibilité : elle reste visible 48 h de plus."""
    db = db_de(request)
    ph = s.trouver_pharmacie(db, pharmacie_id)
    s.trouver_medicament(db, medicament_id)
    s.publier_disponibilite(db, ph, medicament_id, corps.statut)
    return {"ok": True}


@app.delete("/api/pharmacies/{pharmacie_id}/disponibilites/{medicament_id}", tags=["Pharmacien"])
def plus_disponible(pharmacie_id: str, medicament_id: str, request: Request):
    """« Plus disponible » : la pharmacie disparaît immédiatement du tableau des patients."""
    db = db_de(request)
    s.trouver_pharmacie(db, pharmacie_id)
    supprime = db.disponibilites.delete_one({"pharmacie_id": pharmacie_id, "medicament_id": medicament_id}).deleted_count
    return {"ok": True, "supprime": bool(supprime)}


# ------------------------------------------------------------------ application web

# Si la version web de l'application a été compilée (flutter build web --base-href /app/),
# l'API la sert aussi : http://localhost:8000/app (même adresse que l'API, aucun réglage CORS).
WEB = Path(__file__).resolve().parents[2] / "rx_care" / "build" / "web"
if WEB.is_dir():
    app.mount("/app", StaticFiles(directory=WEB, html=True), name="app")

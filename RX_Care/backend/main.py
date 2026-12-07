"""API RX Care.

Semaine 1 : vérifie que toute la chaîne fonctionne
(application Flutter -> API FastAPI -> base MongoDB).
Semaine 4 : routes tirées des diagrammes de séquence DS1 à DS6 (dossier rxcare/).

Lancer : uvicorn main:app --reload    puis ouvrir http://127.0.0.1:8000/docs
"""
from datetime import datetime, timezone

from fastapi import FastAPI

from rxcare.app import brancher, cycle_de_vie
from rxcare.db import get_db

db = get_db()

app = FastAPI(title="RX Care API", version="0.4.0", lifespan=cycle_de_vie)
brancher(app)


@app.get("/")
def accueil():
    """Indique que l'API est en ligne."""
    return {"service": "RX Care API", "statut": "en ligne"}


@app.post("/api/test-connexion")
def test_connexion():
    """Écrit un document de test dans MongoDB et renvoie le total."""
    document = {
        "message": "Premier lancement de RX Care",
        "date": datetime.now(timezone.utc),
    }
    resultat = db.test_connexion.insert_one(document)
    total = db.test_connexion.count_documents({})
    return {"ok": True, "id": str(resultat.inserted_id), "total": total}


@app.get("/api/test-connexion")
def lister_tests():
    """Liste les documents de test enregistrés (du plus récent au plus ancien)."""
    documents = db.test_connexion.find().sort("date", -1).limit(10)
    return [
        {"id": str(d["_id"]), "message": d["message"], "date": d["date"].isoformat()}
        for d in documents
    ]

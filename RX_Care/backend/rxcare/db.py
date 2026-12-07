"""Connexion MongoDB et index (les index viennent des requêtes des diagrammes de séquence)."""
from pymongo import ASCENDING, MongoClient

from . import config

_client = None


def get_db():
    """Dépendance FastAPI : renvoie la base. Les tests la remplacent par une base mongomock."""
    global _client
    if _client is None:
        _client = MongoClient(config.MONGO_URL, serverSelectionTimeoutMS=3000)
    return _client[config.NOM_BASE]


def creer_index(db):
    db.patients.create_index("telephone", unique=True)
    db.pharmaciens.create_index("email", unique=True)
    db.pharmaciens.create_index("numeroOrdre", unique=True)
    db.medicaments.create_index("codeProduit", unique=True)
    db.stocks.create_index([("officineId", ASCENDING), ("medicamentId", ASCENDING)], unique=True)
    db.codes_sms.create_index("telephone", unique=True)
    db.reservations.create_index([("officineId", ASCENDING), ("etat", ASCENDING)])
    db.reservations.create_index([("patientId", ASCENDING), ("etat", ASCENDING)])
    db.reservations.create_index("codeQR", unique=True, sparse=True)
    db.reservations.create_index("expireLe")
    # une seule réservation active par patient et par médicament (verrou atomique)
    db.reservations_actives.create_index([("patientId", ASCENDING), ("medicamentId", ASCENDING)], unique=True)
    db.alertes.create_index([("medicamentId", ASCENDING), ("gouvernorat", ASCENDING), ("delegation", ASCENDING), ("active", ASCENDING)])
    db.recherches.create_index([("medicamentId", ASCENDING), ("date", ASCENDING)])
    try:  # index géographique : utile quand il y aura beaucoup d'officines ($nearSphere)
        db.officines.create_index([("position", "2dsphere")])
    except Exception:  # mongomock ne connaît pas 2dsphere
        pass

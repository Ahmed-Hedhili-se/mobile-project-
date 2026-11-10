"""Connexion MongoDB, index et chargement des données de démonstration."""
import os
from datetime import datetime, timezone

from pymongo import ASCENDING, DESCENDING, GEOSPHERE, MongoClient
from pymongo.database import Database

from .seed_data import documents_medicaments, documents_pharmacies

MONGO_URL = os.getenv("MONGO_URL", "mongodb://localhost:27017")
MONGO_DB = os.getenv("MONGO_DB", "rxcare")

# Durée de vie d'une demande et d'une disponibilité non reconfirmée
DUREE_VALIDITE_HEURES = 48


def maintenant() -> datetime:
    return datetime.now(timezone.utc)


def connecter() -> Database:
    client = MongoClient(MONGO_URL, serverSelectionTimeoutMS=3000, tz_aware=True)
    return client[MONGO_DB]


def creer_index(db: Database) -> None:
    db.medicaments.create_index([("recherche", ASCENDING)])
    db.pharmacies.create_index([("location", GEOSPHERE)])
    db.pharmacies.create_index([("delegation", ASCENDING)])
    db.pharmacies.create_index([("gouvernorat", ASCENDING)])
    # TTL : MongoDB supprime le document dès que `expire_le` est dépassé (vérification toutes les 60 s)
    db.demandes.create_index([("expire_le", ASCENDING)], expireAfterSeconds=0)
    db.demandes.create_index([("medicament_id", ASCENDING), ("maj_le", DESCENDING)])
    db.disponibilites.create_index([("expire_le", ASCENDING)], expireAfterSeconds=0)
    db.disponibilites.create_index([("location", GEOSPHERE)])
    db.disponibilites.create_index([("pharmacie_id", ASCENDING), ("medicament_id", ASCENDING)], unique=True)


def charger_donnees_demo(db: Database, reinitialiser: bool = False) -> None:
    """Charge le catalogue et les pharmacies de démonstration si la base est vide."""
    if reinitialiser:
        for nom in ("medicaments", "pharmacies", "demandes", "disponibilites"):
            db[nom].drop()
    if db.medicaments.count_documents({}) == 0:
        db.medicaments.insert_many(documents_medicaments())
    if db.pharmacies.count_documents({}) == 0:
        db.pharmacies.insert_many(documents_pharmacies())


def initialiser(db: Database) -> None:
    charger_donnees_demo(db)
    creer_index(db)

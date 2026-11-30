"""Connexion MongoDB, index et chargement des données de démonstration."""
import os

from pymongo import ASCENDING, DESCENDING, GEOSPHERE, MongoClient
from pymongo.database import Database

from .horloge import maintenant
from .seed_data import (
    documents_medicaments,
    documents_ordre,
    documents_pharmaciens,
    documents_pharmacies,
)

MONGO_URL = os.getenv("MONGO_URL", "mongodb://localhost:27017")
MONGO_DB = os.getenv("MONGO_DB", "rxcare")

COLLECTIONS = [
    "medicaments", "pharmacies", "ordre", "pharmaciens", "stocks", "simu_mouvements", "simu_pannes",
    "utilisateurs", "codes", "echecs", "sessions", "ordonnances", "reservations", "alertes",
    "notifications", "meta",
    # anciennes collections du premier MVP
    "demandes", "disponibilites",
]

__all__ = ["connecter", "initialiser", "charger_donnees_demo", "maintenant"]


def connecter() -> Database:
    client = MongoClient(MONGO_URL, serverSelectionTimeoutMS=3000, tz_aware=True)
    return client[MONGO_DB]


def creer_index(db: Database) -> None:
    db.medicaments.create_index([("recherche", ASCENDING)])
    db.pharmacies.create_index([("location", GEOSPHERE)])
    db.pharmacies.create_index([("delegation", ASCENDING)])
    db.pharmacies.create_index([("gouvernorat", ASCENDING)])
    db.pharmaciens.create_index([("email", ASCENDING)], unique=True)
    db.pharmaciens.create_index([("numero_ordre", ASCENDING)], unique=True)
    db.stocks.create_index([("pharmacie_id", ASCENDING), ("medicament_id", ASCENDING)], unique=True)
    db.stocks.create_index([("medicament_id", ASCENDING)])
    db.utilisateurs.create_index([("telephone", ASCENDING)], unique=True)
    # TTL : MongoDB supprime le document dès que `expire_le` est dépassé (vérification toutes les 60 s)
    db.echecs.create_index([("expire_le", ASCENDING)], expireAfterSeconds=0)
    db.codes.create_index([("expire_le", ASCENDING)], expireAfterSeconds=0)
    db.sessions.create_index([("expire_le", ASCENDING)], expireAfterSeconds=0)
    db.ordonnances.create_index([("expire_le", ASCENDING)], expireAfterSeconds=0)
    db.notifications.create_index([("expire_le", ASCENDING)], expireAfterSeconds=0)
    db.notifications.create_index([("utilisateur_id", ASCENDING), ("cree_le", DESCENDING)])
    # Le code QR n'existe qu'après la confirmation : index partiel
    db.reservations.create_index(
        [("code", ASCENDING)], unique=True, partialFilterExpression={"code": {"$type": "string"}}
    )
    db.reservations.create_index([("statut", ASCENDING), ("expire_le", ASCENDING)])
    db.notifications.create_index([("jeton_appareil", ASCENDING), ("cree_le", DESCENDING)])
    db.notifications.create_index([("pharmacien_id", ASCENDING), ("cree_le", DESCENDING)])
    db.reservations.create_index([("utilisateur_id", ASCENDING), ("cree_le", DESCENDING)])
    db.reservations.create_index([("pharmacie_id", ASCENDING), ("statut", ASCENDING)])
    db.reservations.create_index([("statut", ASCENDING)])
    db.alertes.create_index([("utilisateur_id", ASCENDING), ("active", ASCENDING)])


def charger_donnees_demo(db: Database, reinitialiser: bool = False) -> None:
    """Charge le catalogue, les officines, la liste de l'Ordre et les comptes de démonstration."""
    if reinitialiser:
        for nom in COLLECTIONS:
            db[nom].drop()
    # Ancien modèle (sans état d'officine ni mot de passe) : on repart sur des données propres
    if db.pharmacies.find_one({"etat": {"$exists": False}}):
        for nom in COLLECTIONS:
            db[nom].drop()
    if db.medicaments.count_documents({}) == 0:
        db.medicaments.insert_many(documents_medicaments())
    if db.pharmacies.count_documents({}) == 0:
        pharmacies = documents_pharmacies()
        db.pharmacies.insert_many(pharmacies)
        db.ordre.insert_many(documents_ordre(pharmacies))
        db.pharmaciens.insert_many(documents_pharmaciens(pharmacies))


def initialiser(db: Database) -> None:
    charger_donnees_demo(db)
    creer_index(db)

"""Données de démonstration : 5 médicaments et 2 officines (Raoued, El Ghazela).

python seed.py            ajoute les données si elles manquent
python seed.py --reset    vide d'abord la base rxcare
Les codes produit sont fictifs (préfixe 619 = Tunisie) : à remplacer par le référentiel réel.
"""
import sys

from rxcare import horloge, regles, securite
from rxcare.db import creer_index, get_db
from rxcare.routes.officines import verifier_officine

MEDICAMENTS = [
    ("med-glucophage-850", "6190000000011", "Glucophage", "metformine", "850 mg", "comprimé"),
    ("med-amlor-5", "6190000000028", "Amlor", "amlodipine", "5 mg", "gélule"),
    ("med-ventoline-100", "6190000000035", "Ventoline", "salbutamol", "100 µg", "aérosol"),
    ("med-doliprane-1000", "6190000000042", "Doliprane", "paracétamol", "1000 mg", "comprimé"),
    ("med-augmentin-1g", "6190000000059", "Augmentin", "amoxicilline + acide clavulanique", "1 g", "sachet"),
]

OFFICINES = [
    dict(_id="off-ben-salah", ph="ph-ben-salah", nom="Pharmacie Ben Salah", titulaire="Sami Ben Salah",
         email="sami.bensalah.rx@gmail.com", ordre="ORD-1042", adresse="Avenue de l'Environnement, Raoued",
         gouvernorat="Ariana", delegation="Raoued", lat=36.9436, lng=10.1826, cle="cle-ben-salah"),
    dict(_id="off-el-ghazela", ph="ph-el-ghazela", nom="Pharmacie El Ghazela", titulaire="Leila Trabelsi",
         email="leila.trabelsi.rx@gmail.com", ordre="ORD-2210", adresse="Rue Ibn Khaldoun, Cité El Ghazela, Ariana",
         gouvernorat="Ariana", delegation="Raoued", lat=36.8935, lng=10.1859, cle="cle-el-ghazela"),
]


def seed(db, mot_de_passe="motdepasse123"):
    creer_index(db)
    for _id, code, nom, mol, dos, forme in MEDICAMENTS:
        db.medicaments.update_one({"_id": _id}, {"$setOnInsert": {"codeProduit": code, "nomCommercial": nom,
                                                                 "molecule": mol, "dosage": dos, "forme": forme}}, upsert=True)
    for o in OFFICINES:
        if db.officines.find_one({"_id": o["_id"]}):
            continue
        db.pharmaciens.insert_one({"_id": o["ph"], "email": o["email"], "numeroOrdre": o["ordre"], "nom": o["titulaire"],
                                   "motDePasseHash": securite.hacher_mot_de_passe(mot_de_passe)})
        db.officines.insert_one({
            "_id": o["_id"], "pharmacienId": o["ph"], "nom": o["nom"], "adresse": o["adresse"],
            "gouvernorat": o["gouvernorat"], "delegation": o["delegation"],
            "position": {"type": "Point", "coordinates": [o["lng"], o["lat"]]},
            "horaires": [{"jourSemaine": j, "ouverture": "08:00", "fermeture": "20:00"} for j in range(1, 7)],
            "gardes": [], "etat": "EN_VERIFICATION", "enPause": False,
            "connexionLogiciel": {"nomLogiciel": "LogiPharm", "cleAPIChiffree": securite.chiffrer(o["cle"]), "derniereSynchro": None}})
        verifier_officine(db, o["_id"])  # même chemin que DS5 : identité, puis stock initial
    # patient de démonstration (connexion par SMS ; code fixe si RXCARE_CODE_DEMO est défini)
    db.patients.update_one({"telephone": regles.TELEPHONE_DEMO},
                           {"$setOnInsert": {"_id": "pat-demo", "prenom": "Amel", "langue": "fr",
                                             "creeLe": horloge.maintenant()}}, upsert=True)


if __name__ == "__main__":
    db = get_db()
    if "--reset" in sys.argv:
        db.client.drop_database(db.name)
    seed(db)
    print("officines :", [(o["nom"], o["etat"]) for o in db.officines.find()])
    print("connexion pharmacien : sami.bensalah.rx@gmail.com / motdepasse123")
    print("connexion patient    : 22418375 (Amel) ; code 123456 si le serveur est lancé avec RXCARE_CODE_DEMO=123456")

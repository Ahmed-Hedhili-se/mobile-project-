"""Remet la base à zéro avec les données de démonstration.

Usage : python -m app.reset
"""
from .db import charger_donnees_demo, connecter, creer_index

if __name__ == "__main__":
    db = connecter()
    charger_donnees_demo(db, reinitialiser=True)
    creer_index(db)
    print(f"Base « {db.name} » réinitialisée : "
          f"{db.medicaments.count_documents({})} médicaments, {db.pharmacies.count_documents({})} pharmacies.")

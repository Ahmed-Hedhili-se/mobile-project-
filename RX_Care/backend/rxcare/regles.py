"""Règles métier, au même endroit que dans les diagrammes (valeurs à ajuster en équipe)."""
from datetime import timedelta

# DS1 · code SMS
CODE_VALIDITE = timedelta(minutes=5)
CODE_ESSAIS_MAX = 5
CODE_DELAI_RENVOI = timedelta(seconds=60)

# Patient de démonstration créé par seed.py
TELEPHONE_DEMO = "+21620000000"

# DS3 / DS6 · délais de réservation
DELAI_REPONSE = timedelta(minutes=15)
DELAI_RETRAIT = timedelta(hours=2)

# DS3 · plafond quand la ligne ne vient pas d'une ordonnance scannée
QUANTITE_MAX_SANS_ORDONNANCE = 2

# DS2 · niveaux de stock affichés (calculés sur le stock disponible)
SEUIL_PEU_DE_STOCK = 3
RAYON_RECHERCHE_KM = 5.0
STOCK_ANCIEN_APRES = timedelta(minutes=30)

# DS6 · fréquences des tâches
PERIODE_SYNCHRO_S = 5 * 60
PERIODE_DELAIS_S = 60

ETATS_ACTIFS = ("EN_ATTENTE", "CONFIRMEE")

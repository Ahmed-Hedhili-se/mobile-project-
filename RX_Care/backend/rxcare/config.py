"""Configuration lue dans les variables d'environnement."""
import base64, hashlib, os

MONGO_URL = os.getenv("MONGO_URL", "mongodb://localhost:27017")
NOM_BASE = os.getenv("RXCARE_BASE", "rxcare")

# Secret de signature des jetons et du hachage des codes SMS. À changer en production.
SECRET = os.getenv("RXCARE_SECRET", "dev-secret-a-changer")

# Clé de chiffrement des clés API (Fernet, 32 octets en base64). Dérivée du secret en développement.
CLE_CHIFFREMENT = os.getenv("RXCARE_CLE_CHIFFREMENT") or base64.urlsafe_b64encode(
    hashlib.sha256(("chiffrement:" + SECRET).encode()).digest()).decode()

# Tâches planifiées (DS6) lancées au démarrage du serveur.
TACHES_ACTIVES = os.getenv("RXCARE_TACHES", "1") == "1"

# Démonstration : code SMS fixe (6 chiffres) pour le seul patient de démo (regles.TELEPHONE_DEMO).
# Désactivé si la variable est absente ; ne jamais la définir en production.
CODE_DEMO = os.getenv("RXCARE_CODE_DEMO") or None

# Dossier de l'API d'éditeur simulée : un fichier JSON par clé API.
DOSSIER_EDITEUR = os.getenv("RXCARE_EDITEUR", os.path.join(os.path.dirname(os.path.dirname(__file__)), "data", "editeur"))

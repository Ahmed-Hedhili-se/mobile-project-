"""Services externes simulés en développement : SMS, notifications push, API de l'éditeur, IA."""
import json, os

from . import config, horloge

# ---- Service SMS : affiché dans la console en développement (pas de SMS payant)
SMS_ENVOYES: list[tuple[str, str]] = []


def envoyer_sms(numero: str, message: str):
    SMS_ENVOYES.append((numero, message))
    print(f"[SMS simulé] {numero} : {message}")


# ---- Notifications push (FCM) : enregistrées en base et affichées
def notifier(db, destinataire: str, message: str, **donnees):
    db.notifications.insert_one({"destinataire": destinataire, "message": message, "donnees": donnees,
                                 "creeeLe": horloge.maintenant()})
    print(f"[Push simulé] {destinataire} : {message}")


# ---- API de l'éditeur du logiciel d'officine, en lecture seule (DS5, DS6)
class EditeurIndisponible(Exception):
    pass


class EditeurSimule:
    """Un fichier JSON par clé API dans data/editeur/<cle>.json :
    {"officine": {"nom", "adresse", "titulaire"}, "produits": [{"codeProduit", "quantite"}]}"""

    def __init__(self, dossier: str | None = None):
        self.dossier = dossier or config.DOSSIER_EDITEUR

    def _lire(self, cle_api: str) -> dict:
        chemin = os.path.join(self.dossier, os.path.basename(cle_api) + ".json")
        if not os.path.exists(chemin):
            raise KeyError("clé API inconnue")
        with open(chemin, encoding="utf-8") as f:
            data = json.load(f)
        if data.get("indisponible"):
            raise EditeurIndisponible()
        return data

    def lire_identite(self, cle_api: str) -> dict:
        return self._lire(cle_api)["officine"]

    def lire_stock(self, cle_api: str) -> list[dict]:
        return self._lire(cle_api)["produits"]


# ---- Service IA de lecture d'ordonnance (simulé)
def lire_ordonnance(photo: bytes) -> list[dict]:
    """Renvoie les lignes lues. La photo n'est jamais écrite sur disque ni en base."""
    return [
        {"medicament": "Glucophage", "dosage": "850 mg", "quantite": 2, "confiance": 0.96},
        {"medicament": "Amlor", "dosage": "5 mg", "quantite": 1, "confiance": 0.91},
        {"medicament": "Ventoline", "dosage": "100 µg", "quantite": 1, "confiance": 0.58},
    ]

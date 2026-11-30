"""Simulateur du logiciel de gestion de l'officine (projet : la vraie connexion n'existe pas encore).

RX Care ne fait que LIRE ce stock (API en lecture seule). Le simulateur garde sa propre collection
`simu_mouvements` : les ventes que le pharmacien saisit lui-même dans son logiciel et les livraisons
reçues. RX Care n'écrit jamais dedans, sauf pour imiter le geste du pharmacien dans la démo
(voir `enregistrer_mise_de_cote`).
"""
import random

from pymongo.database import Database

from . import horloge

# Médicaments en tension : probabilité qu'une officine soit en rupture
RARETE = {
    "insuline-glargine-100": 0.82,
    "levothyroxine-50": 0.78,
    "levothyroxine-100": 0.55,
    "enoxaparine-4000": 0.7,
    "salbutamol-100": 0.6,
    "carbamazepine-200": 0.6,
    "amoxicilline-clavulanique": 0.5,
    "valproate-500": 0.5,
}
RUPTURE_PAR_DEFAUT = 0.18

LOGICIELS_CONNUS = ["Officine Pro", "PharmaGest TN", "Sigma Pharma", "Autre logiciel"]


def stock_initial(pharmacie_id: str, medicament_id: str) -> int:
    r = random.Random(f"{pharmacie_id}|{medicament_id}")
    if r.random() < RARETE.get(medicament_id, RUPTURE_PAR_DEFAUT):
        return 0
    if r.random() < 0.3:
        return r.randint(1, 2)
    return r.randint(3, 24)


def cle_valide(cle: str) -> bool:
    """Une clé de démonstration en lecture seule commence par « RO- » (read only)."""
    return cle.strip().upper().startswith("RO-") and len(cle.strip()) >= 6


class ErreurLogiciel(Exception):
    pass


class CleInvalide(ErreurLogiciel):
    pass


class LogicielInjoignable(ErreurLogiciel):
    pass


def simuler_panne(db: Database, pharmacie_id: str, en_panne: bool) -> None:
    """Démo : rend l'API du logiciel injoignable (ou la rétablit)."""
    if en_panne:
        db.simu_pannes.update_one({"_id": pharmacie_id}, {"$set": {"le": horloge.maintenant()}}, upsert=True)
    else:
        db.simu_pannes.delete_one({"_id": pharmacie_id})


def lire_stock(db: Database, pharmacie_id: str, medicaments: list[str], cle: str) -> dict[str, int]:
    """Ce que renverrait l'API du logiciel : quantité en stock par médicament."""
    if db.simu_pannes.find_one({"_id": pharmacie_id}):
        raise LogicielInjoignable(pharmacie_id)
    if not cle_valide(cle):
        raise CleInvalide(pharmacie_id)
    mouvements: dict[str, int] = {}
    for m in db.simu_mouvements.find({"pharmacie_id": pharmacie_id}):
        mouvements[m["medicament_id"]] = mouvements.get(m["medicament_id"], 0) + m["quantite"]
    return {
        med: max(0, stock_initial(pharmacie_id, med) + mouvements.get(med, 0))
        for med in medicaments
    }


def _mouvement(db: Database, pharmacie_id: str, medicament_id: str, quantite: int, type_: str) -> None:
    db.simu_mouvements.insert_one(
        {
            "pharmacie_id": pharmacie_id,
            "medicament_id": medicament_id,
            "quantite": quantite,
            "type": type_,
            "le": horloge.maintenant(),
        }
    )


def enregistrer_mise_de_cote(db: Database, pharmacie_id: str, medicament_id: str, quantite: int) -> None:
    """En confirmant, le pharmacien met les boîtes de côté et les retire de son logiciel (imité)."""
    _mouvement(db, pharmacie_id, medicament_id, -quantite, "mise_de_cote")


def enregistrer_remise_en_stock(db: Database, pharmacie_id: str, medicament_id: str, quantite: int) -> None:
    """Réservation confirmée puis expirée ou annulée : les boîtes reviennent en rayon (imité)."""
    _mouvement(db, pharmacie_id, medicament_id, quantite, "remise_en_stock")


def enregistrer_livraison(db: Database, pharmacie_id: str, medicament_id: str, quantite: int) -> None:
    """Livraison du grossiste saisie dans le logiciel (sert à tester l'alerte « de retour en stock »)."""
    db.simu_mouvements.insert_one(
        {
            "pharmacie_id": pharmacie_id,
            "medicament_id": medicament_id,
            "quantite": quantite,
            "type": "livraison",
            "le": horloge.maintenant(),
        }
    )

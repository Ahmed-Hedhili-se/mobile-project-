"""Stock affiché = stock lu − réservations EN_ATTENTE et CONFIRMÉE (point bloquant 2)."""
from . import horloge, regles


def disponible(stock: dict | None) -> int:
    if not stock or stock.get("masque"):  # retiré de l'affichage par le pharmacien
        return 0
    return max(0, stock.get("quantite", 0) - stock.get("quantiteReservee", 0))


def niveau(dispo: int) -> str:
    if dispo <= 0:
        return "RUPTURE"
    if dispo <= regles.SEUIL_PEU_DE_STOCK:
        return "PEU_DE_STOCK"
    return "DISPONIBLE"


def _reserver_une(db, officine_id: str, medicament_id: str, quantite: int) -> bool:
    """Opération conditionnelle : n'incrémente que s'il reste assez de stock disponible.
    Deux patients qui visent la dernière boîte : le second voit sa mise à jour refusée."""
    for _ in range(3):  # la synchro peut changer `quantite` entre la lecture et l'écriture
        s = db.stocks.find_one({"officineId": officine_id, "medicamentId": medicament_id})
        if disponible(s) < quantite:
            return False
        r = db.stocks.update_one(
            {"_id": s["_id"], "quantite": s["quantite"], "quantiteReservee": {"$lte": s["quantite"] - quantite}},
            {"$inc": {"quantiteReservee": quantite}})
        if r.modified_count == 1:
            return True
    return False


def reserver(db, officine_id: str, lignes: list[dict]) -> str | None:
    """Réserve toutes les lignes ou aucune. Renvoie l'id du médicament en rupture, sinon None.
    (Avec MongoDB en replica set, une transaction peut remplacer la compensation.)"""
    faites = []
    for l in lignes:
        if not _reserver_une(db, officine_id, l["medicamentId"], l["quantite"]):
            liberer(db, officine_id, faites)
            return l["medicamentId"]
        faites.append(l)
    return None


def liberer(db, officine_id: str, lignes: list[dict]):
    for l in lignes:
        db.stocks.update_one({"officineId": officine_id, "medicamentId": l["medicamentId"]},
                             {"$inc": {"quantiteReservee": -l["quantite"]}})


def mettre_a_jour(db, officine_id: str, medicament_id: str, quantite: int):
    """Synchronisation (DS6) : remplace la quantité lue, garde la quantité réservée."""
    db.stocks.update_one({"officineId": officine_id, "medicamentId": medicament_id},
                         {"$set": {"quantite": quantite, "misAJourLe": horloge.maintenant()},
                          "$setOnInsert": {"quantiteReservee": 0}}, upsert=True)

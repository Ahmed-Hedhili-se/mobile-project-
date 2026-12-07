"""Cycle de vie d'une réservation (diagramme d'états).

Chaque transition est une mise à jour conditionnelle : elle ne s'applique que si l'état
attendu est encore celui de la base. Un « Confirmer » qui arrive après les 15 min ne
peut donc pas faire revivre une réservation passée à SANS_REPONSE.
"""
from pymongo import ReturnDocument

from . import horloge, services, stock

FINAUX = ("REFUSEE", "SANS_REPONSE", "ANNULEE", "EXPIREE", "RETIREE")


def changer_etat(db, rid: str, depuis: tuple, vers: str, **champs):
    return db.reservations.find_one_and_update(
        {"_id": rid, "etat": {"$in": list(depuis)}},
        {"$set": {"etat": vers, **champs}},
        return_document=ReturnDocument.AFTER)


def terminer(db, rid: str, depuis: tuple, vers: str, **champs):
    """Passe à un état final et libère le stock réservé et les verrous du patient."""
    assert vers in FINAUX
    r = changer_etat(db, rid, depuis, vers, termineeLe=horloge.maintenant(), **champs)
    if r:
        stock.liberer(db, r["officineId"], r["lignes"])
        db.reservations_actives.delete_many({"reservationId": rid})
    return r


def _noms_medicaments(r: dict, db) -> dict:
    return {m["_id"]: f'{m["nomCommercial"]} {m["dosage"]}' for m in
            db.medicaments.find({"_id": {"$in": [l["medicamentId"] for l in r["lignes"]]}})}


def vue_patient(r: dict, db) -> dict:
    vue = {k: r.get(k) for k in ("_id", "officineId", "etat", "creeeLe", "reponseAvant", "confirmeeLe", "expireLe",
                                 "retireeLe", "codeQR", "motif")}
    noms = _noms_medicaments(r, db)
    vue["lignes"] = [{**l, "medicament": noms.get(l["medicamentId"], l["medicamentId"])} for l in r["lignes"]]
    off = db.officines.find_one({"_id": r["officineId"]}) or {}
    vue["officine"] = {k: off.get(k) for k in ("nom", "adresse", "position")}
    return vue


def vue_officine(r: dict, db) -> dict:
    """Le pharmacien ne voit jamais le nom ni le numéro du patient."""
    noms = _noms_medicaments(r, db)
    return {"_id": r["_id"], "etat": r["etat"], "creeeLe": r["creeeLe"], "reponseAvant": r.get("reponseAvant"),
            "expireLe": r.get("expireLe"), "motif": r.get("motif"),
            "lignes": [{"medicament": noms.get(l["medicamentId"], l["medicamentId"]), "quantite": l["quantite"]}
                       for l in r["lignes"]]}


def notifier_patient(db, r: dict, message: str):
    services.notifier(db, f'patient:{r["patientId"]}', message, reservationId=r["_id"])

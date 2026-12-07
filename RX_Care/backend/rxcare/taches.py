"""DS6 · Traitements automatiques lancés par l'Horloge système."""
import asyncio

from . import horloge, regles, reservations as R, securite, services, stock
from .routes.officines import synchroniser_officine


def synchroniser_stocks(db, editeur=None) -> dict:
    """Toutes les 5 min : lit le stock de chaque officine ACTIVE, puis déclenche les alertes."""
    editeur = editeur or services.EditeurSimule()
    bilan = {"ok": 0, "injoignables": 0}
    for off in db.officines.find({"etat": "ACTIVE"}):
        try:
            synchroniser_officine(db, off, editeur, securite.dechiffrer(off["connexionLogiciel"]["cleAPIChiffree"]))
            bilan["ok"] += 1
        except (KeyError, services.EditeurIndisponible):
            # API injoignable : le dernier stock reste affiché avec son heure de mise à jour
            bilan["injoignables"] += 1
    bilan["alertes"] = declencher_alertes(db)
    return bilan


def declencher_alertes(db) -> int:
    """Alerte active dont le médicament est revenu dans la zone : une notification, une seule fois."""
    n = 0
    for a in db.alertes.find({"active": True}):
        offs = [o["_id"] for o in db.officines.find({"etat": "ACTIVE", "gouvernorat": a["gouvernorat"], "delegation": a["delegation"]})]
        if any(stock.disponible(s) > 0 for s in db.stocks.find({"medicamentId": a["medicamentId"], "officineId": {"$in": offs}})):
            r = db.alertes.update_one({"_id": a["_id"], "active": True},
                                      {"$set": {"active": False, "declencheeLe": horloge.maintenant()}})
            if r.modified_count:
                m = db.medicaments.find_one({"_id": a["medicamentId"]})
                services.notifier(db, f"patient:{a['patientId']}", f"{m['nomCommercial']} disponible à {a['delegation']}")
                n += 1
    return n


def appliquer_delais(db, now=None) -> dict:
    """Chaque minute : 15 min sans réponse → SANS_REPONSE ; 2 h sans retrait → EXPIREE."""
    now = now or horloge.maintenant()
    bilan = {"sansReponse": 0, "expirees": 0}
    for r in db.reservations.find({"etat": "EN_ATTENTE", "creeeLe": {"$lt": now - regles.DELAI_REPONSE}}):
        if R.terminer(db, r["_id"], ("EN_ATTENTE",), "SANS_REPONSE", motif="pas de réponse en 15 min"):
            R.notifier_patient(db, r, "Pas de réponse de la pharmacie : essayez la pharmacie suivante.")
            bilan["sansReponse"] += 1
    for r in db.reservations.find({"etat": "CONFIRMEE", "expireLe": {"$lt": now}}):
        if R.terminer(db, r["_id"], ("CONFIRMEE",), "EXPIREE", motif="non retirée en 2 h"):
            R.notifier_patient(db, r, "Réservation expirée : non retirée dans les 2 h.")
            services.notifier(db, f"officine:{r['officineId']}", "Réservation expirée : vous pouvez remettre les boîtes en rayon.",
                              reservationId=r["_id"])
            bilan["expirees"] += 1
    return bilan


async def boucle(get_db):
    """Planificateur simple pour le développement (en production : un worker ou un cron)."""
    t = 0
    while True:
        db = get_db()
        try:
            appliquer_delais(db)
            if t % regles.PERIODE_SYNCHRO_S == 0:
                synchroniser_stocks(db)
        except Exception as e:  # la boucle ne doit pas mourir sur une erreur ponctuelle
            print("[tâches] erreur :", e)
        await asyncio.sleep(regles.PERIODE_DELAIS_S)
        t += regles.PERIODE_DELAIS_S

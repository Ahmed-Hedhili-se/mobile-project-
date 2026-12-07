"""DS5 · Inscrire son officine, et mise en pause des réservations."""
from datetime import timedelta

from bson import ObjectId
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from pydantic import BaseModel, Field

from .. import horloge, securite, services, stock
from ..db import get_db

router = APIRouter(tags=["DS5 · Officines"])


class Unicite(BaseModel):
    numeroOrdre: str = Field(min_length=3)
    email: str = Field(pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


class Horaire(BaseModel):
    jourSemaine: int = Field(ge=1, le=7, description="1 = lundi")
    ouverture: str = Field(pattern=r"^\d{2}:\d{2}$")
    fermeture: str = Field(pattern=r"^\d{2}:\d{2}$")


class Inscription(Unicite):
    titulaire: str = Field(min_length=3)
    nomOfficine: str = Field(min_length=3)
    adresse: str
    gouvernorat: str
    delegation: str
    latitude: float
    longitude: float
    horaires: list[Horaire] = Field(min_length=1)
    nomLogiciel: str
    cleAPI: str = Field(min_length=4)
    motDePasse: str = Field(min_length=8)


class Affichage(BaseModel):
    affiche: bool


class Pause(BaseModel):
    enPause: bool


def _doublon(db, numero_ordre, email):
    return db.pharmaciens.find_one({"$or": [{"numeroOrdre": numero_ordre}, {"email": email.lower()}]})


@router.post("/officines/verifier-unicite")
def verifier_unicite(d: Unicite, db=Depends(get_db)):
    if _doublon(db, d.numeroOrdre, d.email):
        raise HTTPException(409, "n° d'Ordre ou e-mail déjà inscrit")
    return {"etape1": "valide"}


def _meme_nom(a: str, b: str) -> bool:
    norm = lambda s: " ".join(s.lower().replace("pharmacie", "").split())
    return norm(a) == norm(b)


def verifier_officine(db, officine_id: str, editeur=None):
    """Tâche de fond lancée après l'inscription : la requête a déjà reçu sa réponse."""
    editeur = editeur or services.EditeurSimule()
    off = db.officines.find_one({"_id": officine_id})
    ph = db.pharmaciens.find_one({"_id": off["pharmacienId"]})
    cle = securite.dechiffrer(off["connexionLogiciel"]["cleAPIChiffree"])
    try:
        ident = editeur.lire_identite(cle)
    except (KeyError, services.EditeurIndisponible):
        ident = None
    if not ident or not _meme_nom(ident["titulaire"], ph["nom"]) or not _meme_nom(ident["nom"], off["nom"]):
        motif = "clé invalide" if not ident else "identité différente de celle de l'éditeur"
        db.officines.update_one({"_id": officine_id}, {"$set": {"etat": "REFUSEE", "motifRefus": motif}})
        services.notifier(db, f"officine:{officine_id}", f"Inscription refusée : {motif}. Vérifiez la clé fournie par l'éditeur.")
        return
    inconnus = synchroniser_officine(db, off, editeur, cle)
    db.officines.update_one({"_id": officine_id}, {"$set": {"etat": "ACTIVE", "activeLe": horloge.maintenant()}})
    services.notifier(db, f"officine:{officine_id}", "Votre officine est validée", produitsNonReconnus=inconnus)


def synchroniser_officine(db, off: dict, editeur, cle: str) -> int:
    """Lit le stock (lecture seule) et le relie aux médicaments par codeProduit. Renvoie le nombre de codes inconnus."""
    produits = editeur.lire_stock(cle)
    meds = {m["codeProduit"]: m["_id"] for m in db.medicaments.find({"codeProduit": {"$in": [p["codeProduit"] for p in produits]}})}
    for p in produits:
        if p["codeProduit"] in meds:
            stock.mettre_a_jour(db, off["_id"], meds[p["codeProduit"]], int(p["quantite"]))
    db.officines.update_one({"_id": off["_id"]}, {"$set": {"connexionLogiciel.derniereSynchro": horloge.maintenant()}})
    return sum(1 for p in produits if p["codeProduit"] not in meds)


@router.post("/officines", status_code=202)
def inscrire(d: Inscription, taches: BackgroundTasks, db=Depends(get_db)):
    if _doublon(db, d.numeroOrdre, d.email):
        raise HTTPException(409, "n° d'Ordre ou e-mail déjà inscrit")
    ph_id, off_id = str(ObjectId()), str(ObjectId())
    db.pharmaciens.insert_one({"_id": ph_id, "email": d.email.lower(), "numeroOrdre": d.numeroOrdre, "nom": d.titulaire,
                               "motDePasseHash": securite.hacher_mot_de_passe(d.motDePasse)})
    db.officines.insert_one({
        "_id": off_id, "pharmacienId": ph_id, "nom": d.nomOfficine, "adresse": d.adresse,
        "gouvernorat": d.gouvernorat, "delegation": d.delegation,
        "position": {"type": "Point", "coordinates": [d.longitude, d.latitude]},
        "horaires": [h.model_dump() for h in d.horaires], "gardes": [],
        "etat": "EN_VERIFICATION", "enPause": False,
        "connexionLogiciel": {"nomLogiciel": d.nomLogiciel, "cleAPIChiffree": securite.chiffrer(d.cleAPI),
                              "derniereSynchro": None},
        "creeeLe": horloge.maintenant()})
    taches.add_task(verifier_officine, db, off_id)
    return {"officineId": off_id, "etat": "EN_VERIFICATION", "message": "Vérification en cours"}


@router.get("/officine")
def mon_officine(ph=Depends(securite.pharmacien_courant), db=Depends(get_db)):
    o = db.officines.find_one({"_id": ph["officineId"]})
    return {k: o.get(k) for k in ("_id", "nom", "adresse", "etat", "enPause", "motifRefus")}


@router.get("/officine/stocks")
def mes_stocks(ph=Depends(securite.pharmacien_courant), db=Depends(get_db)):
    """Ce que les patients voient (E13), avec le nombre de recherches du médicament sur 24 h (toutes zones)."""
    depuis = horloge.maintenant() - timedelta(hours=24)
    stocks = list(db.stocks.find({"officineId": ph["officineId"]}))
    meds = {m["_id"]: m for m in db.medicaments.find({"_id": {"$in": [s["medicamentId"] for s in stocks]}})}
    vues = [{"medicamentId": s["medicamentId"],
             "medicament": f'{meds[s["medicamentId"]]["nomCommercial"]} {meds[s["medicamentId"]]["dosage"]}',
             "disponible": max(0, s.get("quantite", 0) - s.get("quantiteReservee", 0)),
             "masque": s.get("masque", False), "misAJourLe": s["misAJourLe"],
             "recherches24h": db.recherches.count_documents({"medicamentId": s["medicamentId"], "date": {"$gte": depuis}})}
            for s in stocks if s["medicamentId"] in meds]
    return sorted(vues, key=lambda v: v["medicament"])


@router.post("/officine/stocks/{medicament_id}/affichage")
def changer_affichage(medicament_id: str, a: Affichage, ph=Depends(securite.pharmacien_courant), db=Depends(get_db)):
    r = db.stocks.update_one({"officineId": ph["officineId"], "medicamentId": medicament_id},
                             {"$set": {"masque": not a.affiche}})
    if not r.matched_count:
        raise HTTPException(404, "médicament absent de votre stock")
    return {"affiche": a.affiche}


@router.post("/officine/pause")
def mettre_en_pause(p: Pause, ph=Depends(securite.pharmacien_courant), db=Depends(get_db)):
    db.officines.update_one({"_id": ph["officineId"]}, {"$set": {"enPause": p.enPause}})
    return {"enPause": p.enPause}

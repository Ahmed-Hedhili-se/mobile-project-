"""DS2 · Rechercher un médicament (sans compte) et créer une alerte."""
import math, re
from collections import Counter

from bson import ObjectId
from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile
from pydantic import BaseModel

from .. import horloge, regles, securite, services, stock
from ..db import get_db

router = APIRouter(tags=["DS2 · Recherche"])


def distance_km(a, b):
    """a, b = (lat, lng)"""
    la1, lo1, la2, lo2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((la2 - la1) / 2) ** 2 + math.cos(la1) * math.cos(la2) * math.sin((lo2 - lo1) / 2) ** 2
    return 6371 * 2 * math.asin(math.sqrt(h))


@router.get("/medicaments")
def catalogue(q: str = "", db=Depends(get_db)):
    filtre = {"$or": [{"nomCommercial": {"$regex": re.escape(q), "$options": "i"}}, {"molecule": {"$regex": re.escape(q), "$options": "i"}}]} if q else {}
    return list(db.medicaments.find(filtre).limit(20))


@router.get("/zones")
def zones(db=Depends(get_db)):
    """Zones qui ont au moins une officine active (écran « Choisir la zone »)."""
    nombres = Counter((o["gouvernorat"], o["delegation"]) for o in db.officines.find({"etat": "ACTIVE"}))
    return [{"gouvernorat": g, "delegation": d, "officines": n} for (g, d), n in sorted(nombres.items())]


@router.post("/ordonnances/analyse")
async def analyser_ordonnance(photo: UploadFile = File(...), db=Depends(get_db)):
    contenu = await photo.read()
    lignes = services.lire_ordonnance(contenu)
    del contenu  # la photo n'est jamais conservée (donnée de santé)
    for l in lignes:
        m = db.medicaments.find_one({"nomCommercial": {"$regex": "^" + re.escape(l["medicament"]), "$options": "i"},
                                     "dosage": l["dosage"]})
        l["medicamentId"] = m["_id"] if m else None
        l["aVerifier"] = l["confiance"] < 0.8
    return {"lignes": lignes}


@router.get("/recherche")
def rechercher(medicaments: str = Query(..., description="ids séparés par des virgules"),
               lat: float | None = None, lng: float | None = None,
               gouvernorat: str | None = None, delegation: str | None = None,
               rayonKm: float = regles.RAYON_RECHERCHE_KM, db=Depends(get_db)):
    ids = [m for m in medicaments.split(",") if m]
    if not ids:
        raise HTTPException(400, "aucun médicament")
    if lat is None and not gouvernorat:
        raise HTTPException(400, "position GPS ou zone (gouvernorat, délégation) requise")
    now = horloge.maintenant()
    filtre = {"etat": "ACTIVE"}
    if lat is None:  # GPS refusé : zone choisie à la main (écran 3b)
        filtre["gouvernorat"] = gouvernorat
        if delegation:
            filtre["delegation"] = delegation
    officines = []
    for o in db.officines.find(filtre):
        d = None
        if lat is not None:
            d = distance_km((lat, lng), (o["position"]["coordinates"][1], o["position"]["coordinates"][0]))
            if d > rayonKm:
                continue
        officines.append((o, d))

    stocks = {(s["officineId"], s["medicamentId"]): s for s in
              db.stocks.find({"officineId": {"$in": [o["_id"] for o, _ in officines]}, "medicamentId": {"$in": ids}})}
    par_officine = []
    for o, d in officines:
        lignes = {}
        for mid in ids:
            s = stocks.get((o["_id"], mid))
            dispo = stock.disponible(s)
            lignes[mid] = {"niveau": stock.niveau(dispo),
                           "misAJourLe": s["misAJourLe"] if s else None,
                           "donneesAnciennes": bool(s and now - s["misAJourLe"] > regles.STOCK_ANCIEN_APRES)}
        couverture = sum(1 for v in lignes.values() if v["niveau"] != "RUPTURE")
        if couverture:
            par_officine.append({"officine": {"id": o["_id"], "nom": o["nom"], "adresse": o["adresse"],
                                              "position": o["position"], "enPause": o.get("enPause", False),
                                              "horaires": o.get("horaires", [])},
                                 "distanceKm": round(d, 2) if d is not None else None,
                                 "couverture": f"{couverture}/{len(ids)}", "_n": couverture, "lignes": lignes})
    # officines qui couvrent le plus de lignes d'abord, puis la plus proche (point bloquant 4)
    par_officine.sort(key=lambda r: (-r["_n"], r["distanceKm"] if r["distanceKm"] is not None else 0))
    par_medicament = {mid: [r["officine"]["id"] for r in par_officine if r["lignes"][mid]["niveau"] != "RUPTURE"] for mid in ids}
    # chaque recherche est enregistrée : statistiques du tableau de bord (V2)
    zone = {"gouvernorat": gouvernorat, "delegation": delegation} if gouvernorat else {"lat": lat, "lng": lng}
    db.recherches.insert_many([{"medicamentId": mid, "zone": zone, "date": now, "trouve": bool(par_medicament[mid])} for mid in ids])
    for r in par_officine:
        r.pop("_n")
    return {"officines": par_officine, "parMedicament": par_medicament,
            "enRupture": [mid for mid in ids if not par_medicament[mid]]}


class NouvelleAlerte(BaseModel):
    medicamentId: str
    gouvernorat: str
    delegation: str


@router.post("/alertes", status_code=201)
def creer_alerte(a: NouvelleAlerte, patient=Depends(securite.patient_courant), db=Depends(get_db)):
    if not db.medicaments.find_one({"_id": a.medicamentId}):
        raise HTTPException(404, "médicament inconnu")
    doc = {"_id": str(ObjectId()), "patientId": patient["id"], **a.model_dump(), "active": True,
           "creeeLe": horloge.maintenant(), "declencheeLe": None}
    db.alertes.insert_one(doc)
    return doc

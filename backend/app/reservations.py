"""Ordonnances confirmées et réservations (classes « Ordonnance » et « Reservation »).

Cycle de vie (DS4, DS5, DS8) :
  EN_ATTENTE → CONFIRMEE (code QR, 2 h) → RETIREE (QR scanné)
  EN_ATTENTE → REFUSEE | ANNULEE (par le patient, ou 15 min sans réponse)
  CONFIRMEE  → ANNULEE (par le patient) | EXPIREE (2 h)

Règles anti-erreur et anti-accaparement :
- quantité réservable ≤ quantité de l'ordonnance scannée (1 boîte sans ordonnance) ;
- une seule réservation active par médicament et par patient (profil) ;
- 15 min pour confirmer, 2 h pour récupérer, puis libération automatique ;
- jamais plus que le stock affiché.
"""
import secrets
from datetime import timedelta

from bson import ObjectId
from fastapi import HTTPException
from pymongo.database import Database

from . import horloge, logiciel_officine
from .alertes import notifier, notifier_officine
from .stock import (
    STATUTS_ACTIFS,
    est_ouverte,
    medicament_public,
    pharmacie_publique,
    recalculer,
    stock_affiche,
    synchroniser,
    synchroniser_pharmacie,
)

DELAI_CONFIRMATION = timedelta(minutes=15)
DELAI_RETRAIT = timedelta(hours=2)
DUREE_ORDONNANCE = timedelta(days=30)
QUANTITE_MAX_LIGNE = 6
SANS_ORDONNANCE_MAX = 1
ALPHABET_CODE = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # sans 0/O ni 1/I

MOTIFS_REFUS = {
    "plus_en_rayon": "Plus en rayon",
    "ordonnance_requise": "Ordonnance originale requise",
    "quantite": "Quantité trop importante",
    "autre": "Indisponible pour le moment",
}


# ------------------------------------------------------------------ ordonnances


def enregistrer_ordonnance(db: Database, lignes: list[dict], utilisateur: dict | None = None) -> dict:
    """Ordonnance confirmée ligne par ligne par le patient. Seule la liste des médicaments est gardée."""
    propres: dict[str, int] = {}
    for ligne in lignes:
        if db.medicaments.find_one({"_id": ligne["medicament_id"]}) is None:
            raise HTTPException(422, f"Médicament inconnu : {ligne['medicament_id']}")
        q = max(1, min(QUANTITE_MAX_LIGNE, int(ligne["quantite"])))
        propres[ligne["medicament_id"]] = max(q, propres.get(ligne["medicament_id"], 0))
    if not propres:
        raise HTTPException(422, "L'ordonnance ne contient aucun médicament")
    now = horloge.maintenant()
    doc = {
        "lignes": [{"medicament_id": k, "quantite": v, "confirmee": True} for k, v in propres.items()],
        "patient_id": utilisateur["_id"] if utilisateur else None,
        "cree_le": now,  # date du scan
        "expire_le": now + DUREE_ORDONNANCE,
    }
    doc["_id"] = db.ordonnances.insert_one(doc).inserted_id
    return ordonnance_publique(db, doc)


def ordonnance_publique(db: Database, o: dict) -> dict:
    lignes = []
    for ligne in o["lignes"]:
        m = db.medicaments.find_one({"_id": ligne["medicament_id"]})
        lignes.append({"medicament": medicament_public(m), "quantite": ligne["quantite"]})
    return {"id": str(o["_id"]), "lignes": lignes, "cree_le": o["cree_le"].isoformat()}


def trouver_ordonnance(db: Database, ordonnance_id: str) -> dict:
    o = db.ordonnances.find_one({"_id": ObjectId(ordonnance_id)}) if ObjectId.is_valid(ordonnance_id) else None
    if o is None:
        raise HTTPException(404, "Ordonnance introuvable ou expirée")
    return o


# ------------------------------------------------------------------ cycle de vie


def _changer_etat(db: Database, r: dict, depuis: list[str], champs: dict) -> bool:
    """Transition atomique : False si la réservation a changé d'état entre-temps."""
    resultat = db.reservations.update_one({"_id": r["_id"], "statut": {"$in": depuis}}, {"$set": champs})
    if not resultat.modified_count:
        return False
    r.update(champs)
    recalculer(db, r["pharmacie_id"], r["medicament_id"])
    return True


def _relire_officine(db: Database, pharmacie_id: str) -> None:
    try:
        synchroniser_pharmacie(db, db.pharmacies.find_one({"_id": pharmacie_id}))
    except logiciel_officine.ErreurLogiciel:
        pass  # DS7 : API injoignable, on garde le dernier stock


def _remettre_en_stock(db: Database, r: dict) -> None:
    """Réservation confirmée abandonnée : le pharmacien doit remettre les boîtes en rayon."""
    # Démo : on imite le pharmacien qui les ressaisit dans son logiciel
    logiciel_officine.enregistrer_remise_en_stock(db, r["pharmacie_id"], r["medicament_id"], r["quantite"])
    _relire_officine(db, r["pharmacie_id"])
    notifier_officine(
        db,
        r["pharmacie_id"],
        "remettre_en_stock",
        "Remettez les boîtes en stock",
        f"{_nom_medicament(db, r)} ×{r['quantite']} : la réservation ne sera pas retirée.",
        reservation_id=str(r["_id"]),
    )


def mettre_a_jour_statuts(db: Database) -> None:
    """DS8 : applique les délais de 15 min et 2 h aux réservations dépassées."""
    now = horloge.maintenant()
    depassees = db.reservations.find({"statut": {"$in": STATUTS_ACTIFS}, "expire_le": {"$lt": now}})
    for r in list(depassees):
        if r["statut"] == "en_attente":
            if _changer_etat(
                db,
                r,
                ["en_attente"],
                {
                    "statut": "annulee",
                    "sans_reponse": True,
                    "motif": "Sans réponse de la pharmacie en 15 min",
                    "termine_le": now,
                },
            ):
                _notifier_patient(db, r, "sans_reponse")
        elif _changer_etat(
            db, r, ["confirmee"], {"statut": "expiree", "motif": "Non récupérée dans les 2 h", "termine_le": now}
        ):
            _notifier_patient(db, r, "expiree")
            _remettre_en_stock(db, r)


def _nom_medicament(db: Database, r: dict) -> str:
    m = db.medicaments.find_one({"_id": r["medicament_id"]})
    return f"{m['nom']} {m['dosage']}"


def _notifier_patient(db: Database, r: dict, evenement: str) -> None:
    p = db.pharmacies.find_one({"_id": r["pharmacie_id"]})
    nom = _nom_medicament(db, r)
    textes = {
        "confirmee": ("Réservation confirmée", f"{p['nom']} a mis {nom} de côté. Retrait dans les 2 h avec votre QR code."),
        "refusee": ("Demande refusée", f"{p['nom']} ne peut pas servir {nom} : {r.get('motif', '')}. Essayez la pharmacie suivante."),
        "sans_reponse": ("Sans réponse, pharmacie suivante proposée", f"{p['nom']} n'a pas confirmé {nom}."),
        "expiree": ("Réservation expirée", f"Les 2 h pour retirer {nom} chez {p['nom']} sont passées."),
    }
    titre, texte = textes[evenement]
    notifier(
        db,
        f"reservation_{evenement}",
        titre,
        texte,
        utilisateur_id=r["utilisateur_id"],
        reservation_id=str(r["_id"]),
    )


def _nouveau_code(db: Database) -> str:
    while True:
        code = "".join(secrets.choice(ALPHABET_CODE) for _ in range(6))
        if db.reservations.find_one({"code": code}) is None:
            return code


def _indisponible(motif: str) -> HTTPException:
    """DS4, étapes 6-7 : refus immédiat, l'application propose d'autres officines."""
    return HTTPException(409, {"indisponible": True, "message": motif})


def reserver(db: Database, utilisateur: dict, donnees: dict) -> dict:
    mettre_a_jour_statuts(db)
    synchroniser(db)
    p = db.pharmacies.find_one({"_id": donnees["pharmacie_id"], "etat": "active"})
    m = db.medicaments.find_one({"_id": donnees["medicament_id"]})
    if p is None or m is None:
        raise HTTPException(404, "Pharmacie ou médicament inconnu")
    if p.get("en_pause"):
        raise _indisponible("Cette pharmacie a mis les réservations en pause. Essayez une autre officine.")
    if not est_ouverte(p):
        raise _indisponible("Cette pharmacie est fermée. Choisissez une pharmacie ouverte ou de garde.")

    quantite = int(donnees["quantite"])
    if quantite < 1:
        raise HTTPException(422, "Quantité invalide")

    # Plafond : quantité de l'ordonnance (déjà réservée ou retirée comprise)
    plafond = SANS_ORDONNANCE_MAX
    ordonnance_id = donnees.get("ordonnance_id")
    if ordonnance_id:
        o = trouver_ordonnance(db, ordonnance_id)
        if o.get("patient_id") not in (None, utilisateur["_id"]):
            raise HTTPException(404, "Ordonnance introuvable ou expirée")
        ligne = next((lg for lg in o["lignes"] if lg["medicament_id"] == m["_id"]), None)
        if ligne is None:
            raise HTTPException(422, "Ce médicament n'est pas sur l'ordonnance scannée")
        deja = sum(
            r["quantite"]
            for r in db.reservations.find(
                {"ordonnance_id": o["_id"], "medicament_id": m["_id"], "statut": {"$in": [*STATUTS_ACTIFS, "retiree"]}}
            )
        )
        plafond = ligne["quantite"] - deja
        if plafond <= 0:
            raise HTTPException(409, "Toute la quantité de l'ordonnance est déjà réservée ou retirée")
    if quantite > plafond:
        raise HTTPException(
            422,
            f"Au plus {plafond} boîte{'s' if plafond > 1 else ''} "
            + ("selon l'ordonnance" if ordonnance_id else "sans ordonnance scannée"),
        )

    # Une réservation active par médicament et par patient
    if db.reservations.find_one(
        {
            "utilisateur_id": utilisateur["_id"],
            "profil_id": donnees["profil_id"],
            "medicament_id": m["_id"],
            "statut": {"$in": STATUTS_ACTIFS},
        }
    ):
        raise HTTPException(409, "Une réservation est déjà en cours pour ce médicament et ce profil")

    disponible, _ = stock_affiche(db, p["_id"], m["_id"])
    if disponible < quantite:
        raise _indisponible("Plus assez de stock dans cette pharmacie")

    now = horloge.maintenant()
    doc = {
        "utilisateur_id": utilisateur["_id"],
        "profil_id": donnees["profil_id"],
        "profil_nom": donnees.get("profil_nom", "Moi")[:40],
        "pharmacie_id": p["_id"],
        "medicament_id": m["_id"],
        "quantite": quantite,
        "ordonnance_id": ObjectId(ordonnance_id) if ordonnance_id else None,
        "delegation": donnees.get("delegation") or p["delegation"],
        "niveau": int(donnees.get("niveau") or 1),
        "statut": "en_attente",
        "cree_le": now,
        "expire_le": now + DELAI_CONFIRMATION,
    }
    doc["_id"] = db.reservations.insert_one(doc).inserted_id
    recalculer(db, p["_id"], m["_id"])
    notifier_officine(
        db,
        p["_id"],
        "nouvelle_reservation",
        "Nouvelle réservation",
        f"{m['nom']} {m['dosage']} ×{quantite} : à confirmer dans les 15 min.",
        reservation_id=str(doc["_id"]),
    )
    return reservation_publique(db, doc, pour="patient")


def reservation_publique(db: Database, r: dict, pour: str) -> dict:
    m = db.medicaments.find_one({"_id": r["medicament_id"]})
    p = db.pharmacies.find_one({"_id": r["pharmacie_id"]})
    out = {
        "id": str(r["_id"]),
        "statut": r["statut"],
        "medicament": medicament_public(m),
        "quantite": r["quantite"],
        "avec_ordonnance": r.get("ordonnance_id") is not None,
        "cree_le": r["cree_le"].isoformat(),
        "expire_le": r["expire_le"].isoformat(),
        "limite_confirmation": (r["cree_le"] + DELAI_CONFIRMATION).isoformat(),
        "limite_retrait": (r["confirmee_le"] + DELAI_RETRAIT).isoformat() if r.get("confirmee_le") else None,
        "termine_le": r["termine_le"].isoformat() if r.get("termine_le") else None,
        "motif": r.get("motif"),
        "sans_reponse": bool(r.get("sans_reponse")),
    }
    if pour == "patient":
        out.update(
            {
                "code": r.get("code"),
                "qr": f"RXCARE:{r['code']}" if r.get("code") else None,
                "profil_id": r["profil_id"],
                "profil_nom": r["profil_nom"],
                "pharmacie": pharmacie_publique(p),
                "delegation": r.get("delegation"),
                "niveau": r.get("niveau", 1),
            }
        )
    else:
        # Côté pharmacien : pas de nom ni de téléphone du patient, seulement le médicament
        out["reference"] = "N° " + str(r["_id"])[-4:].upper()
    return out


def trouver_reservation(db: Database, reservation_id: str) -> dict:
    r = db.reservations.find_one({"_id": ObjectId(reservation_id)}) if ObjectId.is_valid(reservation_id) else None
    if r is None:
        raise HTTPException(404, "Réservation introuvable")
    return r


def reservation_du_patient(db: Database, utilisateur: dict, reservation_id: str) -> dict:
    mettre_a_jour_statuts(db)
    r = trouver_reservation(db, reservation_id)
    if r["utilisateur_id"] != utilisateur["_id"]:
        raise HTTPException(404, "Réservation introuvable")
    return r


def mes_reservations(db: Database, utilisateur: dict) -> list[dict]:
    mettre_a_jour_statuts(db)
    docs = db.reservations.find({"utilisateur_id": utilisateur["_id"]}).sort("cree_le", -1).limit(40)
    return [reservation_publique(db, r, pour="patient") for r in docs]


def annuler(db: Database, utilisateur: dict, reservation_id: str) -> dict:
    r = reservation_du_patient(db, utilisateur, reservation_id)
    etait_confirmee = r["statut"] == "confirmee"
    if r["statut"] not in STATUTS_ACTIFS or not _changer_etat(
        db,
        r,
        [r["statut"]],
        {"statut": "annulee", "motif": "Annulée par le patient", "termine_le": horloge.maintenant()},
    ):
        raise HTTPException(409, "Cette réservation n'est plus active")
    if etait_confirmee:
        _remettre_en_stock(db, r)
    return reservation_publique(db, r, pour="patient")


# ------------------------------------------------------------------ côté pharmacien


def reservations_officine(db: Database, pharmacien: dict) -> dict:
    mettre_a_jour_statuts(db)
    pid = pharmacien["pharmacie_id"]
    def liste(filtre, tri):
        return [reservation_publique(db, r, pour="pharmacien") for r in db.reservations.find({"pharmacie_id": pid, **filtre}).sort(*tri).limit(50)]
    debut_jour = horloge.maintenant_tunis().replace(hour=0, minute=0, second=0, microsecond=0)
    return {
        "a_confirmer": liste({"statut": "en_attente"}, ("expire_le", 1)),
        "a_remettre": liste({"statut": "confirmee"}, ("expire_le", 1)),
        "terminees": liste(
            {"statut": {"$nin": STATUTS_ACTIFS}, "cree_le": {"$gte": debut_jour}}, ("termine_le", -1)
        ),
    }


def _reservation_officine(db: Database, pharmacien: dict, reservation_id: str) -> dict:
    mettre_a_jour_statuts(db)
    r = trouver_reservation(db, reservation_id)
    if r["pharmacie_id"] != pharmacien["pharmacie_id"]:
        raise HTTPException(404, "Réservation introuvable")
    return r


def confirmer(db: Database, pharmacien: dict, reservation_id: str) -> dict:
    """DS4, étapes 13 à 18."""
    r = _reservation_officine(db, pharmacien, reservation_id)
    now = horloge.maintenant()
    champs = {
        "statut": "confirmee",
        "confirmee_le": now,
        "expire_le": now + DELAI_RETRAIT,
        "code": _nouveau_code(db),
    }
    if r["statut"] != "en_attente" or not _changer_etat(db, r, ["en_attente"], champs):
        raise HTTPException(409, "Trop tard : la réservation n'est plus en attente")
    logiciel_officine.enregistrer_mise_de_cote(db, r["pharmacie_id"], r["medicament_id"], r["quantite"])
    _relire_officine(db, r["pharmacie_id"])
    _notifier_patient(db, r, "confirmee")
    return reservation_publique(db, r, pour="pharmacien")


def refuser(db: Database, pharmacien: dict, reservation_id: str, motif: str) -> dict:
    """DS4, étapes 19 à 24."""
    r = _reservation_officine(db, pharmacien, reservation_id)
    texte = MOTIFS_REFUS.get(motif, MOTIFS_REFUS["autre"])
    champs = {"statut": "refusee", "motif": texte, "termine_le": horloge.maintenant()}
    if r["statut"] != "en_attente" or not _changer_etat(db, r, ["en_attente"], champs):
        raise HTTPException(409, "Trop tard : la réservation n'est plus en attente")
    _notifier_patient(db, r, "refusee")
    return reservation_publique(db, r, pour="pharmacien")


def verifier_qr(db: Database, pharmacien: dict, contenu: str) -> dict:
    """DS5 : une réservation de cette officine, CONFIRMEE et non expirée, passe à RETIREE.

    Un seul message de refus (autre officine, code inconnu, expiré ou déjà utilisé).
    """
    mettre_a_jour_statuts(db)
    code = contenu.strip().upper().removeprefix("RXCARE:")
    now = horloge.maintenant()
    r = db.reservations.find_one({"code": code, "pharmacie_id": pharmacien["pharmacie_id"]})
    if r is None or not _changer_etat(
        db, r, ["confirmee"], {"statut": "retiree", "motif": "Remis au patient (QR scanné)", "termine_le": now}
    ):
        raise HTTPException(404, "QR non valide")
    return reservation_publique(db, r, pour="pharmacien") | {"code": code}

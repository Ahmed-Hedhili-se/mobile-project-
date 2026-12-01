"""Lecture d'ordonnance : modèle de vision (si configuré) ou OCR local, puis rapprochement
avec le catalogue.

`lire_ordonnance` essaie d'abord le modèle de vision (voir vision.py), puis l'OCR local
(RapidOCR, modèle ONNX) s'il est indisponible, en erreur, ou s'il ne trouve aucun médicament.

Étapes de l'OCR :
1. l'OCR rend des lignes de texte ;
2. chaque ligne est comparée aux noms du catalogue (DCI et marques tunisiennes courantes),
   en tolérant les fautes de lecture ;
3. la quantité est cherchée sur la ligne et les suivantes (« 2 boîtes », « x2 », « QSP 3 mois ») ;
4. le patient confirme ou corrige chaque ligne dans l'application. Rien n'est conservé ici :
   l'image n'est ni stockée ni transmise ailleurs.
"""
import io
import logging
import re
from difflib import SequenceMatcher
from functools import lru_cache

from fastapi import HTTPException

from . import vision
from .seed_data import normaliser

SEUIL = 0.78
# Lignes d'en-tête à ignorer : médecin, patient, adresse, téléphone, date
EN_TETE = re.compile(r"^\s*(dr\b|dr\.|docteur|pr\b|professeur|mme\b|mlle\b|m\.|mr\b|tel|fax|le \d|ne le|nee le)")


@lru_cache(maxsize=1)
def _moteur():
    try:
        from rapidocr_onnxruntime import RapidOCR
    except ImportError:
        return None
    return RapidOCR()


def ocr_disponible() -> bool:
    return _moteur() is not None


def lire_lignes(image: bytes) -> list[str]:
    moteur = _moteur()
    if moteur is None:
        raise HTTPException(503, "Lecture automatique indisponible sur ce serveur : ajoutez les médicaments à la main")
    try:
        from PIL import Image, ImageOps
        import numpy as np

        img = ImageOps.exif_transpose(Image.open(io.BytesIO(image))).convert("RGB")
        # Les photos de téléphone sont grandes : on réduit pour aller plus vite
        img.thumbnail((1800, 1800))
        resultat, _ = moteur(np.array(img))
    except HTTPException:
        raise
    except Exception as e:  # image illisible
        raise HTTPException(422, f"Image illisible : {e}") from e
    if not resultat:
        return []
    # Regroupe les morceaux de texte situés à la même hauteur, puis lit de haut en bas
    boites = sorted(
        ((min(p[1] for p in b), min(p[0] for p in b), max(p[1] for p in b) - min(p[1] for p in b), t) for b, t, _ in resultat),
    )
    lignes: list[list] = []
    for y, x, h, t in boites:
        if lignes and abs(lignes[-1][0] - y) < max(8, h * 0.5):
            lignes[-1][1].append((x, t))
        else:
            lignes.append([y, [(x, t)]])
    return [" ".join(t for _, t in sorted(morceaux)) for _, morceaux in lignes]


# ------------------------------------------------------------------ rapprochement avec le catalogue


def _mots(texte: str) -> list[str]:
    t = re.sub(r"[^a-z0-9]+", " ", normaliser(texte))
    # Photos : l'OCR colle souvent les mots (« Lantus100Ul ») ; on sépare lettres et chiffres
    t = re.sub(r"(?<=[a-z])(?=\d)|(?<=\d)(?=[a-z])", " ", t)
    return t.split()


def _score(nom: list[str], ligne: list[str]) -> float:
    """Meilleure ressemblance entre le nom et une fenêtre de mots de la ligne."""
    if not nom or not ligne:
        return 0.0
    cible = " ".join(nom)
    meilleur = 0.0
    n = len(nom)
    for taille in {n, max(1, n - 1), n + 1}:
        for i in range(0, max(1, len(ligne) - taille + 1)):
            fenetre = " ".join(ligne[i : i + taille])
            meilleur = max(meilleur, SequenceMatcher(None, cible, fenetre).ratio())
    return meilleur


def _noms_catalogue(medicaments: list[dict]) -> list[tuple[str, list[str], list[str]]]:
    """(id, mots du nom, nombres du dosage) pour la DCI et chaque marque."""
    noms = []
    for m in medicaments:
        dosage = re.findall(r"\d+", m["dosage"].replace(" ", ""))
        for nom in [m["nom"], *m.get("marques", [])]:
            mots = [w for w in _mots(nom) if not w.isdigit()]
            chiffres = re.findall(r"\d+", nom) or dosage
            noms.append((m["_id"], mots, chiffres))
    return noms


QUANTITE = [
    (re.compile(r"\bqsp\s*(\d+)\s*mois"), 1),
    (re.compile(r"\b(\d+)\s*(?:boites?|bte?s?|bt|flacons?|stylos?|plaquettes?|boite)\b"), 1),
    (re.compile(r"(?:^|\s)[x×]\s*(\d+)\b"), 1),
]


def _quantite(texte: str) -> int | None:
    t = normaliser(texte).replace("×", "x")
    for motif, _ in QUANTITE:
        m = motif.search(t)
        if m:
            return max(1, min(6, int(m.group(1))))
    return None


def _meilleur(ligne: str, catalogue) -> list[tuple[str, float]]:
    mots = [w for w in _mots(ligne) if not w.isdigit()]
    if not mots:
        return []
    nombres = set(re.findall(r"\d+", normaliser(ligne).replace(" ", "")))
    scores: dict[str, float] = {}
    for mid, nom, chiffres in catalogue:
        s = _score(nom, mots)
        # Noms courts (Amlor, Lantus…) : on exige une lecture presque exacte (« Amor » n'est pas « Amlor »)
        if s < (0.9 if len("".join(nom)) <= 6 else 0.6):
            continue
        # Le bon dosage départage Levothyrox 50 / 100, Metformine 850 / 1000…
        if chiffres and any(c in nombres for c in chiffres):
            s += 0.15
        elif chiffres and nombres:
            s -= 0.05
        scores[mid] = max(scores.get(mid, 0), s)
    return sorted(scores.items(), key=lambda kv: -kv[1])


def interpreter(lignes: list[str], medicaments: list[dict]) -> list[dict]:
    catalogue = _noms_catalogue(medicaments)
    par_id = {m["_id"]: m for m in medicaments}
    reperes = []  # (indice de ligne, classement)
    for i, ligne in enumerate(lignes):
        if EN_TETE.match(normaliser(ligne)):
            continue
        classes = _meilleur(ligne, catalogue)
        if classes and classes[0][1] >= SEUIL:
            reperes.append((i, classes))

    resultat, vus = [], set()
    for k, (i, classes) in enumerate(reperes):
        mid, score = classes[0]
        if mid in vus:
            continue
        vus.add(mid)
        # Quantité : sur la ligne du médicament ou sur les lignes de posologie qui suivent
        fin = reperes[k + 1][0] if k + 1 < len(reperes) else min(len(lignes), i + 3)
        quantite = _quantite(lignes[i]) or _quantite(" ".join(lignes[i + 1 : fin])) or 1
        m = par_id[mid]
        resultat.append(
            {
                "texte_lu": lignes[i],
                "medicament": {"id": m["_id"], "nom": m["nom"], "dosage": m["dosage"], "forme": m["forme"], "marques": m.get("marques", [])},
                "quantite": quantite,
                "confiance": round(min(1.0, score), 2),
                "a_verifier": score < 0.9,
                "autres_possibilites": [
                    {"id": c, "nom": par_id[c]["nom"], "dosage": par_id[c]["dosage"], "forme": par_id[c]["forme"]}
                    for c, _ in classes[1:4]
                    if c != mid
                ],
            }
        )
    return resultat


# ------------------------------------------------------------------ point d'entrée


def _par_modele(image: bytes, medicaments: list[dict]) -> list[dict]:
    lignes = vision.lire_lignes(image)
    textes = [vision.en_texte(ligne) for ligne in lignes]
    trouves = interpreter(textes, medicaments)
    par_texte = dict(zip(textes, lignes))
    for t in trouves:
        origine = par_texte.get(t["texte_lu"])
        if origine:
            t["texte_lu"] = str(origine.get("texte") or t["texte_lu"])
            if not origine.get("lisible", True):
                t["a_verifier"] = True  # le modèle hésitait : le patient doit confirmer
    return trouves


def lire_ordonnance(image: bytes, medicaments: list[dict]) -> dict:
    """Renvoie {"methode": "modele" | "ocr", "lignes_lues": n, "medicaments": [...]}."""
    if vision.disponible():
        try:
            trouves = _par_modele(image, medicaments)
            if trouves:
                return {"methode": "modele", "lignes_lues": len(trouves), "medicaments": trouves}
        except Exception as e:  # réseau, quota, réponse inattendue, image illisible…
            logging.getLogger("rxcare").warning("Lecture par le modèle impossible (%s) : OCR local", type(e).__name__)
    lignes = lire_lignes(image)
    return {"methode": "ocr", "lignes_lues": len(lignes), "medicaments": interpreter(lignes, medicaments)}

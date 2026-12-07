"""Hachage des codes et mots de passe, jetons de session, chiffrement des clés API."""
import base64, hashlib, hmac, json, secrets
from datetime import timedelta

from cryptography.fernet import Fernet
from fastapi import Depends, Header, HTTPException

from . import config, horloge


# ---- codes SMS (DS1) : jamais stockés en clair
def generer_code() -> str:
    return f"{secrets.randbelow(10**6):06d}"


def hacher_code(telephone: str, code: str) -> str:
    return hmac.new(config.SECRET.encode(), f"{telephone}:{code}".encode(), hashlib.sha256).hexdigest()


# ---- mots de passe pharmacien (DS5)
def hacher_mot_de_passe(mdp: str) -> str:
    sel = secrets.token_bytes(16)
    h = hashlib.scrypt(mdp.encode(), salt=sel, n=2**14, r=8, p=1)
    return "scrypt$" + base64.b64encode(sel).decode() + "$" + base64.b64encode(h).decode()


def verifier_mot_de_passe(mdp: str, stocke: str) -> bool:
    try:
        _, sel, h = stocke.split("$")
        calc = hashlib.scrypt(mdp.encode(), salt=base64.b64decode(sel), n=2**14, r=8, p=1)
        return hmac.compare_digest(calc, base64.b64decode(h))
    except ValueError:
        return False


# ---- clés API de l'éditeur (DS5) : chiffrées en base
def chiffrer(texte: str) -> str:
    return Fernet(config.CLE_CHIFFREMENT.encode()).encrypt(texte.encode()).decode()


def dechiffrer(jeton: str) -> str:
    return Fernet(config.CLE_CHIFFREMENT.encode()).decrypt(jeton.encode()).decode()


# ---- jetons de session signés
def creer_jeton(role: str, ident: str, duree: timedelta, **extra) -> str:
    charge = {"role": role, "id": ident, "exp": (horloge.maintenant() + duree).isoformat(), **extra}
    corps = base64.urlsafe_b64encode(json.dumps(charge).encode()).decode().rstrip("=")
    sig = hmac.new(config.SECRET.encode(), corps.encode(), hashlib.sha256).hexdigest()
    return f"{corps}.{sig}"


def lire_jeton(jeton: str) -> dict:
    try:
        corps, sig = jeton.split(".")
    except ValueError:
        raise HTTPException(401, "jeton invalide")
    attendu = hmac.new(config.SECRET.encode(), corps.encode(), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(sig, attendu):
        raise HTTPException(401, "jeton invalide")
    charge = json.loads(base64.urlsafe_b64decode(corps + "=" * (-len(corps) % 4)))
    if charge["exp"] < horloge.maintenant().isoformat():
        raise HTTPException(401, "jeton expiré")
    return charge


def _jeton(authorization: str | None) -> dict:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(401, "authentification requise")
    return lire_jeton(authorization[7:])


def utilisateur_courant(authorization: str | None = Header(default=None)) -> dict:
    j = _jeton(authorization)
    if j["role"] not in ("patient", "pharmacien"):
        raise HTTPException(403, "session patient ou pharmacien requise")
    return j


def patient_courant(authorization: str | None = Header(default=None)) -> dict:
    j = _jeton(authorization)
    if j["role"] != "patient":
        raise HTTPException(403, "réservé aux patients")
    return j


def pharmacien_courant(authorization: str | None = Header(default=None)) -> dict:
    j = _jeton(authorization)
    if j["role"] != "pharmacien":
        raise HTTPException(403, "réservé aux pharmaciens")
    return j

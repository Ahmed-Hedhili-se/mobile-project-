"""Heure courante (UTC) et heure de Tunis.

Les tests avancent le temps avec `avancer()` pour vérifier les délais de 15 min et 2 h.
"""
from datetime import datetime, timedelta, timezone

# La Tunisie est à UTC+1 toute l'année (pas d'heure d'été).
TUNIS = timezone(timedelta(hours=1), "Africa/Tunis")

_decalage = timedelta(0)


def maintenant() -> datetime:
    return datetime.now(timezone.utc) + _decalage


def maintenant_tunis() -> datetime:
    return maintenant().astimezone(TUNIS)


def avancer(minutes: float) -> None:
    global _decalage
    _decalage += timedelta(minutes=minutes)


def reinitialiser() -> None:
    global _decalage
    _decalage = timedelta(0)

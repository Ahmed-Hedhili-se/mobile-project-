"""Heure courante en UTC sans fuseau (c'est ce que pymongo renvoie par défaut).

Les tests remplacent `maintenant` pour simuler les 15 min et les 2 h.
"""
from datetime import datetime, timezone


def maintenant() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None, microsecond=0)

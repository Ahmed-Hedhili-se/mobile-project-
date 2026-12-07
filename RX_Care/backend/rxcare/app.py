"""Assemble les routes RX Care sur une application FastAPI existante."""
import asyncio
from contextlib import asynccontextmanager

from . import config, taches
from .db import creer_index, get_db
from .routes import auth, officines, recherche, reservations


def brancher(app):
    for r in (auth.router, recherche.router, reservations.router, officines.router):
        app.include_router(r)
    return app


@asynccontextmanager
async def cycle_de_vie(app):
    try:
        creer_index(get_db())
    except Exception as e:  # MongoDB absent : l'API démarre quand même, les routes renverront une erreur
        print("[démarrage] index non créés :", e)
    tache = asyncio.create_task(taches.boucle(get_db)) if config.TACHES_ACTIVES else None
    yield
    if tache:
        tache.cancel()

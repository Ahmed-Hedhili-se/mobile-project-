import os, sys
from datetime import datetime, timedelta

import mongomock
import pytest
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.dirname(os.path.dirname(__file__)))
os.environ["RXCARE_TACHES"] = "0"

from rxcare import horloge, services  # noqa: E402
from rxcare.db import get_db  # noqa: E402
import main  # noqa: E402
import seed  # noqa: E402

RAOUED = {"lat": 36.9440, "lng": 10.1830}


class Horloge:
    """Heure contrôlée par le test : avancer(minutes=16) simule l'attente."""

    def __init__(self):
        self.t = datetime(2026, 11, 25, 8, 30)

    def __call__(self):
        return self.t

    def avancer(self, **kw):
        self.t += timedelta(**kw)


@pytest.fixture
def h(monkeypatch):
    clock = Horloge()
    monkeypatch.setattr(horloge, "maintenant", clock)
    return clock


@pytest.fixture
def db(h):
    base = mongomock.MongoClient()["rxcare_test"]
    seed.seed(base)
    services.SMS_ENVOYES.clear()
    return base


@pytest.fixture
def client(db):
    main.app.dependency_overrides[get_db] = lambda: db
    yield TestClient(main.app)
    main.app.dependency_overrides.clear()


def dernier_code():
    return services.SMS_ENVOYES[-1][1][-6:]


def connecter_patient(client, tel="+21622418412", prenom="Amel"):
    assert client.post("/auth/code", json={"telephone": tel}).status_code == 200
    r = client.post("/auth/verifier", json={"telephone": tel, "code": dernier_code()}).json()
    if r.get("prenomRequis"):
        r = client.post("/auth/compte", json={"jetonInscription": r["jetonInscription"], "prenom": prenom}).json()
    return {"Authorization": "Bearer " + r["jeton"]}


def connecter_pharmacien(client, email="sami.bensalah.rx@gmail.com"):
    r = client.post("/auth/pharmacien/connexion", json={"email": email, "motDePasse": "motdepasse123"})
    assert r.status_code == 200, r.text
    return {"Authorization": "Bearer " + r.json()["jeton"]}

"""DS1 · S'identifier par SMS."""
from conftest import connecter_patient, dernier_code

TEL = "+21622418412"


def test_premiere_connexion_cree_le_compte(client, db):
    client.post("/auth/code", json={"telephone": TEL})
    code = db.codes_sms.find_one({"telephone": TEL})
    assert code["codeHash"] != dernier_code()  # le code n'est jamais stocké en clair
    r = client.post("/auth/verifier", json={"telephone": TEL, "code": dernier_code()}).json()
    assert r["prenomRequis"] is True
    r = client.post("/auth/compte", json={"jetonInscription": r["jetonInscription"], "prenom": "Amel"}).json()
    assert r["patient"]["prenom"] == "Amel" and r["jeton"]
    assert db.codes_sms.count_documents({}) == 0  # usage unique


def test_compte_existant_recoit_directement_un_jeton(client, h):
    connecter_patient(client)
    h.avancer(minutes=2)
    client.post("/auth/code", json={"telephone": TEL})
    r = client.post("/auth/verifier", json={"telephone": TEL, "code": dernier_code()}).json()
    assert "prenomRequis" not in r and r["patient"]["prenom"] == "Amel"


def test_renvoi_bloque_60_s(client, h):
    assert client.post("/auth/code", json={"telephone": TEL}).status_code == 200
    assert client.post("/auth/code", json={"telephone": TEL}).status_code == 429
    h.avancer(seconds=61)
    assert client.post("/auth/code", json={"telephone": TEL}).status_code == 200


def test_cinq_essais_puis_blocage(client):
    client.post("/auth/code", json={"telephone": TEL})
    bon = dernier_code()
    faux = "000000" if bon != "000000" else "111111"
    for _ in range(4):
        assert client.post("/auth/verifier", json={"telephone": TEL, "code": faux}).status_code == 400
    assert client.post("/auth/verifier", json={"telephone": TEL, "code": faux}).status_code == 429
    # même le bon code ne passe plus : il faut en demander un nouveau
    assert client.post("/auth/verifier", json={"telephone": TEL, "code": bon}).status_code == 400


def test_code_expire_apres_5_min(client, h):
    client.post("/auth/code", json={"telephone": TEL})
    h.avancer(minutes=6)
    assert client.post("/auth/verifier", json={"telephone": TEL, "code": dernier_code()}).status_code == 400


def test_code_fixe_seulement_pour_le_patient_de_demo_et_si_active(client, db, h, monkeypatch):
    from rxcare import config, regles, securite
    monkeypatch.setattr(securite, "generer_code", lambda: "654321")
    demo = {"telephone": regles.TELEPHONE_DEMO}

    # désactivé par défaut : le numéro de démo reçoit un code aléatoire
    client.post("/auth/code", json=demo)
    assert client.post("/auth/verifier", json={**demo, "code": "123456"}).status_code == 400

    # activé : les autres numéros gardent un code aléatoire
    monkeypatch.setattr(config, "CODE_DEMO", "123456")
    client.post("/auth/code", json={"telephone": TEL})
    assert client.post("/auth/verifier", json={"telephone": TEL, "code": "123456"}).status_code == 400

    h.avancer(seconds=61)  # délai de renvoi
    client.post("/auth/code", json=demo)
    r = client.post("/auth/verifier", json={**demo, "code": "123456"}).json()
    assert r["patient"]["prenom"] == "Amel"  # compte créé par seed.py

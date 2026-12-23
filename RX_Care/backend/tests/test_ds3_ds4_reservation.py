"""DS3 · Réserver, DS4 · Remettre au comptoir, DS6 · délais."""
from conftest import connecter_patient, connecter_pharmacien
from rxcare import taches

GLU, AML, DOL = "med-glucophage-850", "med-amlor-5", "med-doliprane-1000"
BS, EG = "off-ben-salah", "off-el-ghazela"


def reserver(client, p, off=BS, lignes=None):
    return client.post("/reservations", headers=p, json={"officineId": off, "lignes": lignes or [{"medicamentId": GLU, "quantite": 1}]})


def stock(db, off, med):
    s = db.stocks.find_one({"officineId": off, "medicamentId": med})
    return s["quantite"], s["quantiteReservee"]


def test_plusieurs_medicaments_un_seul_qr(client, db):
    p, ph = connecter_patient(client), connecter_pharmacien(client)
    r = reserver(client, p, lignes=[{"medicamentId": GLU, "quantite": 2, "quantitePrescrite": 2},
                                    {"medicamentId": DOL, "quantite": 1}])
    assert r.status_code == 201 and r.json()["etat"] == "EN_ATTENTE"
    rid = r.json()["_id"]
    vue = client.get("/officine/reservations", headers=ph).json()[0]
    assert "patientId" not in vue and "telephone" not in str(vue)  # pas d'identité du patient
    c = client.post(f"/reservations/{rid}/confirmer", headers=ph).json()
    qr = db.reservations.find_one({"_id": rid})["codeQR"]
    assert c["etat"] == "CONFIRMEE" and len(qr) >= 20 and rid not in qr  # jeton aléatoire
    assert stock(db, BS, GLU) == (6, 2) and stock(db, BS, DOL) == (25, 1)


def test_plafond_ordonnance(client):
    p = connecter_patient(client)
    r = reserver(client, p, lignes=[{"medicamentId": GLU, "quantite": 3, "quantitePrescrite": 2}])
    assert r.status_code == 400
    assert reserver(client, p, lignes=[{"medicamentId": GLU, "quantite": 3}]).status_code == 400  # sans ordonnance : 2 max


def test_une_reservation_active_par_medicament(client):
    p = connecter_patient(client)
    assert reserver(client, p).status_code == 201
    assert reserver(client, p, off=EG).status_code == 409


def test_derniere_boite_ne_part_qu_une_fois(client, db):
    # Ben Salah n'a qu'une boîte d'Amlor
    a, b = connecter_patient(client, "+21622000001"), connecter_patient(client, "+21622000002")
    assert reserver(client, a, lignes=[{"medicamentId": AML, "quantite": 1}]).status_code == 201
    assert reserver(client, b, lignes=[{"medicamentId": AML, "quantite": 1}]).status_code == 409
    assert stock(db, BS, AML) == (1, 1)


def test_echec_d_une_ligne_annule_toute_la_reservation(client, db):
    p = connecter_patient(client)
    r = reserver(client, p, lignes=[{"medicamentId": GLU, "quantite": 1}, {"medicamentId": "med-ventoline-100", "quantite": 1}])
    assert r.status_code == 409
    assert stock(db, BS, GLU) == (6, 0)  # la ligne déjà réservée a été rendue
    assert db.reservations_actives.count_documents({}) == 0


def test_refus_avec_motif_libere_le_stock(client, db):
    p, ph = connecter_patient(client), connecter_pharmacien(client)
    rid = reserver(client, p).json()["_id"]
    assert client.post(f"/reservations/{rid}/refuser", headers=ph, json={"motif": ""}).status_code == 422
    assert client.post(f"/reservations/{rid}/refuser", headers=ph, json={"motif": "boîte abîmée"}).json()["etat"] == "REFUSEE"
    assert stock(db, BS, GLU) == (6, 0)
    assert reserver(client, p).status_code == 201  # le verrou « une active » est levé


def test_quinze_minutes_sans_reponse_puis_confirmer_trop_tard(client, db, h):
    p, ph = connecter_patient(client), connecter_pharmacien(client)
    rid = reserver(client, p).json()["_id"]
    h.avancer(minutes=16)
    assert taches.appliquer_delais(db)["sansReponse"] == 1
    assert db.reservations.find_one({"_id": rid})["etat"] == "SANS_REPONSE"
    assert client.post(f"/reservations/{rid}/confirmer", headers=ph).status_code == 409
    assert stock(db, BS, GLU) == (6, 0)


def test_remise_au_comptoir(client, db):
    p, ph = connecter_patient(client), connecter_pharmacien(client)
    rid = reserver(client, p).json()["_id"]
    client.post(f"/reservations/{rid}/confirmer", headers=ph)
    qr = db.reservations.find_one({"_id": rid})["codeQR"]
    assert client.post("/qr/verifier", headers=ph, json={"code": qr}).json()["lignes"][0]["medicament"] == "Glucophage 850 mg"
    assert client.post(f"/reservations/{rid}/cloturer", headers=ph).json()["etat"] == "RETIREE"
    assert client.post("/qr/verifier", headers=ph, json={"code": qr}).status_code == 409  # déjà retiré
    assert stock(db, BS, GLU) == (6, 0)


def test_qr_d_une_autre_officine_refuse(client, db):
    p = connecter_patient(client)
    ph_bs, ph_eg = connecter_pharmacien(client), connecter_pharmacien(client, "leila.trabelsi.rx@gmail.com")
    rid = reserver(client, p).json()["_id"]
    client.post(f"/reservations/{rid}/confirmer", headers=ph_bs)
    qr = db.reservations.find_one({"_id": rid})["codeQR"]
    assert client.post("/qr/verifier", headers=ph_eg, json={"code": qr}).status_code == 403
    assert client.post(f"/reservations/{rid}/cloturer", headers=ph_eg).status_code == 403
    assert client.post(f"/reservations/{rid}/confirmer", headers=ph_eg).status_code == 403


def test_qr_expire_apres_deux_heures(client, db, h):
    p, ph = connecter_patient(client), connecter_pharmacien(client)
    rid = reserver(client, p).json()["_id"]
    client.post(f"/reservations/{rid}/confirmer", headers=ph)
    qr = db.reservations.find_one({"_id": rid})["codeQR"]
    h.avancer(hours=2, minutes=1)
    assert client.post("/qr/verifier", headers=ph, json={"code": qr}).status_code == 410
    assert taches.appliquer_delais(db)["expirees"] == 1
    assert db.reservations.find_one({"_id": rid})["etat"] == "EXPIREE" and stock(db, BS, GLU) == (6, 0)


def test_ordonnance_non_conforme_annulation_au_comptoir(client, db):
    p, ph = connecter_patient(client), connecter_pharmacien(client)
    rid = reserver(client, p).json()["_id"]
    client.post(f"/reservations/{rid}/confirmer", headers=ph)
    r = client.post(f"/reservations/{rid}/annuler-comptoir", headers=ph, json={"motif": "ordonnance périmée"}).json()
    assert r["etat"] == "ANNULEE" and stock(db, BS, GLU) == (6, 0)


def test_pause_bloque_les_reservations(client):
    p, ph = connecter_patient(client), connecter_pharmacien(client)
    client.post("/officine/pause", headers=ph, json={"enPause": True})
    assert reserver(client, p).status_code == 409


def test_patient_annule(client, db):
    p = connecter_patient(client)
    rid = reserver(client, p).json()["_id"]
    assert client.post(f"/reservations/{rid}/annuler", headers=p).json()["etat"] == "ANNULEE"
    assert client.post(f"/reservations/{rid}/annuler", headers=p).status_code == 409

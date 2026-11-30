"""Données de démonstration : catalogue de médicaments, pharmacies du Grand Tunis et liste de l'Ordre.

Les pharmacies, les pharmaciens et les numéros de téléphone sont fictifs.
"""
import math
import unicodedata

from .auth import hacher
from .zones import DELEGATIONS, GOUVERNORATS


def normaliser(texte: str) -> str:
    """Minuscules sans accents, pour une recherche tolérante (« levothyroxine » trouve « Lévothyroxine »)."""
    sans_accents = unicodedata.normalize("NFD", texte)
    sans_accents = "".join(c for c in sans_accents if unicodedata.category(c) != "Mn")
    return sans_accents.lower()


# (identifiant, DCI, dosage, forme)
MEDICAMENTS = [
    ("metformine-850", "Metformine", "850 mg", "comprimé"),
    ("metformine-1000", "Metformine", "1000 mg", "comprimé"),
    ("glibenclamide-5", "Glibenclamide", "5 mg", "comprimé"),
    ("gliclazide-60", "Gliclazide LM", "60 mg", "comprimé"),
    ("insuline-glargine-100", "Insuline glargine", "100 UI/mL", "stylo prérempli"),
    ("insuline-asparte-100", "Insuline asparte", "100 UI/mL", "stylo prérempli"),
    ("amlodipine-5", "Amlodipine", "5 mg", "gélule"),
    ("losartan-50", "Losartan", "50 mg", "comprimé"),
    ("bisoprolol-5", "Bisoprolol", "5 mg", "comprimé"),
    ("furosemide-40", "Furosémide", "40 mg", "comprimé"),
    ("atorvastatine-20", "Atorvastatine", "20 mg", "comprimé"),
    ("clopidogrel-75", "Clopidogrel", "75 mg", "comprimé"),
    ("warfarine-5", "Warfarine", "5 mg", "comprimé"),
    ("enoxaparine-4000", "Énoxaparine", "4000 UI", "seringue"),
    ("levothyroxine-50", "Lévothyroxine", "50 µg", "comprimé"),
    ("levothyroxine-100", "Lévothyroxine", "100 µg", "comprimé"),
    ("salbutamol-100", "Salbutamol", "100 µg/dose", "aérosol"),
    ("budesonide-formoterol", "Budésonide + Formotérol", "160/4,5 µg", "inhalateur"),
    ("omeprazole-20", "Oméprazole", "20 mg", "gélule"),
    ("paracetamol-1000", "Paracétamol", "1 g", "comprimé"),
    ("amoxicilline-1000", "Amoxicilline", "1 g", "comprimé"),
    ("amoxicilline-clavulanique", "Amoxicilline + Acide clavulanique", "1 g/125 mg", "sachet"),
    ("azithromycine-500", "Azithromycine", "500 mg", "comprimé"),
    ("prednisolone-20", "Prednisolone", "20 mg", "comprimé"),
    ("methotrexate-2-5", "Méthotrexate", "2,5 mg", "comprimé"),
    ("valproate-500", "Valproate de sodium", "500 mg", "comprimé"),
    ("carbamazepine-200", "Carbamazépine", "200 mg", "comprimé"),
    ("levetiracetam-500", "Lévétiracétam", "500 mg", "comprimé"),
    ("sertraline-50", "Sertraline", "50 mg", "gélule"),
    ("cholecalciferol-200000", "Cholécalciférol (vitamine D3)", "200 000 UI", "ampoule buvable"),
]

# Noms commerciaux courants en Tunisie : l'ordonnance porte souvent la marque, pas la DCI.
MARQUES = {
    "metformine-850": ["Glucophage 850", "Metforal 850"],
    "metformine-1000": ["Glucophage 1000", "Metforal 1000"],
    "glibenclamide-5": ["Daonil"],
    "gliclazide-60": ["Diamicron 60"],
    "insuline-glargine-100": ["Lantus", "Toujeo"],
    "insuline-asparte-100": ["NovoRapid"],
    "amlodipine-5": ["Amlor"],
    "losartan-50": ["Cozaar"],
    "bisoprolol-5": ["Concor", "Cardensiel"],
    "furosemide-40": ["Lasilix"],
    "atorvastatine-20": ["Tahor", "Lipitor"],
    "clopidogrel-75": ["Plavix"],
    "warfarine-5": ["Coumadine"],
    "enoxaparine-4000": ["Lovenox"],
    "levothyroxine-50": ["Levothyrox 50", "L-Thyroxine 50"],
    "levothyroxine-100": ["Levothyrox 100", "L-Thyroxine 100"],
    "salbutamol-100": ["Ventoline"],
    "budesonide-formoterol": ["Symbicort"],
    "omeprazole-20": ["Mopral"],
    "paracetamol-1000": ["Doliprane 1000", "Efferalgan 1g", "Panadol"],
    "amoxicilline-1000": ["Clamoxyl", "Hiconcil"],
    "amoxicilline-clavulanique": ["Augmentin"],
    "azithromycine-500": ["Zithromax"],
    "prednisolone-20": ["Solupred"],
    "methotrexate-2-5": ["Novatrex"],
    "valproate-500": ["Dépakine 500"],
    "carbamazepine-200": ["Tégrétol"],
    "levetiracetam-500": ["Keppra"],
    "sertraline-50": ["Zoloft"],
    "cholecalciferol-200000": ["Uvedose", "Vitamine D3 Bon"],
}

NOMS_PHARMACIES = [
    "Ibn Sina", "El Amal", "Ennour", "Errahma", "Les Jasmins", "Avicenne", "El Hana",
    "Essalem", "Pasteur", "El Yasmine", "Ennasr", "Echifa", "Ibn Rochd", "El Wafa",
    "Les Oliviers", "El Manar", "Ezzouhour", "Les Orangers", "El Bassatine", "Errabii",
]

PRENOMS = [
    "Sami", "Leïla", "Mehdi", "Ines", "Karim", "Salma", "Hatem", "Rim", "Walid", "Nour",
    "Anis", "Sonia", "Fares", "Amira", "Yassine", "Olfa", "Bilel", "Hela", "Nabil", "Emna",
]
INITIALES = "BCDFGHJKLMNRST"

# Nombre de pharmacies de démonstration par délégation (le gouvernorat pilote, l'Ariana, en a plus)
PAR_DELEGATION = {"ariana": 3, "tunis": 2, "ben-arous": 2, "manouba": 2}


def documents_medicaments() -> list[dict]:
    docs = []
    for code, nom, dosage, forme in MEDICAMENTS:
        marques = MARQUES.get(code, [])
        docs.append(
            {
                "_id": code,
                "nom": nom,
                "dosage": dosage,
                "forme": forme,
                "marques": marques,
                "recherche": normaliser(" ".join([nom, dosage, *marques])),
            }
        )
    return docs


def numero_ordre(n: int) -> str:
    return str(10001 + n)


MOT_DE_PASSE_DEMO = "demo1234"


def email_pharmacien(n: int) -> str:
    return f"officine{n + 1}@demo.rxcare.tn"


def a_un_compte(n: int) -> bool:
    """Toutes les officines de démo ont un compte, sauf une sur dix (pour tester l'inscription)."""
    return n % 10 != 9


def documents_pharmacies() -> list[dict]:
    docs = []
    n = 0
    for gouv_code in GOUVERNORATS:
        for code, d in ((c, DELEGATIONS[c]) for c in GOUVERNORATS[gouv_code]["delegations"]):
            for i in range(PAR_DELEGATION[gouv_code]):
                # Position déterministe : petit décalage (300 m à 1,5 km) autour du centre de la délégation
                angle = (n * 137.5) % 360
                rayon_km = 0.3 + 0.4 * i + (n % 3) * 0.15
                dlat = rayon_km / 111.0 * math.cos(math.radians(angle))
                dlng = rayon_km / (111.0 * math.cos(math.radians(d["lat"]))) * math.sin(math.radians(angle))
                nom = NOMS_PHARMACIES[n % len(NOMS_PHARMACIES)]
                docs.append(
                    {
                        "_id": f"ph-{code}-{i + 1}",
                        "nom": f"Pharmacie {nom}",
                        "adresse": f"{d['nom']}, {d['gouvernorat_nom']}",
                        "delegation": code,
                        "gouvernorat": gouv_code,
                        "rang": i,
                        "numero": n,
                        "telephone": f"71{(n * 7919) % 1000000:06d}",
                        "location": {
                            "type": "Point",
                            "coordinates": [round(d["lng"] + dlng, 5), round(d["lat"] + dlat, 5)],
                        },
                        "horaires": {"ouverture": "08:00", "fermeture": "20:00"},
                        "en_pause": False,
                        # Les officines de démo inscrites sont actives, logiciel déjà branché.
                        # Les autres (une sur dix) ne sont pas inscrites : invisibles des patients.
                        "etat": "active" if a_un_compte(n) else None,
                        "logiciel": {"nom": "Officine Pro (démo)", "cle": "RO-DEMO"} if a_un_compte(n) else None,
                    }
                )
                n += 1
    return docs


def documents_ordre(pharmacies: list[dict]) -> list[dict]:
    """Liste (fictive) du Conseil de l'Ordre : un titulaire par officine."""
    return [
        {
            "_id": numero_ordre(p["numero"]),
            "nom": f"{PRENOMS[p['numero'] % len(PRENOMS)]} {INITIALES[p['numero'] % len(INITIALES)]}.",
            "pharmacie_id": p["_id"],
        }
        for p in pharmacies
    ]


def documents_pharmaciens(pharmacies: list[dict]) -> list[dict]:
    # Un seul calcul du condensat : tous les comptes de démo ont le même mot de passe
    condensat = hacher(MOT_DE_PASSE_DEMO)
    return [
        {
            "_id": f"pharmacien-{numero_ordre(p['numero'])}",
            "numero_ordre": numero_ordre(p["numero"]),
            "nom": f"{PRENOMS[p['numero'] % len(PRENOMS)]} {INITIALES[p['numero'] % len(INITIALES)]}.",
            "email": email_pharmacien(p["numero"]),
            "mot_de_passe_hash": condensat,
            "pharmacie_id": p["_id"],
        }
        for p in pharmacies
        if a_un_compte(p["numero"])
    ]

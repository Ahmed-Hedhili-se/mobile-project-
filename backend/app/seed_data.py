"""Données de démonstration : catalogue de médicaments et pharmacies du Grand Tunis.

Les pharmacies sont fictives (noms génériques, positions approximatives).
"""
import math
import unicodedata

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

NOMS_PHARMACIES = [
    "Ibn Sina", "El Amal", "Ennour", "Errahma", "Les Jasmins", "Avicenne", "El Hana",
    "Essalem", "Pasteur", "El Yasmine", "Ennasr", "Echifa", "Ibn Rochd", "El Wafa",
    "Les Oliviers", "El Manar", "Ezzouhour", "Les Orangers", "El Bassatine", "Errabii",
]

# Nombre de pharmacies de démonstration par délégation (le gouvernorat pilote, l'Ariana, en a plus)
PAR_DELEGATION = {"ariana": 3, "tunis": 2, "ben-arous": 2, "manouba": 2}


def documents_medicaments() -> list[dict]:
    return [
        {
            "_id": code,
            "nom": nom,
            "dosage": dosage,
            "forme": forme,
            "recherche": normaliser(f"{nom} {dosage}"),
        }
        for code, nom, dosage, forme in MEDICAMENTS
    ]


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
                        "location": {
                            "type": "Point",
                            "coordinates": [round(d["lng"] + dlng, 5), round(d["lat"] + dlat, 5)],
                        },
                    }
                )
                n += 1
    return docs

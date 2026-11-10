"""Découpage administratif du pilote (Grand Tunis) et règles d'élargissement de la zone.

Coordonnées : centre approximatif de chaque délégation (longitude, latitude).
"""

GOUVERNORATS = {
    "ariana": {
        "nom": "Ariana",
        "de": "de l'Ariana",
        "voisins": ["tunis", "manouba"],
        "delegations": {
            "ariana-ville": ("Ariana Ville", 10.1956, 36.8625),
            "la-soukra": ("La Soukra", 10.2513, 36.8746),
            "raoued": ("Raoued", 10.1773, 36.9415),
            "ettadhamen": ("Ettadhamen", 10.1047, 36.8392),
            "mnihla": ("Mnihla", 10.1172, 36.8547),
            "sidi-thabet": ("Sidi Thabet", 10.0444, 36.9126),
            "kalaat-el-andalous": ("Kalâat el-Andalous", 10.1197, 37.0627),
        },
    },
    "tunis": {
        "nom": "Tunis",
        "de": "de Tunis",
        "voisins": ["ariana", "ben-arous", "manouba"],
        "delegations": {
            "bab-bhar": ("Bab Bhar", 10.1830, 36.7990),
            "el-menzah": ("El Menzah", 10.1770, 36.8370),
            "cite-el-khadra": ("Cité El Khadra", 10.1960, 36.8340),
            "le-bardo": ("Le Bardo", 10.1340, 36.8092),
            "el-omrane": ("El Omrane", 10.1560, 36.8270),
            "la-marsa": ("La Marsa", 10.3247, 36.8782),
            "carthage": ("Carthage", 10.3230, 36.8530),
            "la-goulette": ("La Goulette", 10.3050, 36.8181),
            "el-ouardia": ("El Ouardia", 10.1870, 36.7720),
            "sidi-hassine": ("Sidi Hassine", 10.1270, 36.7480),
        },
    },
    "ben-arous": {
        "nom": "Ben Arous",
        "de": "de Ben Arous",
        "voisins": ["tunis", "manouba"],
        "delegations": {
            "ben-arous": ("Ben Arous", 10.2283, 36.7533),
            "megrine": ("Mégrine", 10.2330, 36.7680),
            "rades": ("Radès", 10.2753, 36.7686),
            "ezzahra": ("Ezzahra", 10.3086, 36.7439),
            "hammam-lif": ("Hammam Lif", 10.3411, 36.7297),
            "el-mourouj": ("El Mourouj", 10.2100, 36.7300),
            "fouchana": ("Fouchana", 10.1700, 36.6980),
            "mohamedia": ("Mohamedia", 10.1550, 36.6770),
        },
    },
    "manouba": {
        "nom": "Manouba",
        "de": "de la Manouba",
        "voisins": ["ariana", "tunis", "ben-arous"],
        "delegations": {
            "manouba": ("Manouba", 10.0970, 36.8100),
            "den-den": ("Den Den", 10.1130, 36.8060),
            "douar-hicher": ("Douar Hicher", 10.0860, 36.8290),
            "oued-ellil": ("Oued Ellil", 10.0410, 36.8330),
            "mornaguia": ("Mornaguia", 10.0130, 36.7650),
            "tebourba": ("Tebourba", 9.8410, 36.8290),
        },
    },
}

NIVEAU_MAX = 4

# Index : délégation -> informations complètes
DELEGATIONS = {
    code: {
        "code": code,
        "nom": nom,
        "gouvernorat": gouv_code,
        "gouvernorat_nom": gouv["nom"],
        "gouvernorat_de": gouv["de"],
        "lng": lng,
        "lat": lat,
    }
    for gouv_code, gouv in GOUVERNORATS.items()
    for code, (nom, lng, lat) in gouv["delegations"].items()
}


def libelle_zone(delegation: str, niveau: int) -> str:
    """Texte affiché à l'utilisateur pour une zone de recherche."""
    d = DELEGATIONS[delegation]
    if niveau == 1:
        return d["nom"]
    if niveau == 2:
        return f"Gouvernorat {d['gouvernorat_de']}"
    if niveau == 3:
        return f"{d['gouvernorat_nom']} + gouvernorats voisins"
    return "Toute la Tunisie"


def filtre_zone(delegation: str, niveau: int) -> dict:
    """Filtre MongoDB sur les champs `delegation` / `gouvernorat` d'un document."""
    d = DELEGATIONS[delegation]
    if niveau == 1:
        return {"delegation": delegation}
    if niveau == 2:
        return {"gouvernorat": d["gouvernorat"]}
    if niveau == 3:
        gouvs = [d["gouvernorat"], *GOUVERNORATS[d["gouvernorat"]]["voisins"]]
        return {"gouvernorat": {"$in": gouvs}}
    return {}


def dans_zone(doc_delegation: str, doc_gouvernorat: str, delegation: str, niveau: int) -> bool:
    """Indique si un lieu (délégation, gouvernorat) appartient à la zone de recherche."""
    d = DELEGATIONS[delegation]
    if niveau == 1:
        return doc_delegation == delegation
    if niveau == 2:
        return doc_gouvernorat == d["gouvernorat"]
    if niveau == 3:
        return doc_gouvernorat == d["gouvernorat"] or doc_gouvernorat in GOUVERNORATS[d["gouvernorat"]]["voisins"]
    return True

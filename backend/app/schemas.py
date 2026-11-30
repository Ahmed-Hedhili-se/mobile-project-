"""Corps des requêtes JSON."""
from typing import Literal

from pydantic import BaseModel, Field


class DemandeCode(BaseModel):
    telephone: str


class VerificationCode(BaseModel):
    telephone: str
    code: str = Field(min_length=4, max_length=8)


class NouveauCompte(BaseModel):
    telephone: str
    verification: str = Field(max_length=64)
    prenom: str = Field(max_length=40)
    mot_de_passe: str = Field(max_length=128)
    langue: Literal["fr", "ar"] = "fr"


class Connexion(BaseModel):
    identifiant: str = Field(max_length=120)
    mot_de_passe: str = Field(max_length=128)
    role: Literal["patient", "pharmacien"] = "patient"


class LigneOrdonnance(BaseModel):
    medicament_id: str
    quantite: int = Field(ge=1, le=6)


class Ordonnance(BaseModel):
    lignes: list[LigneOrdonnance] = Field(min_length=1, max_length=15)


class NouvelleReservation(BaseModel):
    pharmacie_id: str
    medicament_id: str
    quantite: int = Field(ge=1, le=6)
    profil_id: str = Field(min_length=1, max_length=64)
    profil_nom: str = Field(default="Moi", max_length=40)
    ordonnance_id: str | None = None
    delegation: str | None = None
    niveau: int = Field(default=1, ge=1, le=4)


class NouvelleAlerte(BaseModel):
    medicament_id: str
    delegation: str
    niveau: int = Field(default=1, ge=1, le=4)
    profil_id: str = Field(min_length=1, max_length=64)
    profil_nom: str = Field(default="Moi", max_length=40)
    # Position GPS si l'application la connaît ; sinon, le centre de la délégation
    latitude: float | None = Field(default=None, ge=-90, le=90)
    longitude: float | None = Field(default=None, ge=-180, le=180)


class Refus(BaseModel):
    motif: Literal["plus_en_rayon", "ordonnance_requise", "quantite", "autre"] = "plus_en_rayon"


class LectureQr(BaseModel):
    contenu: str = Field(min_length=4, max_length=64)


class Inscription(BaseModel):
    """DS6 : étape 1 (identité), puis étape 2 (horaires, garde, logiciel, clé, mot de passe)."""

    numero_ordre: str = Field(max_length=20)
    email: str = Field(max_length=120)
    ouverture: str = "08:00"
    fermeture: str = "20:00"
    gardes: list[str] = Field(default_factory=list, max_length=60)
    logiciel: str = Field(max_length=40)
    cle: str = Field(max_length=64)
    mot_de_passe: str = Field(max_length=128)


class NumeroOrdre(BaseModel):
    numero_ordre: str


class Pause(BaseModel):
    en_pause: bool


class ProfilOfficine(BaseModel):
    ouverture: str | None = None
    fermeture: str | None = None
    gardes: list[str] | None = None


class Logiciel(BaseModel):
    nom: str = Field(max_length=40)
    cle: str = Field(max_length=64)


class Panne(BaseModel):
    pharmacie_id: str
    en_panne: bool


class Livraison(BaseModel):
    pharmacie_id: str
    medicament_id: str
    quantite: int = Field(ge=1, le=500)

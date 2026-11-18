"""Corps des requêtes JSON."""
from typing import Literal

from pydantic import BaseModel, Field


class DemandeCode(BaseModel):
    telephone: str
    role: Literal["patient", "pharmacien", "inscription"] = "patient"


class VerificationCode(BaseModel):
    telephone: str
    code: str = Field(min_length=4, max_length=8)
    langue: Literal["fr", "ar"] = "fr"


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


class Refus(BaseModel):
    motif: Literal["plus_en_rayon", "ordonnance_requise", "quantite", "autre"] = "plus_en_rayon"


class LectureQr(BaseModel):
    contenu: str = Field(min_length=4, max_length=64)


class Inscription(BaseModel):
    numero_ordre: str
    telephone: str
    code: str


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


class Livraison(BaseModel):
    pharmacie_id: str
    medicament_id: str
    quantite: int = Field(ge=1, le=500)

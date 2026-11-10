"""Corps des requêtes reçues par l'API (validés par FastAPI / Pydantic)."""
from typing import Literal

from pydantic import BaseModel, Field


class DemandeCreation(BaseModel):
    medicament_id: str = Field(examples=["metformine-850"])
    delegation: str = Field(examples=["ariana-ville"])


class Reponse(BaseModel):
    medicament_id: str = Field(examples=["metformine-850"])
    statut: Literal["disponible", "partiel", "non"]


class Disponibilite(BaseModel):
    statut: Literal["disponible", "partiel"]

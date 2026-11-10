# RX Care — Périmètre du MVP

**Valeur centrale à prouver :** un patient trouve en quelques minutes une pharmacie proche qui a son
médicament, sans faire le tour des pharmacies, et un pharmacien répond en un geste.

Le MVP couvre donc une seule boucle complète :

```
Patient : choisit sa délégation → cherche un médicament → envoie la demande
Pharmacien : reçoit la demande → répond Disponible / Partiel / Non
Patient : voit la pharmacie apparaître sur le tableau en direct → élargit la zone si besoin
```

## Matrice de priorisation (valeur utilisateur × effort)

| Fonctionnalité | Valeur | Effort | Décision MVP | Justification |
|---|---|---|---|---|
| Recherche d'un médicament dans le catalogue | Haute | Faible | **Inclure** | Point d'entrée du patient |
| Envoi d'une demande aux pharmacies de la zone | Haute | Faible | **Inclure** | Cœur du produit |
| Réponse du pharmacien en un geste (Disponible / Partiel / Non) | Haute | Faible | **Inclure** | Sans réponse, pas de valeur |
| Tableau des disponibilités en direct, trié par distance | Haute | Moyen | **Inclure** | C'est ce que le patient vient chercher |
| Expiration automatique d'une disponibilité après 48 h | Haute | Faible | **Inclure** | Évite les informations périmées (index TTL MongoDB) |
| « Plus disponible » / reconfirmation par le pharmacien | Haute | Faible | **Inclure** | Garde le tableau fiable |
| Élargir la zone (délégation → gouvernorat → voisins → Tunisie) | Haute | Moyen | **Inclure** | Réponse au cas « introuvable près de chez moi » |
| Notifications push (FCM) | Haute | Élevé | **Version simplifiée** | Rafraîchissement automatique toutes les 5 s ; FCM à l'itération 2 |
| Comptes et connexion sécurisée (JWT) | Moyenne | Moyen | **Version simplifiée** | Choix de la pharmacie dans une liste ; vraie connexion à l'itération 2 |
| Géolocalisation GPS du patient | Moyenne | Moyen | **Plus tard** | Le choix de la délégation suffit pour la démo |
| Carte des pharmacies | Moyenne | Élevé | **Plus tard** | Liste triée par distance d'abord |
| Lecture de l'ordonnance par photo (modèle de vision) | Haute | Très élevé | **Plus tard** | Nécessite un jeu de données et un modèle affiné |
| Rappels de prise des médicaments | Moyenne | Moyen | **Plus tard** | Hors de la boucle centrale |
| Mode sombre, langue arabe | Faible | Faible | **Optionnel** | Après la boucle centrale |

## Ce qui est livré

| Côté | Écrans / routes |
|---|---|
| Application — patient | Accueil, recherche (délégation + médicament), résultats en direct avec « Élargir la zone » |
| Application — pharmacien | Choix de la pharmacie, demandes reçues (3 boutons), mes disponibilités (reconfirmer / plus disponible) |
| API FastAPI | `GET /api/zones`, `GET /api/medicaments`, `GET /api/pharmacies`, `POST /api/demandes`, `GET /api/demandes/{id}`, `POST /api/demandes/{id}/elargir`, `POST /api/demandes/{id}/reponses`, `GET /api/pharmacies/{id}/demandes`, `GET/PUT/DELETE /api/pharmacies/{id}/disponibilites…` |
| MongoDB | `medicaments`, `pharmacies` (index 2dsphere), `demandes` (TTL 48 h), `disponibilites` (TTL 48 h + 2dsphere) |

## Données

Les pharmacies et leurs coordonnées sont **des données de démonstration** (noms génériques,
positions approximatives autour du centre de chaque délégation du Grand Tunis). Le catalogue contient
une trentaine de médicaments courants désignés par leur DCI.

Aucune donnée personnelle du patient n'est enregistrée : une demande contient seulement le médicament,
la délégation et l'heure.

## Parcours de démonstration (5 minutes)

1. Téléphone A — « Je cherche un médicament » → Ariana Ville → *Metformine 850 mg* → la demande part.
2. Téléphone B — « Je suis pharmacien » → une pharmacie d'Ariana Ville → la demande apparaît → **Disponible**.
3. Téléphone A — la pharmacie apparaît en quelques secondes sur le tableau, avec sa distance.
4. Téléphone A — *Insuline glargine* : personne ne l'a dans la délégation → **Élargir la zone** → gouvernorat.
5. Téléphone B — **Mes disponibilités** → **Plus disponible** → la pharmacie disparaît du tableau du patient.

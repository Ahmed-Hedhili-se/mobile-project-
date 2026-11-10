# Lance l'API RX Care (crée l'environnement Python au premier lancement).
# Usage, depuis la racine du projet :  .\demarrer_api.ps1
# Si PowerShell refuse : Set-ExecutionPolicy -Scope CurrentUser RemoteSigned

Set-Location (Join-Path $PSScriptRoot "backend")

if (-not (Test-Path ".venv")) {
    Write-Host "Création de l'environnement Python..."
    python -m venv .venv
    & .\.venv\Scripts\python.exe -m pip install -r requirements.txt
}

Write-Host "API RX Care : http://localhost:8000/docs  (Ctrl+C pour arrêter)"
& .\.venv\Scripts\python.exe -m uvicorn app.main:app --reload --host 0.0.0.0 --port 8000

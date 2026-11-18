# RX Care : installe ce qui manque (Git, Python, MongoDB, Flutter), puis lance l'API et l'application web.
# Lancement : double-clic sur installer_et_lancer.cmd
# Journal complet : installation_log.txt (dans ce dossier)

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Projet = Split-Path -Parent $MyInvocation.MyCommand.Path
$Log = Join-Path $Projet 'installation_log.txt'
Start-Transcript -Path $Log -Force | Out-Null

$Dev = 'C:\dev'
$Copie = Join-Path $Dev 'RX_Care'
$FlutterDir = 'C:\src\flutter'
$MongoDir = Join-Path $Dev 'mongodb'

function Etape([string]$texte) { Write-Host "`n=== $texte ===" -ForegroundColor Cyan }
function Ok([string]$texte) { Write-Host "  OK  $texte" -ForegroundColor Green }
function Echec([string]$texte) {
    Write-Host "`nECHEC : $texte" -ForegroundColor Red
    Write-Host "Envoyez le fichier installation_log.txt a Claude."
    Stop-Transcript | Out-Null
    exit 1
}
function Actualiser-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
    if (Test-Path "$FlutterDir\bin") { $env:Path += ";$FlutterDir\bin" }
}
function Existe([string]$commande) { [bool](Get-Command $commande -ErrorAction SilentlyContinue) }

# Exécute un programme, affiche sa sortie dans le journal et vérifie le code de retour
function Lancer([string]$exe, [string[]]$arguments, [string]$quoi) {
    & $exe @arguments 2>&1 | ForEach-Object { "$_" } | Out-Host
    if ($LASTEXITCODE -ne 0) { Echec "$quoi (code $LASTEXITCODE)" }
}

function Port-Ouvert([int]$port) {
    [bool](Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue)
}

function Attendre-Url([string]$url, [int]$secondes) {
    for ($i = 0; $i -lt $secondes; $i++) {
        try { Invoke-WebRequest -UseBasicParsing -Uri $url -TimeoutSec 3 | Out-Null; return $true } catch { Start-Sleep 1 }
    }
    return $false
}

$winget = @('--exact', '--source', 'winget', '--accept-package-agreements', '--accept-source-agreements', '--silent')

Write-Host "RX Care - installation et lancement" -ForegroundColor Cyan
Write-Host "Si Windows demande une autorisation (fenetre 'Controle de compte d'utilisateur'), cliquez sur Oui."

# ------------------------------------------------------------------ 1. Git
Etape '1/7 Git'
Actualiser-Path
if (-not (Existe 'git')) {
    Lancer 'winget' (@('install', '--id', 'Git.Git') + $winget) 'installation de Git'
    Actualiser-Path
}
if (-not (Existe 'git')) { Echec 'Git introuvable apres installation' }
Ok (git --version)

# ------------------------------------------------------------------ 2. Python
Etape '2/7 Python'
function Trouver-Python {
    $candidats = @(
        "$env:LOCALAPPDATA\Programs\Python\Python313\python.exe",
        "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe",
        "$env:ProgramFiles\Python313\python.exe",
        "$env:ProgramFiles\Python312\python.exe"
    )
    foreach ($c in $candidats) { if (Test-Path $c) { return $c } }
    $cmd = Get-Command python -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -notlike '*WindowsApps*') { return $cmd.Source }
    return $null
}
$Python = Trouver-Python
if (-not $Python) {
    Lancer 'winget' (@('install', '--id', 'Python.Python.3.12', '--scope', 'user') + $winget) 'installation de Python'
    Actualiser-Path
    $Python = Trouver-Python
}
if (-not $Python) { Echec 'Python introuvable apres installation' }
Ok "$(& $Python --version) ($Python)"

# ------------------------------------------------------------------ 3. MongoDB
Etape '3/7 MongoDB'
if (Port-Ouvert 27017) {
    Ok 'MongoDB tourne deja sur le port 27017'
} else {
    $mongod = Get-ChildItem -Path $MongoDir -Recurse -Filter 'mongod.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $mongod) {
        New-Item -ItemType Directory -Force $MongoDir | Out-Null
        $url = $null
        try {
            $versions = (Invoke-RestMethod -Uri 'https://downloads.mongodb.org/full.json' -TimeoutSec 60).versions
            foreach ($v in $versions) {
                if (-not $v.production_release) { continue }
                $dl = $v.downloads | Where-Object { $_.target -eq 'windows' -and $_.arch -eq 'x86_64' -and $_.archive.url -like '*.zip' } | Select-Object -First 1
                if ($dl) { $url = $dl.archive.url; break }
            }
        } catch { }
        if (-not $url) { $url = 'https://fastdl.mongodb.org/windows/mongodb-windows-x86_64-8.0.4.zip' }
        Write-Host "  Telechargement : $url"
        $zip = Join-Path $MongoDir 'mongodb.zip'
        try { Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $zip } catch { Echec "telechargement de MongoDB : $_" }
        Expand-Archive -Path $zip -DestinationPath $MongoDir -Force
        Remove-Item $zip
        $mongod = Get-ChildItem -Path $MongoDir -Recurse -Filter 'mongod.exe' | Select-Object -First 1
    }
    if (-not $mongod) { Echec 'mongod.exe introuvable' }
    $data = Join-Path $MongoDir 'data'
    New-Item -ItemType Directory -Force $data | Out-Null
    Start-Process -FilePath $mongod.FullName -ArgumentList @('--dbpath', "`"$data`"", '--port', '27017', '--bind_ip', '127.0.0.1') -WindowStyle Minimized
    for ($i = 0; $i -lt 30 -and -not (Port-Ouvert 27017); $i++) { Start-Sleep 1 }
    if (-not (Port-Ouvert 27017)) { Echec 'MongoDB ne demarre pas' }
    Ok "MongoDB demarre ($($mongod.FullName))"
}

# ------------------------------------------------------------------ 4. Flutter
Etape '4/7 Flutter (le premier telechargement prend plusieurs minutes)'
if (-not (Existe 'flutter')) {
    if (-not (Test-Path "$FlutterDir\bin\flutter.bat")) {
        New-Item -ItemType Directory -Force 'C:\src' | Out-Null
        Lancer 'git' @('clone', 'https://github.com/flutter/flutter.git', '-b', 'stable', $FlutterDir) 'telechargement de Flutter'
    }
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ($userPath -notlike "*$FlutterDir\bin*") {
        [Environment]::SetEnvironmentVariable('Path', "$userPath;$FlutterDir\bin", 'User')
    }
    Actualiser-Path
}
Lancer 'flutter' @('--disable-analytics') 'configuration de Flutter'
Lancer 'flutter' @('config', '--enable-web') 'activation du web'
Lancer 'flutter' @('--version') 'flutter --version'

# ------------------------------------------------------------------ 5. Copie locale du projet
Etape "5/7 Copie du projet dans $Copie (hors OneDrive)"
New-Item -ItemType Directory -Force $Copie | Out-Null
# /MIR : la copie suit exactement le dossier OneDrive (les fichiers supprimés disparaissent aussi)
robocopy $Projet $Copie /MIR /XD .venv build .dart_tool __pycache__ .pytest_cache /XF installation_log.txt pubspec.lock /NFL /NDL /NJH /NJS /NP | Out-Host
if ($LASTEXITCODE -ge 8) { Echec 'copie du projet' }
Ok $Copie

# ------------------------------------------------------------------ 6. API
Etape '6/7 API FastAPI (installation et tests)'
$Backend = Join-Path $Copie 'backend'
$VenvPython = Join-Path $Backend '.venv\Scripts\python.exe'
Set-Location $Backend
if (-not (Test-Path $VenvPython)) { Lancer $Python @('-m', 'venv', '.venv') 'creation du venv' }
Lancer $VenvPython @('-m', 'pip', 'install', '--quiet', '--disable-pip-version-check', '-r', 'requirements.txt') 'installation des dependances Python'
Lancer $VenvPython @('-m', 'pytest', '-q') 'tests de l API'
Ok 'API installee et testee'

# ------------------------------------------------------------------ 7. Application
Etape '7/7 Application Flutter (version web) puis demarrage'
$App = Join-Path $Copie 'rx_care'
Set-Location $App
Lancer 'flutter' @('create', '--org', 'tn.supcom', '--project-name', 'rx_care', '--platforms', 'android,ios,web', '.') 'flutter create'
Lancer 'flutter' @('pub', 'get') 'flutter pub get'
& flutter analyze 2>&1 | ForEach-Object { "$_" } | Out-Host   # informatif, ne bloque pas
Lancer 'flutter' @('test') 'flutter test'
Lancer 'flutter' @('build', 'web', '--release', '--base-href', '/app/') 'flutter build web'

# Arrete une ancienne API (ou l'ancien serveur web du port 5000) pour repartir de zero
foreach ($port in 8000, 5000) {
    Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue |
        ForEach-Object { Stop-Process -Id $_.OwningProcess -Force -ErrorAction SilentlyContinue }
}
Start-Sleep 1
# L'API sert aussi l'application compilee sur http://localhost:8000/app
Start-Process -FilePath $VenvPython -ArgumentList @('-m', 'uvicorn', 'app.main:app', '--host', '0.0.0.0', '--port', '8000') -WorkingDirectory $Backend -WindowStyle Minimized
if (-not (Attendre-Url 'http://localhost:8000/app/' 40)) { Echec "l'API ne repond pas sur http://localhost:8000" }
Ok 'API en ligne : http://localhost:8000/docs'
Ok 'Application : http://localhost:8000/app'

Write-Host "`nTERMINE : RX Care tourne." -ForegroundColor Green
Write-Host "  Application : http://localhost:8000/app"
Write-Host "  API         : http://localhost:8000/docs"
Start-Process 'http://localhost:8000/app/'
Stop-Transcript | Out-Null

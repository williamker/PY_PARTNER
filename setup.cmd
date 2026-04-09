@echo off
setlocal enabledelayedexpansion

:: Demander le nom du nouveau traitement
set /p NEW_TREATMENT_NAME=Entrez le nom du nouveau traitement (exemple : PY_NOM_NOUVEAU_TRAITEMENT) :

:: Renommer le répertoire cloné
echo Renommage du répertoire en %NEW_TREATMENT_NAME%...
ren py_template %NEW_TREATMENT_NAME%

:: Accéder au nouveau répertoire
cd %NEW_TREATMENT_NAME%

:: Stocker le chemin du répertoire racine (celui où le repo a été cloné)
set REPO_PATH=%CD%

:: Initialiser un nouveau dépôt Git
echo Initialisation du dépôt Git...
rm -rf .git
git init

:: Ajouter tous les fichiers et effectuer le premier commit
echo Ajout des fichiers et premier commit...
git add .
git commit -m "Initial commit"

:: --- Partie launcher : renommer et modifier PY_TEMPLATE.cmd ---

:: Renommer le fichier launcher dans le dossier "launcher"
echo Renommage du fichier launcher...
ren "launcher\PY_TEMPLATE.cmd" "%NEW_TREATMENT_NAME%.cmd"

:: Modifier uniquement les lignes spécifiques dans le fichier launcher renommé
echo Modification du contenu du fichier launcher...

:: Remplacer la ligne débutant par "set PROG_NAME=" par la nouvelle valeur
powershell -Command "(Get-Content 'launcher\%NEW_TREATMENT_NAME%.cmd') -replace '^set PROG_NAME=.*', 'set PROG_NAME=%NEW_TREATMENT_NAME%' | Set-Content 'launcher\%NEW_TREATMENT_NAME%.cmd'"

:: Remplacer la ligne débutant par "set SCRIPTS_DIR=" par le chemin racine du repo
powershell -Command "(Get-Content 'launcher\%NEW_TREATMENT_NAME%.cmd') -replace '^set SCRIPTS_DIR=.*', 'set SCRIPTS_DIR=%REPO_PATH%' | Set-Content 'launcher\%NEW_TREATMENT_NAME%.cmd'"

:: --- Partie main.py : modifier le nom du traitement dans le programme ---

echo Modification du fichier main.py dans le répertoire programs...
powershell -Command "(Get-Content 'programs\main.py') -replace '^progName\s*=\s*\"[^\"]*\"', 'progName       = \"%NEW_TREATMENT_NAME%\"' | Set-Content 'programs\main.py'"

echo Le setup complet du nouveau traitement %NEW_TREATMENT_NAME% est terminé.
pause
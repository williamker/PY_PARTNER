@echo off
REM Définir les chemins (modifier uniquement le nom du programme)
set PROG_NAME=PY_PARTNER
set SCRIPTS_DIR=D:/SCRIPTS/%PROG_NAME%
set LAUNCHER_DIR=%SCRIPTS_DIR%/launcher
set VENVS_DIR=%SCRIPTS_DIR%/venvs
set PYTHON=%VENVS_DIR%/.venv/Scripts/python.exe
set REQUIREMENTS=%SCRIPTS_DIR%/requirements.txt
set PROGRAMS_DIR=%SCRIPTS_DIR%/programs

REM Créer l'environnement virtuel
echo Création de l'environnement virtuel...
py -m venv "%VENVS_DIR%/.venv"
if %errorlevel% neq 0 (
    echo Erreur lors de la création de l'environnement virtuel
    exit /b %errorlevel%
)

REM Activer l'environnement virtuel
echo Activation de l'environnement virtuel...
call "%VENVS_DIR%/.venv/Scripts/activate"
if %errorlevel% neq 0 (
    echo Erreur lors de l'activation de l'environnement virtuel
    exit /b %errorlevel%
)

REM Installer les dépendances
echo Installation des dépendances...
if exist "%REQUIREMENTS%" (
    echo test installation
    pip install --trusted-host pypi.org --trusted-host pypi.python.org --trusted-host files.pythonhosted.org -r "%REQUIREMENTS%"
)
if %errorlevel% neq 0 (
    echo Erreur lors de l'installation des dépendances
    exit /b %errorlevel%
)

REM START PY ----------------------------------------------------------------------------------------------
REM Se repositionner dans le répertoire des programmes
echo Déplacement vers le répertoire des programmes...
cd /d "%PROGRAMS_DIR%"
if %errorlevel% neq 0 (
    echo Erreur lors du déplacement vers le répertoire des programmes
    exit /b %errorlevel%
)

REM Lancer le programme Python
echo Lancement du programme Python...
"%PYTHON%" main_quot.py
if %errorlevel% neq 0 (
    echo Erreur lors du lancement du programme Python
    exit /b %errorlevel%
)

IF %ERRORLEVEL% NEQ 0 (
    REM Handle specific error codes
    IF %ERRORLEVEL% EQU 2 (
        echo [ERREUR] Le programme a retourné un code erreur 2.
    ) ELSE (
        echo [ERREUR] Le programme a retourné un code erreur inconnu : %ERRORLEVEL%.
    )
    REM Exit with the same error code
    exit /b %ERRORLEVEL%
)

REM Deactivate the virtual environment (optional)
deactivate
REM END PY ----------------------------------------------------------------------------------------------
exit /b

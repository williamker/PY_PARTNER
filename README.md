# PY_PARTNER

## Description

`PY_PARTNER` est un pipeline ETL batch automatisé développé en Python pour l'extraction et la livraison de données assurantielles depuis une base SQL Server vers un tiers prestataire.

Le programme gère deux fréquences de traitement :
- **Hebdomadaire** (`main_heb.py`) : extraction complète du stock de contrats et d'assurés actifs.
- **Quotidien** (`main_quot.py`) : extraction incrémentale (delta) des modifications de la veille + extraction des dossiers de sinistres prévoyance mis à jour.

## Structure du dépôt

```
PY_PARTNER/
├── input/              # Fichiers d'entrée (non versionnés)
├── output/             # Fichiers de sortie CSV (non versionnés)
├── logs/               # Fichiers de logs horodatés (non versionnés)
├── venvs/              # Environnements virtuels Python (non versionnés)
├── programs/
│   ├── main_heb.py     # Script ETL hebdomadaire (stock complet)
│   ├── main_quot.py    # Script ETL quotidien (delta + sinistres)
│   └── utils.py        # Fonctions utilitaires (logger, CSV, déchiffrement)
├── sql/
│   ├── SQL_01_STOCK.sql             # Requête stock hebdomadaire
│   ├── SQL_02_DELTA.sql             # Requête delta quotidien
│   └── SQL_03_CLAIMS_PREVOYANCE.sql # Requête sinistres prévoyance
├── launcher/
│   ├── PY_PARTNER_HEBDOMADAIRE.cmd   # Script de lancement hebdomadaire
│   └── PY_PARTNER_QUOTIDIEN.cmd      # Script de lancement quotidien
├── config.ini          # Configuration (non versionné — voir .gitignore)
├── requirements.txt
└── .gitignore
```

## Fonctionnement

1. Le launcher `.cmd` crée l'environnement virtuel, installe les dépendances, puis lance le script Python correspondant.
2. Le script Python lit `config.ini` pour récupérer les paramètres de connexion SQL Server et les chemins d'entrée/sortie.
3. Il exécute le(s) fichier(s) SQL, charge les résultats dans un DataFrame pandas et génère un CSV délimité par `;` en UTF-8.
4. Les logs sont écrits dans `logs/` avec horodatage.

## Configuration

Le fichier `config.ini` (non versionné) doit être créé manuellement selon ce modèle :

```ini
[settings]
ENV = dev

[sid.dev]
server   = <server_name>
username = <username>
password = <encrypted_password>
database = <database_name>
driver   = ODBC Driver 17 for SQL Server

[path.dev]
input_path  = D:/SCRIPTS/PY_PARTNER/input
output_path = D:/SCRIPTS/PY_PARTNER/output
```

> Le mot de passe est chiffré via l'API Windows DPAPI (`win32crypt`). La fonction `decrypt_data()` dans `utils.py` se charge du déchiffrement à l'exécution.

## Prérequis

- Python 3.8+
- Windows (DPAPI requis pour le déchiffrement du mot de passe)
- Pilote ODBC SQL Server installé
- Projet cloné dans `D:/SCRIPTS/PY_PARTNER` (ou adapter le chemin dans les launchers)

## Installation

```bash
# Cloner le dépôt
git clone https://github.com/<votre-compte>/PY_PARTNER.git
cd PY_PARTNER

# Créer et activer l'environnement virtuel manuellement (ou utiliser le launcher)
py -m venv venvs/.venv
venvs/.venv/Scripts/activate

# Installer les dépendances
pip install -r requirements.txt
```

## Lancement

```bash
# Traitement hebdomadaire
launcher\PY_PARTNER_HEBDOMADAIRE.cmd

# Traitement quotidien
launcher\PY_PARTNER_QUOTIDIEN.cmd
```

## Fichiers de sortie

| Fichier                              | Fréquence    | Contenu                                   |
|--------------------------------------|--------------|-------------------------------------------|
| `01_YYYYMMDD_STOCK.csv`              | Hebdomadaire | Stock complet des assurés et contrats     |
| `02_YYYYMMDD_DELTA.csv`              | Quotidien    | Modifications de la veille                |
| `03_YYYYMMDD_CLAIMS_PREVOYANCE.csv`  | Quotidien    | Dossiers sinistres prévoyance mis à jour  |

## Technologies

- Python 3 · pandas · pyodbc · configparser
- SQL Server (requêtes CTEs complexes, fenêtrage, delta par date de MAJ)
- Windows Task Scheduler + scripts `.cmd` pour l'automatisation
- Windows DPAPI pour le stockage sécurisé des credentials

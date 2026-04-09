import pandas as pd
import configparser
import pyodbc
import datetime
import time
import sys
import os

from utils import setup_logger, save_output, decrypt_data

# Définition du chemin du fichier config.ini
BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONFIG_PATH = os.path.join(BASE_DIR, 'config.ini')

# Chargement du fichier de configuration
config = configparser.ConfigParser()
config.read(CONFIG_PATH)

# init paths & dates instance
progName =      "PY_PARTNER"   # Modifier le nom du programme
environnement = config.get('settings', 'ENV')

# Construire le chemin du fichier SQL
SQL_DIR = os.path.join(BASE_DIR, 'sql')
log_dir = os.path.join(BASE_DIR, "logs")

input_path=config.get(f'path.{environnement}', 'input_path', fallback='input_path')
output_path=config.get(f'path.{environnement}', 'output_path', fallback='output_path')

def format_time(seconds):
    """Convertit un temps en secondes en un format lisible (heures:minutes:secondes)."""
    hours = int(seconds // 3600)
    minutes = int((seconds % 3600) // 60)
    seconds = seconds % 60
    return f"{hours:02d}:{minutes:02d}:{seconds:.2f}"

def get_data(log, sql_path):
    ## Si le MDP est crypté
    password = config.get(f'sid.{environnement}', 'password', fallback='password')
    decrypted_password = decrypt_data(password)
    ##

    try:
        conn = pyodbc.connect(
            server=config.get(f'sid.{environnement}', 'server', fallback='server'),
            user=config.get(f'sid.{environnement}', 'username', fallback='username'),
            database=config.get(f'sid.{environnement}', 'database', fallback='database'),
            driver=config.get(f'sid.{environnement}', 'driver', fallback='driver'),
            password=decrypted_password
            #host=config.get(f'sid.{environnement}', 'host', fallback='host'),
            #port=config.get(f'sid.{environnement}', 'port', fallback='port')
        )
        log.info(f"Connecté avec succes au SID.")
        # Lire le fichier SQL
        log.info(f"Connecté avec succès au SID ({os.path.basename(sql_path)})")

        # Lecture du SQL (UTF-8 puis CP1252 en fallback)
        try:
            with open(sql_path, 'r', encoding='utf-8') as f:
                sql_query = f.read()
        except UnicodeDecodeError:
            log.warning("Lecture en utf-8 impossible, essai CP1252…")
            with open(sql_path, 'r', encoding='cp1252') as f:
                sql_query = f.read()

        df = pd.read_sql_query(sql_query, conn)
        conn.close()
        return df

    except Exception as e:
        log.error(f"Erreur exécution requête {os.path.basename(sql_path)}: {e}")
        return None


def main():
    # Création de l'instance du logger
    log = setup_logger(prog_name=progName)
    log.info(f"Start {progName}")

    # Début du chronomètre
    start_time = time.time()
    today = datetime.date.today()
    first = today.replace(day=1)  # Premier jour du mois actuel
    last_month = first - datetime.timedelta(days=1)  # Dernier jour du mois précédent
    year = last_month.strftime('%Y')
    month = last_month.strftime('%m')

    filename_date = today.strftime('%Y%m%d')
    ####################
    # START PROCESSING #
    ####################
    jobs = [
        ('SQL_02_DELTA.sql', '02', 'DELTA'),
        ('SQL_03_CLAIMS_PREVOYANCE.sql', '03', 'CLAIMS_PREVOYANCE'),
    ]

    for sql_file, prefix, suffix in jobs:
        log.info(f"--- Extraction {prefix}_{suffix} ---")
        sql_path = os.path.join(SQL_DIR, sql_file)

        df = get_data(log, sql_path)
        if df is None:
            log.error(f"Aucune donnée récupérée pour {sql_file}, arrêt du programme.")
            sys.exit(1)
    # save data to output directory
        try:
            save_output(
                df=df,
                file_directory=output_path,
                file_name=f"{prefix}_{filename_date}_{suffix}",
                extension="csv",
                is_extension=True,
                is_date=False,
                header=True,
                sep=";",
                encoding="utf8"
            )
            log.info(f"Fichier {prefix}_{suffix} créé avec succès.")
        except Exception as e:
            log.error(f"[{progName}] - Erreur sauvegarde {prefix}_{suffix} : {e}")
            sys.exit(1)

    end_time = time.time()
    total_time = end_time - start_time
    log.info(f"Temps de traitement total : {format_time(total_time)}")
    log.info(f"End {progName}")

if __name__ == "__main__":
    main()

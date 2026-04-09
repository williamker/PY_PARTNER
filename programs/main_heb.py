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
sql_file_path = os.path.join(BASE_DIR, "sql", "SQL_01_STOCK.sql")
log_dir = os.path.join(BASE_DIR, "logs")

input_path=config.get(f'path.{environnement}', 'input_path', fallback='input_path')
output_path=config.get(f'path.{environnement}', 'output_path', fallback='output_path')

def format_time(seconds):
    """Convertit un temps en secondes en un format lisible (heures:minutes:secondes)."""
    hours = int(seconds // 3600)
    minutes = int((seconds % 3600) // 60)
    seconds = seconds % 60
    return f"{hours:02d}:{minutes:02d}:{seconds:.2f}"

def get_data(log):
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
        with open(sql_file_path, "r", encoding="utf-8") as file:
            sql_query = file.read()

        df = pd.read_sql_query(sql_query, conn)

        conn.close()
        return df
    except Exception as e:
        log.error(f"Erreur lors de l'exécution de la requête : {e}")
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

    # Récupération des données
    df_data = get_data(log)

    # ...

    # save data to output directory
    try:
        file = save_output(
            df=df_data,
            file_directory=output_path,
            file_name=f'01_{filename_date}_STOCK',
            extension="csv",
            is_extension=True,
            is_date=False,
            header=True,
            sep=";",
            encoding="utf8"
        )
        log.info(f"Le fichier de sortie a été créé.")
    except KeyError:
        log.error(f"Erreur liée à la clé: {e}")
        sys.exit(1)
    except Exception as e:
        log.error(f"[{progName}] - Erreur lors de la sauvegarde du fichier: {e}")
        sys.exit(1)

    ##################
    # END PROCESSING #
    ##################

    # Fin du chronomètre
    end_time = time.time()

    # Calcul du temps de traitement total
    total_time = end_time - start_time

    # Affichage du temps de traitement
    log.info(f"Temps de traitement total : {format_time(total_time)}")
    log.info(f"End {progName}.")

if __name__ == "__main__":

    main()

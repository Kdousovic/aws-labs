"""TaskBoard : taches stockees dans PostgreSQL, mot de passe lu dans Secrets Manager."""
import json
import os
import ssl
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import boto3
import pg8000.native

PORT = int(os.environ.get("PORT", "80"))
DB_HOST = os.environ["DB_HOST"]
DB_NAME = os.environ["DB_NAME"]
SECRET_ARN = os.environ["SECRET_ARN"]
# Verifie le certificat et le nom du serveur
TLS = ssl.create_default_context(cafile=os.environ.get("DB_CA", "/etc/rds-ca.pem"))

secrets = boto3.client("secretsmanager")

PAGE = """<!DOCTYPE html>
<html lang="fr">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>TaskBoard</title>
  <style>
    body { font-family: system-ui, sans-serif; max-width: 36rem; margin: 3rem auto; padding: 0 1rem; }
    h1 { border-bottom: 3px solid #ff9900; }
    input { padding: .5rem; width: 70%; }
    button { padding: .5rem 1rem; }
  </style>
</head>
<body>
  <h1>TaskBoard</h1>
  <form id="ajout">
    <input id="titre" placeholder="Nouvelle tâche" maxlength="200" required>
    <button>Ajouter</button>
  </form>
  <ul id="liste"></ul>
  <script>
    async function afficher() {
      const taches = await (await fetch("/api/tasks")).json();
      liste.replaceChildren(...taches.map(t => {
        const li = document.createElement("li");
        li.textContent = t.title;
        return li;
      }));
    }
    ajout.onsubmit = async e => {
      e.preventDefault();
      await fetch("/api/tasks", {
        method: "POST",
        headers: {"Content-Type": "application/json"},
        body: JSON.stringify({title: titre.value})
      });
      titre.value = "";
      afficher();
    };
    afficher();
  </script>
</body>
</html>
"""


def connexion():
    # Lu a chaque connexion : le mot de passe gere par RDS est change automatiquement
    secret = json.loads(secrets.get_secret_value(SecretId=SECRET_ARN)["SecretString"])
    return pg8000.native.Connection(
        secret["username"], password=secret["password"], host=DB_HOST,
        database=DB_NAME, ssl_context=TLS, timeout=5,
    )


def requete_sql(sql, **parametres):
    conn = connexion()
    try:
        return conn.run(sql, **parametres)
    finally:
        conn.close()


def preparer_table():
    """Cree la table au demarrage ; reessaie tant que la base ne repond pas."""
    while True:
        try:
            requete_sql(
                "CREATE TABLE IF NOT EXISTS tasks ("
                "id serial PRIMARY KEY, title text NOT NULL, done boolean NOT NULL DEFAULT false)"
            )
            print("table prete", flush=True)
            return
        except Exception as erreur:
            print("base injoignable :", erreur, flush=True)
            time.sleep(10)


def tache(ligne):
    return {"id": ligne[0], "title": ligne[1], "done": ligne[2]}


def lire_taches():
    return [tache(l) for l in requete_sql("SELECT id, title, done FROM tasks ORDER BY id")]


def ajouter_tache(titre):
    lignes = requete_sql(
        "INSERT INTO tasks (title) VALUES (:titre) RETURNING id, title, done", titre=titre
    )
    return tache(lignes[0])


class Requete(BaseHTTPRequestHandler):
    timeout = 10

    def repondre(self, code, corps, type_contenu="application/json"):
        if not isinstance(corps, str):
            corps = json.dumps(corps, ensure_ascii=False)
        donnees = corps.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", type_contenu + "; charset=utf-8")
        self.send_header("Content-Length", str(len(donnees)))
        self.end_headers()
        self.wfile.write(donnees)

    def avec_base(self, code, action, *arguments):
        try:
            resultat = action(*arguments)
        except Exception as erreur:
            print("erreur base :", erreur, flush=True)
            self.repondre(503, {"error": "base indisponible"})
            return
        self.repondre(code, resultat)

    def do_GET(self):
        if self.path == "/":
            self.repondre(200, PAGE, "text/html")
        elif self.path == "/api/tasks":
            self.avec_base(200, lire_taches)
        elif self.path == "/health":
            self.repondre(200, {"status": "ok"})
        else:
            self.repondre(404, {"error": "introuvable"})

    def do_POST(self):
        if self.path != "/api/tasks":
            self.repondre(404, {"error": "introuvable"})
            return
        try:
            taille = int(self.headers.get("Content-Length", 0))
            if not 0 < taille <= 10_000:
                raise ValueError
            titre = json.loads(self.rfile.read(taille))["title"].strip()
            if not 0 < len(titre) <= 200:
                raise ValueError
        except (ValueError, KeyError, TypeError, AttributeError):
            self.repondre(400, {"error": "attendu : {\"title\": \"...\"} (1 a 200 caracteres)"})
            return
        self.avec_base(201, ajouter_tache, titre)


if __name__ == "__main__":
    threading.Thread(target=preparer_table, daemon=True).start()
    print(f"TaskBoard sur le port {PORT}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Requete).serve_forever()

"""TaskBoard : petite application de suivi de taches (Python standard uniquement)."""
import json
import os
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

PORT = int(os.environ.get("PORT", "80"))
TASKS_FILE = Path(os.environ.get("TASKS_FILE", Path(__file__).with_name("tasks.json")))
verrou = threading.Lock()  # une seule ecriture a la fois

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


def lire_taches():
    if not TASKS_FILE.exists():
        return []
    return json.loads(TASKS_FILE.read_text(encoding="utf-8"))


def ajouter_tache(titre):
    with verrou:
        taches = lire_taches()
        tache = {"id": len(taches) + 1, "title": titre, "done": False}
        taches.append(tache)
        # ecriture puis remplacement : un lecteur ne voit jamais un fichier a moitie ecrit
        temporaire = TASKS_FILE.with_suffix(".tmp")
        temporaire.write_text(json.dumps(taches, ensure_ascii=False), encoding="utf-8")
        os.replace(temporaire, TASKS_FILE)
    return tache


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

    def do_GET(self):
        if self.path == "/":
            self.repondre(200, PAGE, "text/html")
        elif self.path == "/api/tasks":
            self.repondre(200, lire_taches())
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
        self.repondre(201, ajouter_tache(titre))


if __name__ == "__main__":
    print(f"TaskBoard sur le port {PORT}")
    ThreadingHTTPServer(("0.0.0.0", PORT), Requete).serve_forever()

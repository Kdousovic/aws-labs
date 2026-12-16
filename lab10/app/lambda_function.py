"""TaskBoard sans serveur : GET /tasks et POST /tasks, les tâches sont dans un objet S3."""
import base64
import json
import os
import uuid
from datetime import datetime, timezone

import boto3

# Créé une seule fois par environnement d'exécution, puis réutilisé (démarrage à chaud)
s3 = boto3.client("s3")
BUCKET = os.environ["BUCKET"]
CLE = "tasks.json"


def reponse(code, corps):
    return {
        "statusCode": code,
        "headers": {"Content-Type": "application/json; charset=utf-8"},
        "body": json.dumps(corps, ensure_ascii=False),
    }


def lire_taches():
    try:
        objet = s3.get_object(Bucket=BUCKET, Key=CLE)
    except s3.exceptions.NoSuchKey:
        return []
    return json.loads(objet["Body"].read())


def ecrire_taches(taches):
    s3.put_object(Bucket=BUCKET, Key=CLE, ContentType="application/json",
                  Body=json.dumps(taches, ensure_ascii=False).encode("utf-8"))


def lire_titre(event):
    """Titre du corps {"title": "..."}, ou None si le corps est invalide."""
    corps = event.get("body") or ""
    try:
        if event.get("isBase64Encoded"):
            corps = base64.b64decode(corps).decode("utf-8")
        titre = json.loads(corps)["title"].strip()
    except (ValueError, KeyError, TypeError, AttributeError):
        return None
    return titre if 0 < len(titre) <= 200 else None


def traiter(methode, chemin, event):
    if chemin != "/tasks":
        return reponse(404, {"error": "introuvable"})
    if methode == "GET":
        return reponse(200, lire_taches())
    if methode == "POST":
        titre = lire_titre(event)
        if titre is None:
            return reponse(400, {"error": 'attendu : {"title": "..."} (1 a 200 caracteres)'})
        taches = lire_taches()
        tache = {"id": uuid.uuid4().hex[:8], "title": titre,
                 "date": datetime.now(timezone.utc).isoformat(timespec="seconds")}
        taches.append(tache)
        ecrire_taches(taches)
        return reponse(201, tache)
    return reponse(405, {"error": "methode non autorisee"})


def handler(event, context):
    # Format d'événement d'une HTTP API (payload 2.0)
    methode = event.get("requestContext", {}).get("http", {}).get("method", "?")
    chemin = event.get("rawPath", "?")
    try:
        resultat = traiter(methode, chemin, event)
    except Exception as erreur:
        print(f"ERROR {methode} {chemin} : {type(erreur).__name__} : {erreur}")
        return reponse(500, {"error": "erreur interne"})
    print(f"{methode} {chemin} -> {resultat['statusCode']}")
    return resultat

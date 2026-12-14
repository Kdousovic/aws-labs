"""Lit un secret et affiche seulement ses 4 premiers caracteres.

Aucune cle dans le code : boto3 utilise le role de l'instance.
Usage : python lire_secret.py <nom-du-secret>
"""
import sys

import boto3
from botocore.exceptions import ClientError

if len(sys.argv) != 2:
    sys.exit("Usage : python lire_secret.py <nom-du-secret>")

client = boto3.client("secretsmanager", region_name="us-east-1")

try:
    valeur = client.get_secret_value(SecretId=sys.argv[1])["SecretString"]
except ClientError as erreur:
    sys.exit(f"Refus : {erreur.response['Error']['Code']}")

print(f"{valeur[:4]}**** ({len(valeur)} caracteres)")

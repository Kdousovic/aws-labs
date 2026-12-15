# Lance la panne du lab 7. Il n'affiche pas laquelle : c'est à vous de la retrouver.
# Ne lisez pas la suite de ce fichier avant d'avoir cherché.
# Lancer avec : bash panne.sh   (après source ../env.sh, bash preparer.sh terminé)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

if [ "$SG_APP" = None ] || [ "$TG_ARN" = None ]; then
  echo "Environnement absent : lancez d'abord bash preparer.sh" >&2
  exit 1
fi

aws ec2 revoke-security-group-ingress --group-id "$SG_APP" --protocol tcp --port 80 \
  --source-group "$SG_ALB" >/dev/null

echo "Panne lancée. Attendez 1 à 2 minutes avant de constater."

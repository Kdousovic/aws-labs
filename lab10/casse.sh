# Étape 7 : provoque une panne. Ne le lisez pas avant d'avoir trouvé la cause.
# Lancer avec : bash casse.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

aws iam delete-role-policy --role-name "$ROLE_NOM" --policy-name s3-tasks
echo "Panne lancée. Attendez 30 secondes, puis refaites un POST."

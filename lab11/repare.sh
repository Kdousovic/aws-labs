# Répare la panne de casse.sh. Relançable sans risque.
# Lancer avec : bash repare.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

if ! sortie=$(aws ec2 authorize-security-group-ingress --group-id "$SG_ALB" \
    --protocol tcp --port 443 --cidr 0.0.0.0/0 2>&1); then
  grep -q InvalidPermission.Duplicate <<< "$sortie" || { echo "$sortie" >&2; exit 1; }
fi
echo "Réparé. Testez de nouveau le HTTPS."

# Bonus : provoque une panne. Ne le lisez pas avant d'avoir trouvé la cause.
# Lancer avec : bash casse.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

aws ec2 revoke-security-group-ingress --group-id "$SG_ALB" --protocol tcp --port 443 --cidr 0.0.0.0/0 >/dev/null
echo "Panne lancée. Testez le HTTPS."

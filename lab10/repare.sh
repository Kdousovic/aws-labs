# Répare la panne de casse.sh.
# Lancer avec : bash repare.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
bash role.sh
echo "Réparé. Attendez 30 secondes, puis refaites un POST."

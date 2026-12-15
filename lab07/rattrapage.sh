# Ramène le lab 7 à l'état de départ : crée ce qui manque (réseau compris) et supprime les pannes.
# Relançable sans risque. Lancer avec : bash rattrapage.sh   (après source ../env.sh). Compter 10 à 15 minutes.
set -euo pipefail
cd "$(dirname "$0")"

bash preparer.sh
bash corriger.sh
echo "Prêt. Faites maintenant : source ids.sh"

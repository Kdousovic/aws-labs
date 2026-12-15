# Ramène le lab 7 à l'état de départ : crée ce qui manque (réseau compris) et supprime les pannes.
# Relançable sans risque. Lancer avec : bash rattrapage.sh   (après source ../env.sh). Compter 10 à 15 minutes.
set -euo pipefail
cd "$(dirname "$0")"

# Corriger d'abord : avec une panne active, preparer.sh attendrait des cibles saines sans jamais les voir.
# Sans environnement existant, corriger.sh échoue sans conséquence.
bash corriger.sh >/dev/null 2>&1 || true
bash preparer.sh
echo "Prêt. Faites maintenant : source ids.sh"

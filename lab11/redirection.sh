# Étape 6 : le listener 80 redirige vers le HTTPS (301). Relançable sans risque.
# Lancer avec : bash redirection.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

[ "$LISTENER_HTTPS" != None ] || { echo "Listener 443 absent : faites l'étape 5." >&2; exit 1; }

aws elbv2 modify-listener --listener-arn "$LISTENER_HTTP" --default-actions \
  '[{"Type":"redirect","RedirectConfig":{"Protocol":"HTTPS","Port":"443","StatusCode":"HTTP_301"}}]' >/dev/null
echo "Attente de la prise en compte (20 secondes)..."
sleep 20
echo "Prêt : http://$NOM redirige vers https://$NOM"

# Étape 3 : crée l'enregistrement alias app.<prenom>.taskboards.click vers l'ALB. Relançable sans risque.
# Lancer avec : bash alias.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

[ "$ZONE_ID" != None ] || { echo "Zone $SOUS introuvable : prévenez le formateur." >&2; exit 1; }
[ "$ALB_DNS" != None ] || { echo "ALB absent : faites l'étape 1." >&2; exit 1; }

changement=$(aws route53 change-resource-record-sets --hosted-zone-id "$ZONE_ID" --change-batch "{
  \"Changes\": [{
    \"Action\": \"UPSERT\",
    \"ResourceRecordSet\": {
      \"Name\": \"$NOM\",
      \"Type\": \"A\",
      \"AliasTarget\": {
        \"HostedZoneId\": \"$ALB_ZONE\",
        \"DNSName\": \"$ALB_DNS\",
        \"EvaluateTargetHealth\": false
      }
    }
  }]
}" --query ChangeInfo.Id --output text | tr -d '\r')

echo "Attente de la diffusion dans Route 53 (environ 1 minute)..."
aws route53 wait resource-record-sets-changed --id "$changement"
echo "Prêt : $NOM pointe vers $ALB_DNS"

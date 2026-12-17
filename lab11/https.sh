# Étape 5 : ajoute le listener 443 (HTTPS) avec le certificat. Relançable sans risque.
# Lancer avec : bash https.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

[ "$CERT_ARN" != None ] || { echo "Certificat absent : faites l'étape 4." >&2; exit 1; }
statut=$(aws acm describe-certificate --certificate-arn "$CERT_ARN" \
  --query Certificate.Status --output text | tr -d '\r')
[ "$statut" = ISSUED ] || { echo "Certificat pas encore émis (état : $statut). Terminez l'étape 4." >&2; exit 1; }

if [ "$LISTENER_HTTPS" = None ]; then
  aws elbv2 create-listener --load-balancer-arn "$ALB_ARN" --protocol HTTPS --port 443 \
    --certificates "CertificateArn=$CERT_ARN" --ssl-policy ELBSecurityPolicy-TLS13-1-2-2021-06 \
    --default-actions "Type=forward,TargetGroupArn=$TG_ARN" >/dev/null
fi
echo "Attente de la prise en compte (20 secondes)..."
sleep 20
echo "Prêt : https://$NOM"

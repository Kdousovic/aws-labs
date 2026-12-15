# Dernier recours : remet l'environnement du lab 7 en état sain (panne de base et panne bonus).
# Lancer avec : bash corriger.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

if [ "$SG_APP" = None ] || [ "$TG_ARN" = None ]; then
  echo "Environnement absent : lancez d'abord bash preparer.sh" >&2
  exit 1
fi

# Règle ALB vers instances (ignorée si elle existe déjà)
if ! sortie=$(aws ec2 authorize-security-group-ingress --group-id "$SG_APP" --protocol tcp --port 80 \
    --source-group "$SG_ALB" 2>&1); then
  grep -q InvalidPermission.Duplicate <<< "$sortie" || { echo "$sortie" >&2; exit 1; }
fi

# Chemin du health check
aws elbv2 modify-target-group --target-group-arn "$TG_ARN" --health-check-path /health >/dev/null

# Remplacement des instances actif, application démarrée (sans effet si elle tourne déjà)
aws autoscaling resume-processes --auto-scaling-group-name "$ASG_NOM" --scaling-processes ReplaceUnhealthy
if [ "$INSTANCES" != None ]; then
  aws ssm send-command --document-name AWS-RunShellScript --instance-ids $INSTANCES \
    --parameters '{"commands":["systemctl start taskboard"]}' >/dev/null ||
    echo "Run Command ignoré (agent SSM pas prêt)."
fi

echo "Correction appliquée. Attendez 1 minute que les cibles redeviennent saines."

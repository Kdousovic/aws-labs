# Facultatif : arrête l'application sur UNE instance avec Run Command. Elle n'affiche pas laquelle.
# Le groupe Auto Scaling doit d'abord avoir le remplacement suspendu, sinon il termine l'instance
# et la panne disparaît (voir le README).
# Lancer avec : bash panne2.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

if [ "$ASG" = None ]; then
  echo "Environnement absent : lancez d'abord bash preparer.sh" >&2
  exit 1
fi

suspendu=$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG_NOM" \
  --query "AutoScalingGroups[0].SuspendedProcesses[?ProcessName=='ReplaceUnhealthy'].ProcessName" \
  --output text | tr -d '\r')
if [ -z "$suspendu" ]; then
  echo "Le remplacement des instances est encore actif : suspendez-le d'abord (étape B du README)." >&2
  exit 1
fi

cible=$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG_NOM" \
  --query "AutoScalingGroups[0].Instances[?LifecycleState=='InService'].InstanceId | [0]" \
  --output text | tr -d '\r')
if [ "$cible" = None ] || [ -z "$cible" ]; then
  echo "Aucune instance en service." >&2
  exit 1
fi

aws ssm send-command --document-name AWS-RunShellScript --instance-ids "$cible" \
  --parameters '{"commands":["systemctl stop taskboard"]}' >/dev/null

echo "Panne 2 lancée. Attendez 1 minute avant de constater."

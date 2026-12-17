# Étape 1 : recrée l'environnement web (2 instances TaskBoard derrière un ALB, en HTTP). Relançable sans risque.
# Lancer avec : bash preparer.sh   (après source ../env.sh). Compter 3 à 5 minutes.
# L'ALB et les instances sont facturés à l'heure : faites le nettoyage (bash supprimer.sh) à la fin.
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

if [ "$VPC" = None ] || [ "$SUBNET_PUB_A" = None ] || [ "$SUBNET_PUB_B" = None ]; then
  echo "VPC du lab 3 introuvable. Voir « Si ça bloque » dans le README." >&2
  exit 1
fi

lire() { "$@" --output text | tr -d '\r'; }
tags() { echo "ResourceType=$1,Tags=[{Key=Name,Value=$2}]"; }
autoriser() {  # ajoute une règle entrante ; ignore si elle existe déjà
  local sortie
  if ! sortie=$(aws ec2 authorize-security-group-ingress "$@" 2>&1); then
    grep -q InvalidPermission.Duplicate <<< "$sortie" || { echo "$sortie" >&2; return 1; }
  fi
}

# --- Security groups : l'ALB depuis Internet, les instances depuis l'ALB seulement ---
[ "$SG_ALB" != None ] || SG_ALB=$(lire aws ec2 create-security-group --group-name "$SG_ALB_NOM" \
  --description "TaskBoard ALB" --vpc-id "$VPC" --tag-specifications "$(tags security-group "$SG_ALB_NOM")" \
  --query GroupId)
[ "$SG_APP" != None ] || SG_APP=$(lire aws ec2 create-security-group --group-name "$SG_APP_NOM" \
  --description "TaskBoard instances" --vpc-id "$VPC" --tag-specifications "$(tags security-group "$SG_APP_NOM")" \
  --query GroupId)
autoriser --group-id "$SG_ALB" --protocol tcp --port 80 --cidr 0.0.0.0/0
autoriser --group-id "$SG_ALB" --protocol tcp --port 443 --cidr 0.0.0.0/0
autoriser --group-id "$SG_APP" --protocol tcp --port 80 --source-group "$SG_ALB"
echo "Security groups prêts."

# --- Deux instances : même AMI et même user-data que le lab 4 -----------------------
instance() {  # instance <nom> <sous-réseau> : affiche l'identifiant, crée l'instance si besoin
  local id
  id=$(lire_ou_none aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=$1" "Name=instance-state-name,Values=pending,running" \
    --query "Reservations[0].Instances[0].InstanceId")
  [ "$id" != None ] || id=$(lire aws ec2 run-instances --image-id "$AMI" --instance-type t3.micro \
    --subnet-id "$2" --security-group-ids "$SG_APP" --associate-public-ip-address \
    --user-data file://../lab04/user-data.sh --metadata-options HttpTokens=required \
    --tag-specifications "$(tags instance "$1")" --query "Instances[0].InstanceId")
  echo "$id"
}
I_A=$(instance "lab-$PRENOM-web-a" "$SUBNET_PUB_A")
I_B=$(instance "lab-$PRENOM-web-b" "$SUBNET_PUB_B")
echo "Instances : $I_A $I_B"
aws ec2 wait instance-running --instance-ids "$I_A" "$I_B"

# --- Target group, ALB, listener 80 -------------------------------------------------
[ "$TG_ARN" != None ] || TG_ARN=$(lire aws elbv2 create-target-group --name "$TG_NOM" \
  --protocol HTTP --port 80 --vpc-id "$VPC" --target-type instance \
  --health-check-path /health --health-check-interval-seconds 10 --health-check-timeout-seconds 5 \
  --healthy-threshold-count 2 --unhealthy-threshold-count 2 --matcher HttpCode=200 \
  --tags "Key=Name,Value=$TG_NOM" --query "TargetGroups[0].TargetGroupArn")
aws elbv2 modify-target-group-attributes --target-group-arn "$TG_ARN" \
  --attributes Key=deregistration_delay.timeout_seconds,Value=30 >/dev/null
aws elbv2 register-targets --target-group-arn "$TG_ARN" --targets "Id=$I_A" "Id=$I_B"

[ "$ALB_ARN" != None ] || ALB_ARN=$(lire aws elbv2 create-load-balancer --name "$ALB_NOM" \
  --type application --scheme internet-facing --subnets "$SUBNET_PUB_A" "$SUBNET_PUB_B" \
  --security-groups "$SG_ALB" --tags "Key=Name,Value=$ALB_NOM" \
  --query "LoadBalancers[0].LoadBalancerArn")

ecouteur=$(lire aws elbv2 describe-listeners --load-balancer-arn "$ALB_ARN" --query "Listeners[?Port==\`80\`].ListenerArn | [0]")
if [ "$ecouteur" = None ]; then
  aws elbv2 create-listener --load-balancer-arn "$ALB_ARN" --protocol HTTP --port 80 \
    --default-actions "Type=forward,TargetGroupArn=$TG_ARN" >/dev/null
fi

echo "Attente de l'ALB (2 à 3 minutes)..."
aws elbv2 wait load-balancer-available --load-balancer-arns "$ALB_ARN"
echo "Attente des deux cibles saines..."
sain=0
for _ in $(seq 1 40); do
  sain=$(lire aws elbv2 describe-target-health --target-group-arn "$TG_ARN" \
    --query "length(TargetHealthDescriptions[?TargetHealth.State=='healthy'])")
  if [ "$sain" -ge 2 ]; then break; fi
  sleep 10
done
if [ "$sain" -lt 2 ]; then
  echo "Cibles pas encore saines. Voir « Si ça bloque » dans le README, puis relancez bash preparer.sh." >&2
  exit 1
fi

ALB_DNS=$(lire aws elbv2 describe-load-balancers --load-balancer-arns "$ALB_ARN" --query "LoadBalancers[0].DNSName")
echo "Prêt : http://$ALB_DNS"
echo "Faites maintenant : source ids.sh"

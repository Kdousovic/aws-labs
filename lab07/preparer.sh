# Prépare le lab 7 : réseau, ALB, groupe Auto Scaling, journaux, Flow Logs. Relançable sans risque.
# Lancer AVANT le cours avec : bash preparer.sh   (après source ../env.sh). Compter 10 à 15 minutes.
# L'ALB est facturé à l'heure : faites le nettoyage (bash supprimer.sh) dès la fin du lab.
set -euo pipefail
cd "$(dirname "$0")"

bash reseau.sh
source ids.sh

if [ -z "$MON_IP" ]; then echo "IP publique introuvable." >&2; exit 1; fi

tags() { echo "ResourceType=$1,Tags=[{Key=Name,Value=lab-$PRENOM-$2}]"; }
lire() { "$@" --output text | tr -d '\r'; }

ignorer_si() {  # ignorer_si <motif> <commande...> : lance la commande, ignore l'erreur qui contient le motif
  local motif=$1 sortie
  shift
  if ! sortie=$("$@" 2>&1); then
    grep -q "$motif" <<< "$sortie" || { echo "$sortie" >&2; return 1; }
  fi
}

# --- Journaux : rétention 1 jour -------------------------------------------------
for groupe in "$LOGS_APP" "$LOGS_FLOW"; do
  ignorer_si ResourceAlreadyExistsException aws logs create-log-group --log-group-name "$groupe" \
    --tags "Name=$groupe"
  aws logs put-retention-policy --log-group-name "$groupe" --retention-in-days 1
done

# --- Rôles -----------------------------------------------------------------------
NEUF=0
creer_role() {  # creer_role <nom> <fichier de confiance>
  if aws iam get-role --role-name "$1" >/dev/null 2>&1; then return 0; fi
  aws iam create-role --role-name "$1" --assume-role-policy-document "file://$2" \
    --tags "Key=Name,Value=$1" >/dev/null
  NEUF=1
}

# Instances : Session Manager et Run Command, agent CloudWatch
creer_role "$ROLE_APP" trust.json
for politique in AmazonSSMManagedInstanceCore CloudWatchAgentServerPolicy; do
  aws iam attach-role-policy --role-name "$ROLE_APP" --policy-arn "arn:aws:iam::aws:policy/$politique"
done
aws iam get-instance-profile --instance-profile-name "$ROLE_APP" >/dev/null 2>&1 ||
  aws iam create-instance-profile --instance-profile-name "$ROLE_APP" --tags "Key=Name,Value=$ROLE_APP" >/dev/null
role=$(aws iam get-instance-profile --instance-profile-name "$ROLE_APP" \
  --query "InstanceProfile.Roles[0].RoleName" --output text | tr -d '\r')
if [ "$role" != "$ROLE_APP" ]; then
  aws iam add-role-to-instance-profile --instance-profile-name "$ROLE_APP" --role-name "$ROLE_APP"
  NEUF=1
fi

# Flow Logs : écrire dans le seul groupe lab-<prenom>-flowlogs
creer_role "$ROLE_FLOW" trust-flowlogs.json
sed -e "s|__ACCOUNT__|$ACCOUNT|g" -e "s|__PRENOM__|$PRENOM|g" policy-flowlogs.json > policy.tmp.json
aws iam put-role-policy --role-name "$ROLE_FLOW" --policy-name ecrire-flowlogs \
  --policy-document file://policy.tmp.json

[ "$NEUF" = 0 ] || { echo "Attente de la propagation IAM..."; sleep 15; }

# --- Security groups : l'ALB depuis votre IP, les instances depuis l'ALB seulement ---
[ "$SG_ALB" != None ] || SG_ALB=$(lire aws ec2 create-security-group --group-name "lab-$PRENOM-alb-sg" \
  --description "TaskBoard ALB" --vpc-id "$VPC" --tag-specifications "$(tags security-group alb-sg)" \
  --query GroupId)
[ "$SG_APP" != None ] || SG_APP=$(lire aws ec2 create-security-group --group-name "lab-$PRENOM-app-sg" \
  --description "TaskBoard instances" --vpc-id "$VPC" --tag-specifications "$(tags security-group app-sg)" \
  --query GroupId)
ignorer_si InvalidPermission.Duplicate aws ec2 authorize-security-group-ingress \
  --group-id "$SG_ALB" --protocol tcp --port 80 --cidr "$MON_IP/32"
ignorer_si InvalidPermission.Duplicate aws ec2 authorize-security-group-ingress \
  --group-id "$SG_APP" --protocol tcp --port 80 --source-group "$SG_ALB"

# --- Load balancer, target group, listener -------------------------------------------
[ "$ALB_ARN" != None ] || ALB_ARN=$(lire aws elbv2 create-load-balancer --name "$ALB_NOM" \
  --type application --scheme internet-facing --subnets "$SUBNET_PUB_A" "$SUBNET_PUB_B" \
  --security-groups "$SG_ALB" --tags "Key=Name,Value=$ALB_NOM" \
  --query "LoadBalancers[0].LoadBalancerArn")

# Health check : /health toutes les 10 s, sain après 2 succès, en échec après 2 échecs
[ "$TG_ARN" != None ] || TG_ARN=$(lire aws elbv2 create-target-group --name "$TG_NOM" \
  --protocol HTTP --port 80 --vpc-id "$VPC" --target-type instance \
  --health-check-protocol HTTP --health-check-path /health \
  --health-check-interval-seconds 10 --health-check-timeout-seconds 5 \
  --healthy-threshold-count 2 --unhealthy-threshold-count 2 --matcher HttpCode=200 \
  --tags "Key=Name,Value=$TG_NOM" --query "TargetGroups[0].TargetGroupArn")
aws elbv2 modify-target-group-attributes --target-group-arn "$TG_ARN" \
  --attributes Key=deregistration_delay.timeout_seconds,Value=30 >/dev/null

ecouteur=$(lire aws elbv2 describe-listeners --load-balancer-arn "$ALB_ARN" --query "Listeners[0].ListenerArn")
if [ "$ecouteur" = None ]; then
  aws elbv2 create-listener --load-balancer-arn "$ALB_ARN" \
    --protocol HTTP --port 80 --default-actions "Type=forward,TargetGroupArn=$TG_ARN" >/dev/null
fi

# --- Launch template et groupe Auto Scaling ------------------------------------------
if [ "$LT_ID" = None ]; then
  sed "s|__PRENOM__|$PRENOM|g" user-data.sh > user-data.tmp.sh
  cat > lt.tmp.json <<JSON
{
  "ImageId": "$AMI",
  "InstanceType": "t3.micro",
  "IamInstanceProfile": { "Name": "$ROLE_APP" },
  "SecurityGroupIds": ["$SG_APP"],
  "MetadataOptions": { "HttpTokens": "required", "HttpEndpoint": "enabled" },
  "UserData": "$(base64 -w0 user-data.tmp.sh)"
}
JSON
  aws ec2 create-launch-template --launch-template-name "$LT_NOM" --version-description v1 \
    --launch-template-data file://lt.tmp.json \
    --tag-specifications "$(tags launch-template lt)" >/dev/null
fi

if [ "$ASG" = None ]; then
  aws autoscaling create-auto-scaling-group --auto-scaling-group-name "$ASG_NOM" \
    --launch-template "LaunchTemplateName=$LT_NOM,Version=\$Latest" \
    --min-size 2 --max-size 3 --desired-capacity 2 \
    --vpc-zone-identifier "$SUBNET_PUB_A,$SUBNET_PUB_B" \
    --target-group-arns "$TG_ARN" \
    --health-check-type ELB --health-check-grace-period 300 \
    --tags "Key=Name,Value=lab-$PRENOM-taskboard-asg,PropagateAtLaunch=true"
fi

# --- VPC Flow Logs vers CloudWatch Logs (agrégation : 1 minute) ------------------------
if [ "$FLOW_LOG_ID" = None ]; then
  aws ec2 create-flow-logs --resource-type VPC --resource-ids "$VPC" --traffic-type ALL \
    --log-destination-type cloud-watch-logs --log-group-name "$LOGS_FLOW" \
    --deliver-logs-permission-arn "arn:aws:iam::$ACCOUNT:role/$ROLE_FLOW" \
    --max-aggregation-interval 60 --tag-specifications "$(tags vpc-flow-log flowlogs)" >/dev/null
fi

# --- Attente : ALB actif, puis deux cibles saines ---------------------------------------
echo "Attente de l'ALB..."
aws elbv2 wait load-balancer-available --load-balancer-arns "$ALB_ARN"
ALB_DNS=$(lire aws elbv2 describe-load-balancers --load-balancer-arns "$ALB_ARN" --query "LoadBalancers[0].DNSName")

echo "Attente des deux cibles saines (les instances installent l'application, 3 à 6 minutes)..."
sain=0
for _ in $(seq 1 60); do
  sain=$(lire aws elbv2 describe-target-health --target-group-arn "$TG_ARN" \
    --query "length(TargetHealthDescriptions[?TargetHealth.State=='healthy'])")
  if [ "$sain" -ge 2 ]; then break; fi
  sleep 15
done
if [ "$sain" -lt 2 ]; then
  echo "Cibles pas encore saines. Voir « Si ça bloque » dans le README, puis relancez bash preparer.sh." >&2
  exit 1
fi

echo "Prêt : http://$ALB_DNS/"
echo "Faites maintenant : source ids.sh"

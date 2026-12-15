# Retrouve les identifiants du lab 7 par leur nom.
# Charger avec : source ids.sh   (après source ../env.sh)
# Une ressource absente vaut None.

chercher() {  # chercher <commande describe> <requête> <valeur du tag Name>
  aws ec2 "$1" --filters "Name=tag:Name,Values=$3" --query "$2" --output text | tr -d '\r'
}

lire_ou_none() {  # lire_ou_none <commande aws et --query> ; texte, ou None si la ressource n'existe pas
  local v
  v=$("$@" --output text 2>/dev/null | tr -d '\r') || true
  echo "${v:-None}"
}

# Réseau (lab 3)
VPC=$(chercher describe-vpcs "Vpcs[0].VpcId" "lab-$PRENOM-vpc")
SUBNET_PUB_A=$(chercher describe-subnets "Subnets[0].SubnetId" "lab-$PRENOM-public-1a")
SUBNET_PUB_B=$(chercher describe-subnets "Subnets[0].SubnetId" "lab-$PRENOM-public-1b")
SUBNET_PRIV_A=$(chercher describe-subnets "Subnets[0].SubnetId" "lab-$PRENOM-private-1a")
SUBNET_PRIV_B=$(chercher describe-subnets "Subnets[0].SubnetId" "lab-$PRENOM-private-1b")
IGW=$(chercher describe-internet-gateways "InternetGateways[0].InternetGatewayId" "lab-$PRENOM-igw")
RT_PUBLIC=$(chercher describe-route-tables "RouteTables[0].RouteTableId" "lab-$PRENOM-rt-public")
RT_PRIVEE=$(chercher describe-route-tables "RouteTables[0].RouteTableId" "lab-$PRENOM-rt-private")
SG_WEB=$(chercher describe-security-groups "SecurityGroups[0].GroupId" "lab-$PRENOM-web")
SG_DB=$(chercher describe-security-groups "SecurityGroups[0].GroupId" "lab-$PRENOM-db")

# Votre adresse IP publique actuelle
MON_IP=$(curl -s https://checkip.amazonaws.com | tr -d '\r')

echo "VPC=$VPC IGW=$IGW"
echo "Publics : $SUBNET_PUB_A $SUBNET_PUB_B | Privés : $SUBNET_PRIV_A $SUBNET_PRIV_B"
echo "Tables : $RT_PUBLIC $RT_PRIVEE | SG web=$SG_WEB db=$SG_DB | MON_IP=$MON_IP"

# Noms du lab 7
ALB_NOM="lab-$PRENOM-alb"
TG_NOM="lab-$PRENOM-tg"
ASG_NOM="lab-$PRENOM-asg"
LT_NOM="lab-$PRENOM-lt"
ROLE_APP="lab-$PRENOM-asg"          # rôle des instances (SSM + agent CloudWatch)
ROLE_FLOW="lab-$PRENOM-flowlogs"    # rôle de livraison des Flow Logs
LOGS_APP="lab-$PRENOM-taskboard"    # journaux de l'application
LOGS_FLOW="lab-$PRENOM-flowlogs"    # journaux du réseau
ALARME="lab-$PRENOM-unhealthy"      # étape facultative
TOPIC_ARN="arn:aws:sns:us-east-1:$ACCOUNT:lab-$PRENOM-alerts"

# Ressources du lab 7
SG_ALB=$(chercher describe-security-groups "SecurityGroups[0].GroupId" "lab-$PRENOM-alb-sg")
SG_APP=$(chercher describe-security-groups "SecurityGroups[0].GroupId" "lab-$PRENOM-app-sg")
ALB_ARN=$(lire_ou_none aws elbv2 describe-load-balancers --names "$ALB_NOM" --query "LoadBalancers[0].LoadBalancerArn")
ALB_DNS=$(lire_ou_none aws elbv2 describe-load-balancers --names "$ALB_NOM" --query "LoadBalancers[0].DNSName")
TG_ARN=$(lire_ou_none aws elbv2 describe-target-groups --names "$TG_NOM" --query "TargetGroups[0].TargetGroupArn")
ASG=$(lire_ou_none aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG_NOM" \
  --query "AutoScalingGroups[0].AutoScalingGroupName")
LT_ID=$(lire_ou_none aws ec2 describe-launch-templates --launch-template-names "$LT_NOM" \
  --query "LaunchTemplates[0].LaunchTemplateId")
FLOW_LOG_ID=$(lire_ou_none aws ec2 describe-flow-logs --filter "Name=log-group-name,Values=$LOGS_FLOW" \
  --query "FlowLogs[0].FlowLogId")
INSTANCES=$(lire_ou_none aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG_NOM" \
  --query "AutoScalingGroups[0].Instances[?LifecycleState=='InService'].InstanceId")

echo "SG alb=$SG_ALB app=$SG_APP | ALB_DNS=$ALB_DNS"
echo "TG_ARN=$TG_ARN"
echo "ASG=$ASG LT=$LT_ID FLOW_LOG=$FLOW_LOG_ID"
echo "INSTANCES=$INSTANCES"

# Retrouve les identifiants du réseau TaskBoard par le tag Name.
# Charger avec : source ids.sh   (après source env.sh)
# Une ressource absente vaut None.

chercher() {  # chercher <commande describe> <requête> <valeur du tag Name>
  aws ec2 "$1" --filters "Name=tag:Name,Values=$3" --query "$2" --output text | tr -d '\r'
}

VPC=$(chercher describe-vpcs "Vpcs[0].VpcId" "lab-$PRENOM-vpc")
SUBNET_PUB_A=$(chercher describe-subnets "Subnets[0].SubnetId" "lab-$PRENOM-public-1a")
SG_WEB=$(chercher describe-security-groups "SecurityGroups[0].GroupId" "lab-$PRENOM-web")

# Votre adresse IP publique actuelle
MON_IP=$(curl -s https://checkip.amazonaws.com | tr -d '\r')

echo "VPC=$VPC SUBNET_PUB_A=$SUBNET_PUB_A SG_WEB=$SG_WEB MON_IP=$MON_IP"

# Instance TaskBoard (lab 4), si elle existe
INSTANCE=$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=lab-$PRENOM-taskboard" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query "Reservations[0].Instances[0].InstanceId" --output text | tr -d '\r')
IP=$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=lab-$PRENOM-taskboard" "Name=instance-state-name,Values=running" \
  --query "Reservations[0].Instances[0].PublicIpAddress" --output text | tr -d '\r')
echo "INSTANCE=$INSTANCE IP=$IP"

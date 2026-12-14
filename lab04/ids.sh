# Retrouve les identifiants du réseau TaskBoard par le tag Name.
# Charger avec : source ids.sh   (après source env.sh)
# Une ressource absente vaut None.

chercher() {  # chercher <commande describe> <requête> <valeur du tag Name>
  aws ec2 "$1" --filters "Name=tag:Name,Values=$3" --query "$2" --output text | tr -d '\r'
}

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

# Instance TaskBoard (lab 4), si elle existe
INSTANCE=$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=lab-$PRENOM-taskboard" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query "Reservations[0].Instances[0].InstanceId" --output text | tr -d '\r')
IP=$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=lab-$PRENOM-taskboard" "Name=instance-state-name,Values=running" \
  --query "Reservations[0].Instances[0].PublicIpAddress" --output text | tr -d '\r')
echo "INSTANCE=$INSTANCE IP=$IP"

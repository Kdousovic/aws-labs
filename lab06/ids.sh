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

# Base de données (lab 6)
lire_db() {  # lire_db <champ> ; vide si la base n'existe pas
  aws rds describe-db-instances --db-instance-identifier "lab-$PRENOM-db" \
    --query "DBInstances[0].$1" --output text 2>/dev/null | tr -d '\r' || true
}
DB_ETAT=$(lire_db DBInstanceStatus); DB_ETAT=${DB_ETAT:-None}
DB_ENDPOINT=$(lire_db Endpoint.Address); DB_ENDPOINT=${DB_ENDPOINT:-None}
SECRET_ARN=$(lire_db MasterUserSecret.SecretArn); SECRET_ARN=${SECRET_ARN:-None}
echo "DB_ETAT=$DB_ETAT DB_ENDPOINT=$DB_ENDPOINT"
echo "SECRET_ARN=$SECRET_ARN"

# Instance de l'application (lab 6), si elle existe
lire_instance() {  # lire_instance <états> <champ>
  aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=lab-$PRENOM-taskboard-app" "Name=instance-state-name,Values=$1" \
    --query "Reservations[0].Instances[0].$2" --output text | tr -d '\r'
}
INSTANCE=$(lire_instance pending,running InstanceId)
IP=$(lire_instance running PublicIpAddress)
echo "INSTANCE=$INSTANCE IP=$IP"

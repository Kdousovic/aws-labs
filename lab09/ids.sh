# Noms et identifiants du lab 9.
# Charger avec : source ids.sh   (après source ../env.sh)

CLUSTER="lab-$PRENOM"
STACK="lab-$PRENOM-eks"
REPO="lab-$PRENOM-taskboard"
REGISTRE="$ACCOUNT.dkr.ecr.$AWS_REGION.amazonaws.com"
export IMAGE="$REGISTRE/$REPO:v1"
MON_IP=$(curl -s https://checkip.amazonaws.com | tr -d '\r')
export MON_IP

# EKS refuse la zone use1-az3 ; la lettre correspondante change d'un compte à l'autre
read -r ZONE1 ZONE2 _ <<< "$(aws ec2 describe-availability-zones \
  --filters Name=zone-type,Values=availability-zone Name=state,Values=available \
  --query "AvailabilityZones[?ZoneId!='use1-az3'].ZoneName" --output text | tr -d '\r')"
PARAMS=("ParameterKey=Prenom,ParameterValue=$PRENOM"
  "ParameterKey=Zone1,ParameterValue=$ZONE1" "ParameterKey=Zone2,ParameterValue=$ZONE2")

CLUSTER_ETAT=$(aws eks describe-cluster --name "$CLUSTER" --query cluster.status --output text 2>/dev/null | tr -d '\r') || true
CLUSTER_ETAT="${CLUSTER_ETAT:-None}"

echo "CLUSTER=$CLUSTER ($CLUSTER_ETAT)"
echo "IMAGE=$IMAGE"
echo "MON_IP=$MON_IP"

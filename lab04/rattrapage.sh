# Recrée le réseau du lab 3. Ne crée que ce qui manque : relançable sans risque.
# Lancer avec : bash rattrapage.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

# Identifiants utiles seulement pour recréer le réseau (fonction chercher : ids.sh)
SUBNET_PUB_B=$(chercher describe-subnets "Subnets[0].SubnetId" "lab-$PRENOM-public-1b")
SUBNET_PRIV_A=$(chercher describe-subnets "Subnets[0].SubnetId" "lab-$PRENOM-private-1a")
SUBNET_PRIV_B=$(chercher describe-subnets "Subnets[0].SubnetId" "lab-$PRENOM-private-1b")
IGW=$(chercher describe-internet-gateways "InternetGateways[0].InternetGatewayId" "lab-$PRENOM-igw")
RT_PUBLIC=$(chercher describe-route-tables "RouteTables[0].RouteTableId" "lab-$PRENOM-rt-public")
RT_PRIVEE=$(chercher describe-route-tables "RouteTables[0].RouteTableId" "lab-$PRENOM-rt-private")
SG_DB=$(chercher describe-security-groups "SecurityGroups[0].GroupId" "lab-$PRENOM-db")

if [ -z "$MON_IP" ]; then echo "IP publique introuvable." >&2; exit 1; fi

tags() { echo "ResourceType=$1,Tags=[{Key=Name,Value=lab-$PRENOM-$2}]"; }
lire() { "$@" --output text | tr -d '\r'; }

[ "$VPC" != None ] || VPC=$(lire aws ec2 create-vpc --cidr-block 10.0.0.0/16 \
  --tag-specifications "$(tags vpc vpc)" --query Vpc.VpcId)

sous_reseau() {  # sous_reseau <id actuel> <nom> <cidr> <zone>
  if [ "$1" != None ]; then echo "$1"; return; fi
  lire aws ec2 create-subnet --vpc-id "$VPC" --cidr-block "$3" --availability-zone "$4" \
    --tag-specifications "$(tags subnet "$2")" --query Subnet.SubnetId
}
SUBNET_PUB_A=$(sous_reseau "$SUBNET_PUB_A" public-1a 10.0.1.0/24 us-east-1a)
SUBNET_PUB_B=$(sous_reseau "$SUBNET_PUB_B" public-1b 10.0.2.0/24 us-east-1b)
SUBNET_PRIV_A=$(sous_reseau "$SUBNET_PRIV_A" private-1a 10.0.11.0/24 us-east-1a)
SUBNET_PRIV_B=$(sous_reseau "$SUBNET_PRIV_B" private-1b 10.0.12.0/24 us-east-1b)

for subnet in "$SUBNET_PUB_A" "$SUBNET_PUB_B"; do
  aws ec2 modify-subnet-attribute --subnet-id "$subnet" --map-public-ip-on-launch
done

[ "$IGW" != None ] || IGW=$(lire aws ec2 create-internet-gateway \
  --tag-specifications "$(tags internet-gateway igw)" --query InternetGateway.InternetGatewayId)
attache=$(lire aws ec2 describe-internet-gateways --internet-gateway-ids "$IGW" \
  --query "InternetGateways[0].Attachments[0].VpcId")
[ "$attache" != None ] || aws ec2 attach-internet-gateway --internet-gateway-id "$IGW" --vpc-id "$VPC"

table() {  # table <id actuel> <nom>
  if [ "$1" != None ]; then echo "$1"; return; fi
  lire aws ec2 create-route-table --vpc-id "$VPC" \
    --tag-specifications "$(tags route-table "$2")" --query RouteTable.RouteTableId
}
RT_PUBLIC=$(table "$RT_PUBLIC" rt-public)
RT_PRIVEE=$(table "$RT_PRIVEE" rt-private)

route=$(lire aws ec2 describe-route-tables --route-table-ids "$RT_PUBLIC" \
  --query "RouteTables[0].Routes[?DestinationCidrBlock=='0.0.0.0/0'].GatewayId")
[ -n "$route" ] || aws ec2 create-route --route-table-id "$RT_PUBLIC" \
  --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW" >/dev/null

associer() {  # associer <table> <sous-réseau>
  local actuelle
  actuelle=$(lire aws ec2 describe-route-tables --filters "Name=association.subnet-id,Values=$2" \
    --query "RouteTables[0].RouteTableId")
  [ "$actuelle" != None ] || aws ec2 associate-route-table --route-table-id "$1" --subnet-id "$2" >/dev/null
}
associer "$RT_PUBLIC" "$SUBNET_PUB_A"
associer "$RT_PUBLIC" "$SUBNET_PUB_B"
associer "$RT_PRIVEE" "$SUBNET_PRIV_A"
associer "$RT_PRIVEE" "$SUBNET_PRIV_B"

groupe() {  # groupe <id actuel> <nom> <description>
  if [ "$1" != None ]; then echo "$1"; return; fi
  lire aws ec2 create-security-group --group-name "lab-$PRENOM-$2" --description "$3" --vpc-id "$VPC" \
    --tag-specifications "$(tags security-group "$2")" --query GroupId
}
SG_WEB=$(groupe "$SG_WEB" web "TaskBoard web")
SG_DB=$(groupe "$SG_DB" db "TaskBoard db")

autoriser() {  # ajoute une règle entrante ; ignore si elle existe déjà
  local sortie
  if ! sortie=$(aws ec2 authorize-security-group-ingress "$@" 2>&1); then
    grep -q InvalidPermission.Duplicate <<< "$sortie" || { echo "$sortie" >&2; return 1; }
  fi
}
autoriser --group-id "$SG_WEB" --protocol tcp --port 80 --cidr "$MON_IP/32"
autoriser --group-id "$SG_DB" --protocol tcp --port 5432 --source-group "$SG_WEB"

echo "Réseau prêt. Faites maintenant : source ids.sh"

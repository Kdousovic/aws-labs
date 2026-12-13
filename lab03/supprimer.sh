# FIN DE FORMATION : supprime le réseau TaskBoard (labs 3 et 4).
# Lancer avec : bash supprimer.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

if [ "$VPC" = None ]; then echo "Aucun VPC lab-$PRENOM-vpc : rien à faire."; exit 0; fi

instances=$(aws ec2 describe-instances \
  --filters "Name=vpc-id,Values=$VPC" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query "Reservations[].Instances[].InstanceId" --output text | tr -d '\r')

echo
echo "Suppression DÉFINITIVE du VPC $VPC (lab-$PRENOM-vpc) et de son contenu."
echo "Instances à terminer : ${instances:-aucune}"
read -r -p "Tapez oui pour continuer : " reponse
[ "$reponse" = oui ] || { echo "Annulé."; exit 1; }

if [ -n "$instances" ]; then
  aws ec2 terminate-instances --instance-ids $instances >/dev/null
  aws ec2 wait instance-terminated --instance-ids $instances
fi

# L'ordre compte : db référence web, les sous-réseaux avant les tables
for sg in "$SG_DB" "$SG_WEB"; do
  [ "$sg" = None ] || aws ec2 delete-security-group --group-id "$sg" >/dev/null
done
for subnet in "$SUBNET_PUB_A" "$SUBNET_PUB_B" "$SUBNET_PRIV_A" "$SUBNET_PRIV_B"; do
  [ "$subnet" = None ] || aws ec2 delete-subnet --subnet-id "$subnet"
done
for table in "$RT_PUBLIC" "$RT_PRIVEE"; do
  [ "$table" = None ] || aws ec2 delete-route-table --route-table-id "$table"
done
if [ "$IGW" != None ]; then
  attache=$(aws ec2 describe-internet-gateways --internet-gateway-ids "$IGW" \
    --query "InternetGateways[0].Attachments[0].VpcId" --output text | tr -d '\r')
  [ "$attache" = None ] || aws ec2 detach-internet-gateway --internet-gateway-id "$IGW" --vpc-id "$attache"
  aws ec2 delete-internet-gateway --internet-gateway-id "$IGW"
fi
aws ec2 delete-vpc --vpc-id "$VPC"
echo "Réseau supprimé."

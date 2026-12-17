# Noms et identifiants du lab 13.
# Charger avec : source ids.sh   (après source ../env.sh)
# Une ressource absente vaut None.

export PYTHONIOENCODING=utf-8   # Git Bash : affiche correctement les accents des réponses de la CLI

lire_ou_none() {  # lire_ou_none <commande aws et --query> ; texte, ou None si absent ou vide
  local v
  v=$("$@" --output text 2>/dev/null | tr -d '\r') || true
  echo "${v:-None}"
}

BUCKET_DOCS="lab-$PRENOM-docs"
ROLE_BEDROCK="lab-$PRENOM-bedrock"
SG_FSX_NOM="lab-$PRENOM-fsx"

# Réseau du lab 3
VPC=$(lire_ou_none aws ec2 describe-vpcs --filters "Name=tag:Name,Values=lab-$PRENOM-vpc" --query "Vpcs[0].VpcId")
SUBNET_PUB_A=$(lire_ou_none aws ec2 describe-subnets --filters "Name=tag:Name,Values=lab-$PRENOM-public-1a" --query "Subnets[0].SubnetId")
SG_WEB=$(lire_ou_none aws ec2 describe-security-groups --filters "Name=tag:Name,Values=lab-$PRENOM-web" --query "SecurityGroups[0].GroupId")
SG_FSX=$(lire_ou_none aws ec2 describe-security-groups --filters "Name=group-name,Values=$SG_FSX_NOM" --query "SecurityGroups[0].GroupId")

# Système FSx (celui qui n'est pas en cours de suppression)
FS_ID=$(lire_ou_none aws fsx describe-file-systems \
  --query "FileSystems[?Tags[?Key=='Name' && Value=='lab-$PRENOM-fsx'] && Lifecycle!='DELETING'] | [0].FileSystemId")
FS_ETAT=None; FS_DNS=None; FS_MOUNT=None
if [ "$FS_ID" != None ]; then
  FS_ETAT=$(lire_ou_none aws fsx describe-file-systems --file-system-ids "$FS_ID" --query "FileSystems[0].Lifecycle")
  FS_DNS=$(lire_ou_none aws fsx describe-file-systems --file-system-ids "$FS_ID" --query "FileSystems[0].DNSName")
  FS_MOUNT=$(lire_ou_none aws fsx describe-file-systems --file-system-ids "$FS_ID" --query "FileSystems[0].LustreConfiguration.MountName")
fi

INSTANCE=$(lire_ou_none aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=lab-$PRENOM-lustre" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query "Reservations[0].Instances[0].InstanceId")

echo "BUCKET_DOCS=$BUCKET_DOCS MODEL_ID=$MODEL_ID"
echo "VPC=$VPC SUBNET_PUB_A=$SUBNET_PUB_A SG_WEB=$SG_WEB SG_FSX=$SG_FSX"
echo "FS_ID=$FS_ID ($FS_ETAT) MOUNT=$FS_MOUNT INSTANCE=$INSTANCE"

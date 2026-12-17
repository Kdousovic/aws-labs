# Amène le lab 13 à la fin de l'étape 5 : bucket, FSx lié à S3, rôle, instance, FSx monté sur /mnt/fsx.
# Reprenez ensuite à l'étape 6. Relançable sans risque.
# Lancer avec : bash rattrapage.sh   (après source ../env.sh). Compter 15 à 20 minutes.
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

lire() { "$@" --output text | tr -d '\r'; }
for v in VPC SUBNET_PUB_A SG_WEB; do
  [ "${!v}" != None ] || { echo "$v introuvable : le VPC du lab 3 est nécessaire." >&2; exit 1; }
done

# 1. Bucket et comptes rendus
aws s3api head-bucket --bucket "$BUCKET_DOCS" >/dev/null 2>&1 || aws s3api create-bucket --bucket "$BUCKET_DOCS" >/dev/null
aws s3 cp docs/ "s3://$BUCKET_DOCS/" --recursive >/dev/null

# 2. Réseau et FSx
aws ec2 modify-vpc-attribute --vpc-id "$VPC" --enable-dns-hostnames
if [ "$SG_FSX" = None ]; then
  SG_FSX=$(lire aws ec2 create-security-group --group-name "$SG_FSX_NOM" --description "FSx Lustre lab 13" --vpc-id "$VPC" \
    --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=$SG_FSX_NOM}]" --query GroupId)
  for source in "$SG_WEB" "$SG_FSX"; do
    aws ec2 authorize-security-group-ingress --group-id "$SG_FSX" --ip-permissions \
      "IpProtocol=tcp,FromPort=988,ToPort=988,UserIdGroupPairs=[{GroupId=$source}]" \
      "IpProtocol=tcp,FromPort=1018,ToPort=1023,UserIdGroupPairs=[{GroupId=$source}]" >/dev/null
  done
fi
if [ "$FS_ID" = None ]; then
  FS_ID=$(lire aws fsx create-file-system --file-system-type LUSTRE --file-system-type-version 2.15 \
    --storage-capacity 1200 --subnet-ids "$SUBNET_PUB_A" --security-group-ids "$SG_FSX" \
    --lustre-configuration DeploymentType=SCRATCH_2 --tags "Key=Name,Value=lab-$PRENOM-fsx" \
    --query FileSystem.FileSystemId)
fi
echo "FSx : $FS_ID (7 à 10 minutes)"

# 3. Rôle et profil d'instance
aws iam get-role --role-name "$ROLE_BEDROCK" >/dev/null 2>&1 ||
  aws iam create-role --role-name "$ROLE_BEDROCK" --assume-role-policy-document file://trust.json >/dev/null
sed "s/MODEL_ID/$MODEL_ID/" role-bedrock.json.modele > role-bedrock.json
aws iam put-role-policy --role-name "$ROLE_BEDROCK" --policy-name bedrock-invoke --policy-document file://role-bedrock.json
aws iam attach-role-policy --role-name "$ROLE_BEDROCK" --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
if ! aws iam get-instance-profile --instance-profile-name "$ROLE_BEDROCK" >/dev/null 2>&1; then
  aws iam create-instance-profile --instance-profile-name "$ROLE_BEDROCK" >/dev/null
  aws iam add-role-to-instance-profile --instance-profile-name "$ROLE_BEDROCK" --role-name "$ROLE_BEDROCK"
  sleep 10
fi

# 4. Instance
if [ "$INSTANCE" = None ]; then
  INSTANCE=$(lire aws ec2 run-instances --image-id "$AMI" --instance-type t3.micro \
    --subnet-id "$SUBNET_PUB_A" --security-group-ids "$SG_WEB" --iam-instance-profile "Name=$ROLE_BEDROCK" \
    --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=lab-$PRENOM-lustre}]" \
    --query "Instances[0].InstanceId")
fi
echo "Instance : $INSTANCE"

# 5. Attente de FSx, puis lien S3 (association)
until [ "$(lire aws fsx describe-file-systems --file-system-ids "$FS_ID" --query "FileSystems[0].Lifecycle")" = AVAILABLE ]; do sleep 10; done
if [ "$(lire_ou_none aws fsx describe-data-repository-associations --filters "Name=file-system-id,Values=$FS_ID" --query "Associations[0].AssociationId")" = None ]; then
  aws fsx create-data-repository-association --file-system-id "$FS_ID" --file-system-path / \
    --data-repository-path "s3://$BUCKET_DOCS" --batch-import-meta-data-on-create >/dev/null
fi
echo "Attente du lien S3..."
until [ "$(lire aws fsx describe-data-repository-associations --filters "Name=file-system-id,Values=$FS_ID" --query "Associations[0].Lifecycle")" = AVAILABLE ]; do sleep 10; done

# 6. Montage, par Systems Manager
aws ec2 wait instance-running --instance-ids "$INSTANCE"
until [ "$(lire_ou_none aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$INSTANCE" --query "InstanceInformationList[0].PingStatus")" = Online ]; do sleep 10; done
source ids.sh >/dev/null
cat > commandes.tmp.json <<JSON
{"commands":["dnf install -y lustre-client jq","mkdir -p /mnt/fsx","mountpoint -q /mnt/fsx || mount -t lustre -o relatime,flock $FS_DNS@tcp:/$FS_MOUNT /mnt/fsx","ls /mnt/fsx"]}
JSON
CID=$(lire aws ssm send-command --instance-ids "$INSTANCE" --document-name AWS-RunShellScript \
  --parameters file://commandes.tmp.json --query Command.CommandId)
rm commandes.tmp.json
until s=$(lire aws ssm get-command-invocation --command-id "$CID" --instance-id "$INSTANCE" --query Status) &&
      [ "$s" != InProgress ] && [ "$s" != Pending ]; do sleep 5; done
aws ssm get-command-invocation --command-id "$CID" --instance-id "$INSTANCE" --query StandardOutputContent --output text | tail -4
[ "$s" = Success ] || { echo "Montage en échec ($s)." >&2; exit 1; }
echo "Prêt. Faites : source ids.sh puis l'étape 6 (session sur l'instance, FSx déjà monté)."

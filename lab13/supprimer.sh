# Supprime tout le lab 13. Relançable sans risque.
# Lancer avec : bash supprimer.sh   (après source ../env.sh). Compter 3 à 10 minutes.
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

echo
echo "Suppression DÉFINITIVE : instance $INSTANCE, système FSx $FS_ID (et ses données),"
echo "rôle $ROLE_BEDROCK, groupe $SG_FSX_NOM, bucket $BUCKET_DOCS et son contenu."
read -r -p "Tapez oui pour continuer : " reponse
[ "$reponse" = oui ] || { echo "Annulé."; exit 1; }

# 1. Instance
if [ "$INSTANCE" != None ]; then
  aws ec2 terminate-instances --instance-ids "$INSTANCE" >/dev/null
  echo "Instance en cours de suppression."
fi

# 2. FSx en premier : il est facturé tant qu'il existe
if [ "$FS_ID" != None ]; then
  # Une association S3 encore en cours de création bloque la suppression : on réessaie
  for essai in $(seq 1 20); do
    aws fsx delete-file-system --file-system-id "$FS_ID" >/dev/null 2>&1 && break
    sleep 15
  done
  echo "Attente de la suppression de FSx..."
  while [ "$(aws fsx describe-file-systems --file-system-ids "$FS_ID" --query "FileSystems[0].Lifecycle" --output text 2>/dev/null | tr -d '\r')" ]; do
    sleep 10
  done
  echo "FSx supprimé."
fi
[ "$INSTANCE" = None ] || aws ec2 wait instance-terminated --instance-ids "$INSTANCE"

# 3. Profil d'instance et rôle
if aws iam get-instance-profile --instance-profile-name "$ROLE_BEDROCK" >/dev/null 2>&1; then
  aws iam remove-role-from-instance-profile --instance-profile-name "$ROLE_BEDROCK" --role-name "$ROLE_BEDROCK" 2>/dev/null || true
  aws iam delete-instance-profile --instance-profile-name "$ROLE_BEDROCK"
fi
if aws iam get-role --role-name "$ROLE_BEDROCK" >/dev/null 2>&1; then
  aws iam delete-role-policy --role-name "$ROLE_BEDROCK" --policy-name bedrock-invoke 2>/dev/null || true
  aws iam detach-role-policy --role-name "$ROLE_BEDROCK" \
    --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore 2>/dev/null || true
  aws iam delete-role --role-name "$ROLE_BEDROCK"
fi

# 4. Groupe de sécurité (libre une fois FSx supprimé ; les interfaces réseau partent avec un peu de retard)
if [ "$SG_FSX" != None ]; then
  for essai in $(seq 1 20); do
    aws ec2 delete-security-group --group-id "$SG_FSX" >/dev/null 2>&1 && break
    sleep 15
  done
fi

# 5. Bucket
if aws s3api head-bucket --bucket "$BUCKET_DOCS" >/dev/null 2>&1; then
  aws s3 rm "s3://$BUCKET_DOCS" --recursive >/dev/null
  aws s3api delete-bucket --bucket "$BUCKET_DOCS"
fi

rm -f role-bedrock.json ./*.tmp.json
echo "Terminé. Le VPC est conservé."

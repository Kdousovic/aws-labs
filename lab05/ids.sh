# Noms et identifiants du lab 5. Charger avec : source ids.sh   (après source env.sh)
# Une ressource absente vaut None.
export BUCKET_FICHIERS="lab-$PRENOM-$ACCOUNT-fichiers"
ALIAS_CLE="alias/lab-$PRENOM"
SECRET_NOM="lab-$PRENOM/api-token"
AUTRE_SECRET="lab-$PRENOM/autre"

CLE_ARN=$(aws kms describe-key --key-id "$ALIAS_CLE" --query KeyMetadata.Arn --output text 2>/dev/null | tr -d '\r' || true)
CLE_ARN=${CLE_ARN:-None}
SECRET_ARN=$(aws secretsmanager describe-secret --secret-id "$SECRET_NOM" --query ARN --output text 2>/dev/null | tr -d '\r' || true)
SECRET_ARN=${SECRET_ARN:-None}
INSTANCE=$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=lab-$PRENOM-secret" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query "Reservations[0].Instances[0].InstanceId" --output text | tr -d '\r')

echo "BUCKET_FICHIERS=$BUCKET_FICHIERS"
echo "CLE_ARN=$CLE_ARN"
echo "SECRET_ARN=$SECRET_ARN"
echo "INSTANCE=$INSTANCE"

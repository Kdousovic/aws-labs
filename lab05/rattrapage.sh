# Crée toutes les ressources du lab 5 qui manquent. Relançable sans risque.
# Lancer avec : bash rattrapage.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

vpc=$(aws ec2 describe-vpcs --filters Name=is-default,Values=true --query "Vpcs[0].VpcId" --output text | tr -d '\r')
[ "$vpc" != None ] || aws ec2 create-default-vpc >/dev/null

aws s3api head-bucket --bucket "$BUCKET_FICHIERS" >/dev/null 2>&1 || aws s3 mb "s3://$BUCKET_FICHIERS"
aws s3api put-bucket-tagging --bucket "$BUCKET_FICHIERS" --tagging "TagSet=[{Key=Name,Value=$BUCKET_FICHIERS}]"
aws s3api put-bucket-versioning --bucket "$BUCKET_FICHIERS" --versioning-configuration Status=Enabled

if [ "$CLE_ARN" = None ]; then
  CLE_ARN=$(aws kms create-key --description "lab-$PRENOM" --tags "TagKey=Name,TagValue=lab-$PRENOM" \
    --query KeyMetadata.Arn --output text | tr -d '\r')
  aws kms create-alias --alias-name "$ALIAS_CLE" --target-key-id "$CLE_ARN"
fi
sed "s|__CLE_ARN__|$CLE_ARN|" chiffrement.json > chiffrement.tmp.json
aws s3api put-bucket-encryption --bucket "$BUCKET_FICHIERS" \
  --server-side-encryption-configuration file://chiffrement.tmp.json
sed "s/__BUCKET__/$BUCKET_FICHIERS/g" bucket-policy.json > bucket-policy.tmp.json
aws s3api put-bucket-policy --bucket "$BUCKET_FICHIERS" --policy file://bucket-policy.tmp.json
aws s3 cp export.json "s3://$BUCKET_FICHIERS/export.json"

secret() {  # secret <nom> <valeur fictive>
  aws secretsmanager describe-secret --secret-id "$1" >/dev/null 2>&1 ||
    aws secretsmanager create-secret --name "$1" --secret-string "$2" --tags "Key=Name,Value=$1" >/dev/null
}
secret "$SECRET_NOM" "tk-FICTIF-123456"
secret "$AUTRE_SECRET" "autre-valeur-fictive"

bash role.sh

if [ "$INSTANCE" = None ]; then
  aws ec2 run-instances --image-id "$AMI" --instance-type t3.micro \
    --iam-instance-profile "Name=lab-$PRENOM-secret" --user-data file://user-data.sh \
    --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=lab-$PRENOM-secret}]" >/dev/null
fi
echo "Prêt. Faites maintenant : source ids.sh"

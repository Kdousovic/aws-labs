# Crée le rôle d'exécution de la fonction. Relançable sans risque.
# Lancer avec : bash role.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

# QUI peut prendre le rôle : le service Lambda (trust.json)
aws iam get-role --role-name "$ROLE_NOM" >/dev/null 2>&1 ||
  aws iam create-role --role-name "$ROLE_NOM" --assume-role-policy-document file://trust.json >/dev/null

# CE QUE la fonction peut faire : écrire ses journaux...
aws iam attach-role-policy --role-name "$ROLE_NOM" \
  --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole

# ... et lire ou écrire un seul objet
aws iam put-role-policy --role-name "$ROLE_NOM" --policy-name s3-tasks --policy-document \
  "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"s3:GetObject\",\"s3:PutObject\"],\"Resource\":\"arn:aws:s3:::$BUCKET_TASKS/tasks.json\"}]}"

echo "Rôle prêt : $ROLE_LAMBDA_ARN"



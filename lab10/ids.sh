# Noms et identifiants du lab 10.
# Charger avec : source ids.sh   (après source ../env.sh)
# Une ressource absente vaut None.

lire_ou_none() {  # lire_ou_none <commande aws et --query> ; texte, ou None si absent ou vide
  local v
  v=$("$@" --output text 2>/dev/null | tr -d '\r') || true
  echo "${v:-None}"
}

# Nom déjà pris par un autre compte : export BUCKET_TASKS="lab-$PRENOM-tasks-$ACCOUNT" avant de charger
BUCKET_TASKS="${BUCKET_TASKS:-lab-$PRENOM-tasks}"
FONCTION="lab-$PRENOM-taskboard"
FONCTION_ARN="arn:aws:lambda:$AWS_REGION:$ACCOUNT:function:$FONCTION"
ROLE_NOM="lab-$PRENOM-lambda-role"
ROLE_LAMBDA_ARN="arn:aws:iam::$ACCOUNT:role/$ROLE_NOM"
API_NOM="lab-$PRENOM-api"
LOG_GROUP="/aws/lambda/$FONCTION"

API_ID=$(lire_ou_none aws apigatewayv2 get-apis --query "Items[?Name=='$API_NOM'].ApiId | [0]")
API_URL=None
if [ "$API_ID" != None ]; then API_URL="https://$API_ID.execute-api.$AWS_REGION.amazonaws.com"; fi

# Bonus
FILE_NOM="lab-$PRENOM-queue"
DLQ_NOM="lab-$PRENOM-dlq"
TOPIC_ARN="arn:aws:sns:$AWS_REGION:$ACCOUNT:lab-$PRENOM-topic"
FILE_URL=$(lire_ou_none aws sqs get-queue-url --queue-name "$FILE_NOM" --query QueueUrl)
DLQ_URL=$(lire_ou_none aws sqs get-queue-url --queue-name "$DLQ_NOM" --query QueueUrl)

echo "BUCKET_TASKS=$BUCKET_TASKS"
echo "FONCTION=$FONCTION ROLE_NOM=$ROLE_NOM"
echo "API_ID=$API_ID API_URL=$API_URL"
echo "FILE_URL=$FILE_URL DLQ_URL=$DLQ_URL"

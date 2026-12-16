# Supprime tout le lab 10 (bonus compris). Relançable sans risque.
# Lancer avec : bash supprimer.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

echo
echo "Suppression DÉFINITIVE : API $API_NOM, fonction $FONCTION et ses journaux, rôle $ROLE_NOM,"
echo "tasks.json et bucket $BUCKET_TASKS, files $FILE_NOM et $DLQ_NOM, topic lab-$PRENOM-topic."
read -r -p "Tapez oui pour continuer : " reponse
[ "$reponse" = oui ] || { echo "Annulé."; exit 1; }

# API (toutes celles qui portent ce nom)
for id in $(aws apigatewayv2 get-apis --query "Items[?Name=='$API_NOM'].ApiId" --output text | tr -d '\r'); do
  aws apigatewayv2 delete-api --api-id "$id"
done

if aws lambda get-function --function-name "$FONCTION" >/dev/null 2>&1; then
  aws lambda delete-function --function-name "$FONCTION"
fi
if [ "$(lire_ou_none aws logs describe-log-groups --log-group-name-prefix "$LOG_GROUP" \
      --query "logGroups[?logGroupName=='$LOG_GROUP'].logGroupName | [0]")" != None ]; then
  aws logs delete-log-group --log-group-name "$LOG_GROUP"
fi

if aws iam get-role --role-name "$ROLE_NOM" >/dev/null 2>&1; then
  aws iam detach-role-policy --role-name "$ROLE_NOM" \
    --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole 2>/dev/null || true
  aws iam delete-role-policy --role-name "$ROLE_NOM" --policy-name s3-tasks 2>/dev/null || true
  aws iam delete-role --role-name "$ROLE_NOM"
fi

if aws s3api head-bucket --bucket "$BUCKET_TASKS" >/dev/null 2>&1; then
  aws s3 rm "s3://$BUCKET_TASKS/tasks.json"
  aws s3api delete-bucket --bucket "$BUCKET_TASKS"
fi

# Bonus : abonnement, topic, files
if aws sns get-topic-attributes --topic-arn "$TOPIC_ARN" >/dev/null 2>&1; then
  for abo in $(aws sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" \
      --query "Subscriptions[].SubscriptionArn" --output text | tr -d '\r'); do
    case "$abo" in arn:*) aws sns unsubscribe --subscription-arn "$abo" ;; esac
  done
  aws sns delete-topic --topic-arn "$TOPIC_ARN"
fi
for url in "$FILE_URL" "$DLQ_URL"; do
  [ "$url" = None ] || aws sqs delete-queue --queue-url "$url"
done

rm -f fonction.zip recu.json attributs.tmp.json
echo "Terminé."

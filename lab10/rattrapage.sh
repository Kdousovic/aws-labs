# Amène le lab 10 à la fin de l'étape 5 : bucket, rôle, fonction et API. Relançable sans risque.
# Lancer avec : bash rattrapage.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

# Bucket privé
aws s3api head-bucket --bucket "$BUCKET_TASKS" >/dev/null 2>&1 ||
  aws s3api create-bucket --bucket "$BUCKET_TASKS" >/dev/null
aws s3api put-public-access-block --bucket "$BUCKET_TASKS" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
# Liste vide de départ, sans écraser des tâches existantes
aws s3api head-object --bucket "$BUCKET_TASKS" --key tasks.json >/dev/null 2>&1 ||
  echo '[]' | aws s3 cp - "s3://$BUCKET_TASKS/tasks.json"

bash role.sh

(cd app && python -m zipfile -c ../fonction.zip lambda_function.py)
if aws lambda get-function --function-name "$FONCTION" >/dev/null 2>&1; then
  aws lambda update-function-code --function-name "$FONCTION" --zip-file fileb://fonction.zip >/dev/null
  aws lambda wait function-updated --function-name "$FONCTION"
else
  # Un rôle tout neuf met quelques secondes à être utilisable : on réessaie
  for essai in 1 2 3 4 5 6; do
    aws lambda create-function --function-name "$FONCTION" --runtime python3.13 \
      --handler lambda_function.handler --role "$ROLE_LAMBDA_ARN" --zip-file fileb://fonction.zip \
      --timeout 10 --memory-size 256 --environment "Variables={BUCKET=$BUCKET_TASKS}" >/dev/null && break
    [ "$essai" = 6 ] && exit 1
    sleep 5
  done
  aws lambda wait function-active-v2 --function-name "$FONCTION"
fi
FONCTION_ARN=$(aws lambda get-function --function-name "$FONCTION" \
  --query Configuration.FunctionArn --output text | tr -d '\r')

if [ "$API_ID" = None ]; then
  API_ID=$(aws apigatewayv2 create-api --name "$API_NOM" --protocol-type HTTP \
    --query ApiId --output text | tr -d '\r')
fi
INTEG=$(lire_ou_none aws apigatewayv2 get-integrations --api-id "$API_ID" --query "Items[0].IntegrationId")
if [ "$INTEG" = None ]; then
  INTEG=$(aws apigatewayv2 create-integration --api-id "$API_ID" --integration-type AWS_PROXY \
    --integration-uri "$FONCTION_ARN" --payload-format-version 2.0 \
    --query IntegrationId --output text | tr -d '\r')
fi
for route in "GET /tasks" "POST /tasks"; do
  existe=$(lire_ou_none aws apigatewayv2 get-routes --api-id "$API_ID" --query "Items[?RouteKey=='$route'].RouteId | [0]")
  [ "$existe" != None ] ||
    aws apigatewayv2 create-route --api-id "$API_ID" --route-key "$route" --target "integrations/$INTEG" >/dev/null
done
aws apigatewayv2 get-stage --api-id "$API_ID" --stage-name '$default' >/dev/null 2>&1 ||
  aws apigatewayv2 create-stage --api-id "$API_ID" --stage-name '$default' --auto-deploy >/dev/null

# Autorisation d'invocation (remplacée pour viser l'API actuelle)
aws lambda remove-permission --function-name "$FONCTION" --statement-id apigateway >/dev/null 2>&1 || true
aws lambda add-permission --function-name "$FONCTION" --statement-id apigateway \
  --action lambda:InvokeFunction --principal apigateway.amazonaws.com \
  --source-arn "arn:aws:execute-api:$AWS_REGION:$ACCOUNT:$API_ID/*/*" >/dev/null

echo "Prêt. Faites maintenant : source ids.sh, puis l'étape 6."

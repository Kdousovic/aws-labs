# Bonus : file SQS, file de lettres mortes (DLQ), topic SNS et abonnement. Relançable sans risque.
# Lancer avec : bash bonus.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

url_file() { aws sqs create-queue --queue-name "$1" --query QueueUrl --output text | tr -d '\r'; }
arn_file() { aws sqs get-queue-attributes --queue-url "$1" --attribute-names QueueArn --query Attributes.QueueArn --output text | tr -d '\r'; }

# 1. Les deux files
DLQ_URL=$(url_file "$DLQ_NOM")
FILE_URL=$(url_file "$FILE_NOM")
DLQ_ARN=$(arn_file "$DLQ_URL")
FILE_ARN=$(arn_file "$FILE_URL")

# 2. Le topic (create-topic renvoie le topic existant s'il est déjà là)
aws sns create-topic --name "lab-$PRENOM-topic" >/dev/null

# 3. Sur la file principale : un message lu reste caché 10 s, la redirection vers la DLQ,
#    et le droit pour CE topic d'y écrire
export DLQ_ARN FILE_ARN TOPIC_ARN
python - > attributs.tmp.json <<'PY'
import json, os
redirection = {"deadLetterTargetArn": os.environ["DLQ_ARN"], "maxReceiveCount": "2"}
acces = {"Version": "2012-10-17", "Statement": [{
    "Effect": "Allow",
    "Principal": {"Service": "sns.amazonaws.com"},
    "Action": "sqs:SendMessage",
    "Resource": os.environ["FILE_ARN"],
    "Condition": {"ArnEquals": {"aws:SourceArn": os.environ["TOPIC_ARN"]}},
}]}
print(json.dumps({"VisibilityTimeout": "10", "RedrivePolicy": json.dumps(redirection), "Policy": json.dumps(acces)}))
PY
aws sqs set-queue-attributes --queue-url "$FILE_URL" --attributes file://attributs.tmp.json
rm -f attributs.tmp.json

# 4. L'abonnement de la file au topic
aws sns subscribe --topic-arn "$TOPIC_ARN" --protocol sqs --notification-endpoint "$FILE_ARN" >/dev/null

echo "Prêt. Faites maintenant : source ids.sh"

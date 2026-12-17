# Amène le lab 11 à la fin de l'étape 6. Relançable sans risque.
# Lancer avec : bash rattrapage.sh   (après source ../env.sh). Compter 5 à 12 minutes.
set -euo pipefail
cd "$(dirname "$0")"

bash preparer.sh
bash alias.sh
bash certificat.sh
source ids.sh >/dev/null

# Enregistrement de validation (fait dans la console à l'étape 4). ACM met quelques secondes à le fournir.
for _ in $(seq 1 12); do
  read -r cname valeur <<< "$(aws acm describe-certificate --certificate-arn "$CERT_ARN" \
    --query "Certificate.DomainValidationOptions[0].ResourceRecord.[Name,Value]" --output text | tr -d '\r')"
  [ "$cname" != None ] && [ -n "$valeur" ] && break
  sleep 5
done
aws route53 change-resource-record-sets --hosted-zone-id "$ZONE_ID" --change-batch \
  "{\"Changes\":[{\"Action\":\"UPSERT\",\"ResourceRecordSet\":{\"Name\":\"$cname\",\"Type\":\"CNAME\",\"TTL\":300,\"ResourceRecords\":[{\"Value\":\"$valeur\"}]}}]}" >/dev/null
echo "Attente de la validation du certificat (1 à 5 minutes)..."
aws acm wait certificate-validated --certificate-arn "$CERT_ARN"

bash https.sh
bash redirection.sh
bash repare.sh >/dev/null   # au cas où la panne du bonus est active
echo "Prêt. Faites maintenant : source ids.sh"

# Étape 4 : demande le certificat ACM, validé par DNS. Relançable sans risque.
# Lancer avec : bash certificat.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

if [ "$CERT_ARN" = None ]; then
  CERT_ARN=$(aws acm request-certificate --domain-name "$NOM" --validation-method DNS \
    --tags "Key=Name,Value=lab-$PRENOM-cert" --query CertificateArn --output text | tr -d '\r')
fi
echo "Certificat demandé : $CERT_ARN"
echo "Faites maintenant : source ids.sh, puis créez l'enregistrement dans la console ACM."

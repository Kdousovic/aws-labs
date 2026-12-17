# Supprime tout le lab 11 (bonus compris). La zone DNS et le VPC du lab 3 restent. Relançable sans risque.
# Lancer avec : bash supprimer.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

echo
echo "Suppression DÉFINITIVE : enregistrements $NOM et de validation, ALB $ALB_NOM et ses listeners,"
echo "target group, instances ($INSTANCES), security groups, certificat ACM et endpoint S3 du bonus."
read -r -p "Tapez oui pour continuer : " reponse
[ "$reponse" = oui ] || { echo "Annulé."; exit 1; }

essayer() {  # essayer <commande...> : réessaie 20 fois (15 s) ; sert aux ressources encore utilisées
  local i
  for i in $(seq 1 20); do
    if "$@" >/dev/null 2>&1; then return 0; fi
    sleep 15
  done
  echo "Échec : $*" >&2
  return 1
}

# 1. Enregistrements DNS : alias app et validation ACM (la zone reste)
if [ "$ZONE_ID" != None ]; then
  filtre="ResourceRecordSets[?(Type=='A' && Name=='$NOM.') || (Type=='CNAME' && ends_with(Name, '.$NOM.'))]"
  nombre=$(aws route53 list-resource-record-sets --hosted-zone-id "$ZONE_ID" \
    --query "length($filtre)" --output text | tr -d '\r')
  if [ "$nombre" != 0 ]; then
    changements=$(aws route53 list-resource-record-sets --hosted-zone-id "$ZONE_ID" \
      --query "$filtre.{Action: 'DELETE', ResourceRecordSet: @}" --output json | tr -d '\r')
    echo "{\"Changes\": $changements}" > changements.tmp.json
    aws route53 change-resource-record-sets --hosted-zone-id "$ZONE_ID" \
      --change-batch file://changements.tmp.json >/dev/null
    rm changements.tmp.json
  fi
  echo "Enregistrements DNS supprimés."
fi

# 2. Listeners, ALB, target group
for ecouteur in "$LISTENER_HTTPS" "$LISTENER_HTTP"; do
  [ "$ecouteur" = None ] || aws elbv2 delete-listener --listener-arn "$ecouteur"
done
if [ "$ALB_ARN" != None ]; then
  aws elbv2 delete-load-balancer --load-balancer-arn "$ALB_ARN"
  aws elbv2 wait load-balancers-deleted --load-balancer-arns "$ALB_ARN"
  echo "ALB supprimé."
fi
if [ "$TG_ARN" != None ]; then essayer aws elbv2 delete-target-group --target-group-arn "$TG_ARN"; fi

# 3. Instances
if [ "$INSTANCES" != None ]; then
  echo "Arrêt des instances..."
  aws ec2 terminate-instances --instance-ids $INSTANCES >/dev/null
  aws ec2 wait instance-terminated --instance-ids $INSTANCES
fi

# 4. Security groups (l'ALB libère ses interfaces réseau avec un délai)
for sg in "$SG_APP" "$SG_ALB"; do
  if [ "$sg" != None ]; then essayer aws ec2 delete-security-group --group-id "$sg"; fi
done
echo "Security groups supprimés."

# 5. Certificat (seulement après le listener 443)
for cert in $(aws acm list-certificates --query "CertificateSummaryList[?DomainName=='$NOM'].CertificateArn" \
    --output text | tr -d '\r'); do
  essayer aws acm delete-certificate --certificate-arn "$cert"
  echo "Certificat supprimé."
done

# 6. Endpoint S3 du bonus (retrouvé par son nom)
for id in $(aws ec2 describe-vpc-endpoints --filters "Name=tag:Name,Values=$ENDPOINT_NOM" \
    --query "VpcEndpoints[?State!='deleting' && State!='deleted'].VpcEndpointId" --output text | tr -d '\r'); do
  aws ec2 delete-vpc-endpoints --vpc-endpoint-ids "$id" >/dev/null
  echo "Endpoint S3 supprimé."
done

echo "Terminé. La zone $SOUS et le VPC sont conservés."

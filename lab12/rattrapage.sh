# Amène le lab 12 à la fin de l'étape 6 : bucket, distribution, policy, IP Set et web ACL associé.
# L'étape 7 donne alors le 403 du WAF. Relançable sans risque.
# Lancer avec : bash rattrapage.sh   (après source ../env.sh). Compter 5 à 10 minutes.
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

lire() { "$@" --output text | tr -d '\r'; }

# Bucket privé et page
aws s3api head-bucket --bucket "$BUCKET_SITE" >/dev/null 2>&1 ||
  aws s3api create-bucket --bucket "$BUCKET_SITE" >/dev/null
aws s3 cp site/index.html "s3://$BUCKET_SITE/index.html"

# OAC et distribution
if [ "$DIST_ID" = None ]; then
  oac=$(lire_ou_none aws cloudfront list-origin-access-controls \
    --query "OriginAccessControlList.Items[?Name=='$OAC_NOM'].Id | [0]")
  [ "$oac" != None ] || oac=$(lire aws cloudfront create-origin-access-control --origin-access-control-config \
    "Name=$OAC_NOM,SigningProtocol=sigv4,SigningBehavior=always,OriginAccessControlOriginType=s3" \
    --query OriginAccessControl.Id)
  # CachePolicyId : politique gérée « CachingOptimized »
  cat > dist.tmp.json <<JSON
{
  "CallerReference": "lab12-$PRENOM-$(date +%s)",
  "Comment": "lab-$PRENOM-cdn",
  "Enabled": true,
  "DefaultRootObject": "index.html",
  "Origins": { "Quantity": 1, "Items": [ {
    "Id": "s3", "DomainName": "$BUCKET_SITE.s3.us-east-1.amazonaws.com",
    "OriginAccessControlId": "$oac", "S3OriginConfig": { "OriginAccessIdentity": "" } } ] },
  "DefaultCacheBehavior": {
    "TargetOriginId": "s3", "ViewerProtocolPolicy": "redirect-to-https",
    "CachePolicyId": "658327ea-f89d-4fab-a63d-7e88639e58f6", "Compress": true }
}
JSON
  DIST_ID=$(lire aws cloudfront create-distribution --distribution-config file://dist.tmp.json --query Distribution.Id)
  rm dist.tmp.json
fi
echo "Distribution : $DIST_ID"

# Policy du bucket
sed -e "s/BUCKET/$BUCKET_SITE/" -e "s/ACCOUNT/$ACCOUNT/" -e "s/DIST_ID/$DIST_ID/" policy.json.modele > policy.json
aws s3api put-bucket-policy --bucket "$BUCKET_SITE" --policy file://policy.json

# IP Set avec votre adresse
[ -n "$MON_IP" ] || { echo "IP publique introuvable." >&2; exit 1; }
if [ "$IPSET_ID" = None ]; then
  aws wafv2 create-ip-set --name "$IPSET_NOM" --scope CLOUDFRONT --region us-east-1 \
    --ip-address-version IPV4 --addresses "$MON_IP/32" >/dev/null
fi
ipset_arn=$(lire aws wafv2 list-ip-sets --scope CLOUDFRONT --region us-east-1 \
  --query "IPSets[?Name=='$IPSET_NOM'].ARN | [0]")

# Web ACL : tout autoriser, sauf les adresses de l'IP Set
if [ "$ACL_ID" = None ]; then
  visible() { echo "{\"SampledRequestsEnabled\":true,\"CloudWatchMetricsEnabled\":true,\"MetricName\":\"$1\"}"; }
  cat > regles.tmp.json <<JSON
[ { "Name": "bloquer-ip", "Priority": 0,
    "Statement": { "IPSetReferenceStatement": { "ARN": "$ipset_arn" } },
    "Action": { "Block": {} }, "VisibilityConfig": $(visible bloquer-ip) } ]
JSON
  aws wafv2 create-web-acl --name "$ACL_NOM" --scope CLOUDFRONT --region us-east-1 \
    --default-action Allow={} --rules file://regles.tmp.json \
    --visibility-config "$(visible "$ACL_NOM")" >/dev/null
  rm regles.tmp.json
fi
acl_arn=$(lire aws wafv2 list-web-acls --scope CLOUDFRONT --region us-east-1 \
  --query "WebACLs[?Name=='$ACL_NOM'].ARN | [0]")

# Association à la distribution (un web ACL neuf met parfois quelques secondes à être utilisable)
for essai in 1 2 3 4 5 6; do
  aws cloudfront get-distribution-config --id "$DIST_ID" --output json > actuelle.tmp.json
  etag=$(python -c '
import json, sys
d = json.load(open("actuelle.tmp.json"))
d["DistributionConfig"]["WebACLId"] = sys.argv[1]
json.dump(d["DistributionConfig"], open("dist.tmp.json", "w"))
print(d["ETag"])' "$acl_arn" | tr -d '\r')
  aws cloudfront update-distribution --id "$DIST_ID" --if-match "$etag" \
    --distribution-config file://dist.tmp.json >/dev/null && break
  [ "$essai" = 6 ] && exit 1
  sleep 10
done
rm -f actuelle.tmp.json dist.tmp.json

echo "Attente du déploiement..."
aws cloudfront wait distribution-deployed --id "$DIST_ID"
echo "Prêt. Faites maintenant : source ids.sh, puis l'étape 7."

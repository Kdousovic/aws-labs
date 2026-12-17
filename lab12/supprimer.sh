# Supprime tout le lab 12 (bonus compris). Relançable sans risque.
# Lancer avec : bash supprimer.sh   (après source ../env.sh). Compter 5 à 10 minutes.
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh >/dev/null

echo
echo "Suppression DÉFINITIVE : distribution $DIST_ID, son OAC, web ACL $ACL_NOM,"
echo "IP Set $IPSET_NOM, bucket $BUCKET_SITE et son contenu."
read -r -p "Tapez oui pour continuer : " reponse
[ "$reponse" = oui ] || { echo "Annulé."; exit 1; }

essayer() {  # essayer <commande...> : réessaie 20 fois (15 s) ; sert aux ressources encore utilisées
  local i
  for i in $(seq 1 20); do
    if "$@" >/dev/null 2>&1; then return 0; fi
    sleep 15
  done
  echo "Échec : $*" >&2
  "$@"
}

modifier() {  # modifier : retire le web ACL et désactive la distribution
  local etag
  aws cloudfront get-distribution-config --id "$DIST_ID" --output json > actuelle.tmp.json
  etag=$(python -c '
import json
d = json.load(open("actuelle.tmp.json"))
d["DistributionConfig"]["WebACLId"] = ""
d["DistributionConfig"]["Enabled"] = False
json.dump(d["DistributionConfig"], open("dist.tmp.json", "w"))
print(d["ETag"])' | tr -d '\r')
  aws cloudfront update-distribution --id "$DIST_ID" --if-match "$etag" \
    --distribution-config file://dist.tmp.json >/dev/null
  rm actuelle.tmp.json dist.tmp.json
}

# 1. Retirer le web ACL et désactiver la distribution. On garde en mémoire l'ACL et l'OAC utilisés.
acl_utilise=None
oac_utilise=None
if [ "$DIST_ID" != None ]; then
  acl_utilise=$(lire_ou_none aws cloudfront get-distribution-config --id "$DIST_ID" \
    --query "DistributionConfig.WebACLId")
  oac_utilise=$(lire_ou_none aws cloudfront get-distribution-config --id "$DIST_ID" \
    --query "DistributionConfig.Origins.Items[0].OriginAccessControlId")
  modifier
  echo "Web ACL retiré, distribution en cours de désactivation."
fi

# 2. Web ACL : celui du lab, et celui qui était associé (autre nom possible depuis la console)
arns=$(aws wafv2 list-web-acls --scope CLOUDFRONT --region us-east-1 \
  --query "WebACLs[?Name=='$ACL_NOM' || ARN=='$acl_utilise'].[Name,Id]" --output text | tr -d '\r')
while read -r nom id; do
  [ -n "${id:-}" ] || continue
  supprimer_acl() {
    local jeton
    jeton=$(aws wafv2 get-web-acl --name "$nom" --id "$id" --scope CLOUDFRONT --region us-east-1 \
      --query LockToken --output text | tr -d '\r')
    aws wafv2 delete-web-acl --name "$nom" --id "$id" --scope CLOUDFRONT --region us-east-1 --lock-token "$jeton"
  }
  essayer supprimer_acl
  echo "Web ACL $nom supprimé."
done <<< "$arns"

# 3. IP Set (libéré quand le web ACL est supprimé)
if [ "$IPSET_ID" != None ]; then
  supprimer_ipset() {
    local jeton
    jeton=$(aws wafv2 get-ip-set --name "$IPSET_NOM" --id "$IPSET_ID" --scope CLOUDFRONT --region us-east-1 \
      --query LockToken --output text | tr -d '\r')
    aws wafv2 delete-ip-set --name "$IPSET_NOM" --id "$IPSET_ID" --scope CLOUDFRONT --region us-east-1 --lock-token "$jeton"
  }
  essayer supprimer_ipset
  echo "IP Set supprimé."
fi

# 4. Distribution : attendre la fin de la désactivation, puis supprimer
if [ "$DIST_ID" != None ]; then
  echo "Attente de la désactivation (quelques minutes)..."
  aws cloudfront wait distribution-deployed --id "$DIST_ID"
  etag=$(aws cloudfront get-distribution-config --id "$DIST_ID" --query ETag --output text | tr -d '\r')
  aws cloudfront delete-distribution --id "$DIST_ID" --if-match "$etag"
  echo "Distribution supprimée."
fi

# 5. OAC : celui de la distribution, et ceux au nom du lab (la console les nomme d'après le bucket)
for id in $(aws cloudfront list-origin-access-controls \
    --query "OriginAccessControlList.Items[?Id=='$oac_utilise' || Name=='$OAC_NOM' || contains(Name, '$BUCKET_SITE')].Id" \
    --output text | tr -d '\r'); do
  [ "$id" != None ] || continue
  etag=$(aws cloudfront get-origin-access-control --id "$id" --query ETag --output text | tr -d '\r')
  essayer aws cloudfront delete-origin-access-control --id "$id" --if-match "$etag"
  echo "OAC supprimé."
done

# 6. Bucket
if aws s3api head-bucket --bucket "$BUCKET_SITE" >/dev/null 2>&1; then
  aws s3 rm "s3://$BUCKET_SITE" --recursive
  aws s3api delete-bucket --bucket "$BUCKET_SITE"
fi

rm -f policy.json ./*.tmp.json
echo "Terminé."

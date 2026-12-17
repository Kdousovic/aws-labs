# Noms et identifiants du lab 12.
# Charger avec : source ids.sh   (après source ../env.sh)
# Une ressource absente vaut None.

lire_ou_none() {  # lire_ou_none <commande aws et --query> ; texte, ou None si absent ou vide
  local v
  v=$("$@" --output text 2>/dev/null | tr -d '\r') || true
  echo "${v:-None}"
}

BUCKET_SITE="lab-$PRENOM-site-$ACCOUNT"
IPSET_NOM="lab-$PRENOM-ipset"
ACL_NOM="lab-$PRENOM-acl"
OAC_NOM="lab-$PRENOM-oac"

# La distribution est retrouvée par son origine : le bucket du lab
DIST_ID=$(lire_ou_none aws cloudfront list-distributions \
  --query "DistributionList.Items[?starts_with(Origins.Items[0].DomainName, '$BUCKET_SITE.')].Id | [0]")
CF=None
if [ "$DIST_ID" != None ]; then
  CF=$(lire_ou_none aws cloudfront get-distribution --id "$DIST_ID" --query Distribution.DomainName)
fi
IPSET_ID=$(lire_ou_none aws wafv2 list-ip-sets --scope CLOUDFRONT --region us-east-1 \
  --query "IPSets[?Name=='$IPSET_NOM'].Id | [0]")
ACL_ID=$(lire_ou_none aws wafv2 list-web-acls --scope CLOUDFRONT --region us-east-1 \
  --query "WebACLs[?Name=='$ACL_NOM'].Id | [0]")
MON_IP=$(curl -4 -s https://checkip.amazonaws.com | tr -d '\r')

echo "BUCKET_SITE=$BUCKET_SITE"
echo "DIST_ID=$DIST_ID CF=$CF"
echo "IPSET_ID=$IPSET_ID ACL_ID=$ACL_ID MON_IP=$MON_IP"

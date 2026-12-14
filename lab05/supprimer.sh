# Supprime toutes les ressources du lab 5. Relançable sans risque.
# Lancer avec : bash supprimer.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

nom="lab-$PRENOM-secret"

echo
echo "Suppression DÉFINITIVE : instance $INSTANCE, rôle $nom, secrets $SECRET_NOM et $AUTRE_SECRET,"
echo "bucket $BUCKET_FICHIERS (toutes les versions). La clé $ALIAS_CLE sera détruite dans 7 jours."
read -r -p "Tapez oui pour continuer : " reponse
[ "$reponse" = oui ] || { echo "Annulé."; exit 1; }

if [ "$INSTANCE" != None ]; then
  aws ec2 terminate-instances --instance-ids "$INSTANCE" >/dev/null
  aws ec2 wait instance-terminated --instance-ids "$INSTANCE"
fi

if aws iam get-instance-profile --instance-profile-name "$nom" >/dev/null 2>&1; then
  aws iam remove-role-from-instance-profile --instance-profile-name "$nom" --role-name "$nom" 2>/dev/null || true
  aws iam delete-instance-profile --instance-profile-name "$nom"
fi
if aws iam get-role --role-name "$nom" >/dev/null 2>&1; then
  aws iam delete-role-policy --role-name "$nom" --policy-name lire-un-secret 2>/dev/null || true
  aws iam detach-role-policy --role-name "$nom" \
    --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore 2>/dev/null || true
  aws iam delete-role --role-name "$nom"
fi

for secret in "$SECRET_NOM" "$AUTRE_SECRET"; do
  if aws secretsmanager describe-secret --secret-id "$secret" >/dev/null 2>&1; then
    aws secretsmanager delete-secret --secret-id "$secret" --force-delete-without-recovery >/dev/null
  fi
done

if aws s3api head-bucket --bucket "$BUCKET_FICHIERS" >/dev/null 2>&1; then
  for liste in Versions DeleteMarkers; do
    aws s3api list-object-versions --bucket "$BUCKET_FICHIERS" \
      --query "$liste[].[Key,VersionId]" --output text | tr -d '\r' |
    while IFS=$'\t' read -r cle version; do
      [ -n "$version" ] || continue
      aws s3api delete-object --bucket "$BUCKET_FICHIERS" --key "$cle" --version-id="$version" >/dev/null
    done
  done
  aws s3 rb "s3://$BUCKET_FICHIERS"
fi

if [ "$CLE_ARN" != None ]; then
  aws kms delete-alias --alias-name "$ALIAS_CLE"
  aws kms schedule-key-deletion --key-id "$CLE_ARN" --pending-window-in-days 7 >/dev/null
fi
rm -f ./*.tmp.json recu.json
echo "Terminé."

# Définit la fonction as_role. Charger avec : source as_role.sh
# Usage : as_role <commande...>   (exécutée avec des identifiants STS temporaires)
as_role() {
  local creds cle secret jeton
  creds=$(aws sts assume-role --role-arn "$ROLE_ARN" --role-session-name "lab-$PRENOM" \
    --query "Credentials.[AccessKeyId,SecretAccessKey,SessionToken]" --output text | tr -d '\r')
  [ -n "$creds" ] || return 1
  read -r cle secret jeton <<< "$creds"
  # Les variables ne valent que pour cette commande : votre session SSO reste intacte
  AWS_ACCESS_KEY_ID="$cle" AWS_SECRET_ACCESS_KEY="$secret" AWS_SESSION_TOKEN="$jeton" "$@"
}

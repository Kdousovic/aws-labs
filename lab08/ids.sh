# Retrouve les identifiants du lab 8 et prépare les paramètres de la pile.
# Charger avec : source ids.sh   (après source ../env.sh)
# Une ressource absente vaut None.

lire_ou_none() {  # lire_ou_none <commande aws et --query> ; texte, ou None si absent ou vide
  local v
  v=$("$@" --output text 2>/dev/null | tr -d '\r') || true
  echo "${v:-None}"
}

STACK="lab-$PRENOM-cicd"
BUCKET_DEPLOY="lab-$PRENOM-deploy-$ACCOUNT"
ROLE_DEPLOY="lab-$PRENOM-deploy"
ROLE_DEPLOY_ARN="arn:aws:iam::$ACCOUNT:role/$ROLE_DEPLOY"

# Valeur complète du sub. Pour votre propre dépôt : export GITHUB_SUB="repo:ORG/DEPOT:ref:refs/heads/main"
# avant de charger ce fichier. Exemple fictif par défaut.
GITHUB_SUB="${GITHUB_SUB:-repo:Kdousovic/aws-labs:ref:refs/heads/main}"

STACK_ETAT=$(lire_ou_none aws cloudformation describe-stacks --stack-name "$STACK" --query "Stacks[0].StackStatus")

# Fournisseur OIDC GitHub : un seul par compte.
# Pile absente : y en a-t-il déjà un dans le compte ? Pile présente : on garde son paramètre actuel,
# sinon la pile supprimerait le fournisseur qu'elle a elle-même créé.
if [ "$STACK_ETAT" = None ]; then
  OIDC_ARN=$(lire_ou_none aws iam list-open-id-connect-providers \
    --query "OpenIDConnectProviderList[?ends_with(Arn,'/token.actions.githubusercontent.com')].Arn | [0]")
else
  OIDC_ARN=$(lire_ou_none aws cloudformation describe-stacks --stack-name "$STACK" \
    --query "Stacks[0].Parameters[?ParameterKey=='FournisseurOidcArn'].ParameterValue | [0]")
fi
OIDC_VALEUR=$OIDC_ARN
if [ "$OIDC_ARN" = None ]; then OIDC_VALEUR=""; fi

# Paramètres à donner à chaque deploy
PARAMS=("Prenom=$PRENOM" "GitHubSub=$GITHUB_SUB" "FournisseurOidcArn=$OIDC_VALEUR")

simuler() {  # simuler <action> <ARN de ressource> [options supplémentaires] : décision IAM du rôle
  aws iam simulate-principal-policy --policy-source-arn "$ROLE_DEPLOY_ARN" \
    --action-names "$1" --resource-arns "$2" "${@:3}" \
    --query "EvaluationResults[0].[EvalActionName,EvalResourceName,EvalDecision]" --output text | tr -d '\r'
}

echo "STACK=$STACK STACK_ETAT=$STACK_ETAT"
echo "BUCKET_DEPLOY=$BUCKET_DEPLOY"
echo "ROLE_DEPLOY_ARN=$ROLE_DEPLOY_ARN"
echo "GITHUB_SUB=$GITHUB_SUB"
echo "OIDC_ARN=$OIDC_ARN"

# Supprime la pile du lab 8 : rôle, bucket de déploiement et, si la pile l'a créé, le fournisseur OIDC.
# Lancer avec : bash supprimer.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

if [ "$STACK_ETAT" = None ]; then echo "Aucune pile $STACK : rien à faire."; exit 0; fi

echo
echo "Suppression DÉFINITIVE de la pile $STACK et de son contenu (bucket $BUCKET_DEPLOY vidé)."
echo "Un fournisseur OIDC GitHub déjà présent avant la pile n'est pas touché."
read -r -p "Tapez oui pour continuer : " reponse
[ "$reponse" = oui ] || { echo "Annulé."; exit 1; }

# Un bucket non vide bloque la suppression de la pile
if aws s3api head-bucket --bucket "$BUCKET_DEPLOY" >/dev/null 2>&1; then
  aws s3 rm "s3://$BUCKET_DEPLOY" --recursive
fi

aws cloudformation delete-stack --stack-name "$STACK"
aws cloudformation wait stack-delete-complete --stack-name "$STACK"
rm -f role-cicd.tmp.yaml
echo "Terminé."

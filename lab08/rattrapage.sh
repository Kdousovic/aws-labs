# Déploie la pile du lab 8 avec le modèle de départ si elle manque. Relançable sans risque.
# Attention : sur une pile déjà modifiée (étape 6 ou facultatif), elle la ramène au modèle de départ.
# Lancer avec : bash rattrapage.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

# Une création échouée laisse une pile vide en ROLLBACK_COMPLETE : il faut la supprimer avant de recommencer
if [ "$STACK_ETAT" = ROLLBACK_COMPLETE ]; then
  aws cloudformation delete-stack --stack-name "$STACK"
  aws cloudformation wait stack-delete-complete --stack-name "$STACK"
  source ids.sh >/dev/null
fi

aws cloudformation deploy --template-file role-cicd.yaml --stack-name "$STACK" \
  --capabilities CAPABILITY_NAMED_IAM --parameter-overrides "${PARAMS[@]}" \
  --tags "Name=$STACK" --no-fail-on-empty-changeset

echo "Prêt. Faites maintenant : source ids.sh"

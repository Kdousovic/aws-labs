# Supprime l'instance, la base, le DB subnet group et le rôle du lab 6. Le VPC reste.
# Lancer avec : bash supprimer.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

nom="lab-$PRENOM-taskboard-app"
groupe="lab-$PRENOM-db-subnets"
db="lab-$PRENOM-db"

echo
echo "Suppression DÉFINITIVE, sans sauvegarde : base $db (et ses données), $groupe, rôle $nom."
echo "Instance à terminer : $INSTANCE"
read -r -p "Tapez oui pour continuer : " reponse
[ "$reponse" = oui ] || { echo "Annulé."; exit 1; }

if [ "$INSTANCE" != None ]; then
  aws ec2 terminate-instances --instance-ids "$INSTANCE" >/dev/null
  aws ec2 wait instance-terminated --instance-ids "$INSTANCE"
fi

if [ "$DB_ETAT" != None ]; then
  if [ "$DB_ETAT" != deleting ]; then
    [ "$DB_ETAT" != creating ] || aws rds wait db-instance-available --db-instance-identifier "$db"
    aws rds delete-db-instance --db-instance-identifier "$db" \
      --skip-final-snapshot --delete-automated-backups >/dev/null
  fi
  echo "Suppression de la base (plusieurs minutes)..."
  aws rds wait db-instance-deleted --db-instance-identifier "$db"
fi

if aws rds describe-db-subnet-groups --db-subnet-group-name "$groupe" >/dev/null 2>&1; then
  aws rds delete-db-subnet-group --db-subnet-group-name "$groupe"
fi

if aws iam get-instance-profile --instance-profile-name "$nom" >/dev/null 2>&1; then
  aws iam remove-role-from-instance-profile --instance-profile-name "$nom" --role-name "$nom" 2>/dev/null || true
  aws iam delete-instance-profile --instance-profile-name "$nom"
fi
if aws iam get-role --role-name "$nom" >/dev/null 2>&1; then
  aws iam delete-role-policy --role-name "$nom" --policy-name lire-secret-db 2>/dev/null || true
  aws iam delete-role --role-name "$nom"
fi
rm -f policy.tmp.json user-data.tmp.sh
echo "Terminé."

# Crée ce qui manque : réseau (lab 3), base et rôle. Relançable sans risque.
# Lancer avec : bash rattrapage.sh   (après source ../env.sh). Compter 10 minutes pour la base.
set -euo pipefail
cd "$(dirname "$0")"

bash reseau.sh
source ids.sh

if [ "$DB_ETAT" = None ]; then
  aws rds describe-db-subnet-groups --db-subnet-group-name "lab-$PRENOM-db-subnets" >/dev/null 2>&1 ||
    aws rds create-db-subnet-group --db-subnet-group-name "lab-$PRENOM-db-subnets" \
      --db-subnet-group-description "TaskBoard prive" --subnet-ids "$SUBNET_PRIV_A" "$SUBNET_PRIV_B" \
      --tags "Key=Name,Value=lab-$PRENOM-db-subnets" >/dev/null
  aws rds create-db-instance --db-instance-identifier "lab-$PRENOM-db" \
    --engine postgres --db-instance-class db.t4g.micro --allocated-storage 20 --storage-type gp3 \
    --storage-encrypted --db-name taskboard --master-username taskboard --manage-master-user-password \
    --db-subnet-group-name "lab-$PRENOM-db-subnets" --vpc-security-group-ids "$SG_DB" \
    --no-publicly-accessible --no-multi-az --tags "Key=Name,Value=lab-$PRENOM-db" >/dev/null
fi

echo "Attente de la base..."
aws rds wait db-instance-available --db-instance-identifier "lab-$PRENOM-db"
bash role.sh
echo "Prêt. Faites maintenant : source ids.sh"

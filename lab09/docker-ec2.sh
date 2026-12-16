# Secours si Docker n'est pas installé sur le poste : une instance avec Docker, accessible par Session Manager.
# Lancer avec : bash docker-ec2.sh   (après source ../env.sh). Supprimée par supprimer.sh.
set -euo pipefail
cd "$(dirname "$0")"

nom="lab-$PRENOM-docker"

if ! aws iam get-role --role-name "$nom" >/dev/null 2>&1; then
  aws iam create-role --role-name "$nom" --assume-role-policy-document \
    '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}' >/dev/null
fi
for p in AmazonSSMManagedInstanceCore AmazonEC2ContainerRegistryPowerUser; do
  aws iam attach-role-policy --role-name "$nom" --policy-arn "arn:aws:iam::aws:policy/$p"
done
if ! aws iam get-instance-profile --instance-profile-name "$nom" >/dev/null 2>&1; then
  aws iam create-instance-profile --instance-profile-name "$nom" >/dev/null
  aws iam add-role-to-instance-profile --instance-profile-name "$nom" --role-name "$nom"
  sleep 15   # le temps que IAM propage le profil
fi

INSTANCE=$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=$nom" "Name=instance-state-name,Values=pending,running" \
  --query "Reservations[0].Instances[0].InstanceId" --output text | tr -d '\r')

if [ "$INSTANCE" = None ]; then
  # VPC par défaut, security group par défaut : aucun port ouvert depuis Internet
  INSTANCE=$(aws ec2 run-instances --image-id "$AMI" --instance-type t3.small \
    --iam-instance-profile "Name=$nom" \
    --user-data '#!/bin/bash
dnf install -y docker git
systemctl enable --now docker
git clone --depth 1 https://github.com/Kdousovic/aws-labs.git /opt/aws-labs' \
    --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$nom}]" \
    --query "Instances[0].InstanceId" --output text | tr -d '\r')
fi

aws ec2 wait instance-status-ok --instance-ids "$INSTANCE"
echo "Instance prête : $INSTANCE (facturée à l'heure)"
echo "Ouvrez la session : aws ssm start-session --target $INSTANCE"

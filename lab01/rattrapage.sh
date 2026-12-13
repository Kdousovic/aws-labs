# Recrée le VPC par défaut s'il manque. Lancer avec : bash rattrapage.sh
# Prérequis : source ../env.sh
vpc=$(aws ec2 describe-vpcs --filters Name=is-default,Values=true \
  --query "Vpcs[0].VpcId" --output text | tr -d '\r')

case "$vpc" in
  vpc-*) echo "VPC par défaut déjà présent : $vpc" ;;
  None)  aws ec2 create-default-vpc --query Vpc.VpcId --output text ;;
  *)     echo "Impossible de lire les VPC : vérifiez la connexion SSO." >&2; exit 1 ;;
esac

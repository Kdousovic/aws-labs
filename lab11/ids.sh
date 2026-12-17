# Noms et identifiants du lab 11.
# Charger avec : source ids.sh   (après source ../env.sh)
# Une ressource absente vaut None.

lire_ou_none() {  # lire_ou_none <commande aws et --query> ; texte, ou None si absent ou vide
  local v
  v=$("$@" --output text 2>/dev/null | tr -d '\r') || true
  echo "${v:-None}"
}
chercher() {  # chercher <commande ec2 describe> <requête> <valeur du tag Name>
  lire_ou_none aws ec2 "$1" --filters "Name=tag:Name,Values=$3" --query "$2"
}

# Domaine (repris de env.sh, sinon calculé ici)
DOMAINE="${DOMAINE:-taskboards.click}"
SOUS="${PRENOM}.${DOMAINE}"
NOM="app.${SOUS}"
export DOMAINE SOUS NOM

# Réseau (lab 3)
VPC=$(chercher describe-vpcs "Vpcs[0].VpcId" "lab-$PRENOM-vpc")
SUBNET_PUB_A=$(chercher describe-subnets "Subnets[0].SubnetId" "lab-$PRENOM-public-1a")
SUBNET_PUB_B=$(chercher describe-subnets "Subnets[0].SubnetId" "lab-$PRENOM-public-1b")
RT_PRIVEE=$(chercher describe-route-tables "RouteTables[0].RouteTableId" "lab-$PRENOM-rt-private")

# Noms du lab 11
ALB_NOM="lab-$PRENOM-alb"
TG_NOM="lab-$PRENOM-tg"
SG_ALB_NOM="lab-$PRENOM-alb"
SG_APP_NOM="lab-$PRENOM-app"
ENDPOINT_NOM="lab-$PRENOM-s3"       # bonus

# Ressources du lab 11
SG_ALB=$(chercher describe-security-groups "SecurityGroups[0].GroupId" "$SG_ALB_NOM")
SG_APP=$(chercher describe-security-groups "SecurityGroups[0].GroupId" "$SG_APP_NOM")
INSTANCES=$(lire_ou_none aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=lab-$PRENOM-web-a,lab-$PRENOM-web-b" \
            "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query "Reservations[].Instances[].InstanceId")
ALB_ARN=$(lire_ou_none aws elbv2 describe-load-balancers --names "$ALB_NOM" --query "LoadBalancers[0].LoadBalancerArn")
ALB_DNS=$(lire_ou_none aws elbv2 describe-load-balancers --names "$ALB_NOM" --query "LoadBalancers[0].DNSName")
ALB_ZONE=$(lire_ou_none aws elbv2 describe-load-balancers --names "$ALB_NOM" --query "LoadBalancers[0].CanonicalHostedZoneId")
TG_ARN=$(lire_ou_none aws elbv2 describe-target-groups --names "$TG_NOM" --query "TargetGroups[0].TargetGroupArn")
LISTENER_HTTP=None
LISTENER_HTTPS=None
if [ "$ALB_ARN" != None ]; then
  LISTENER_HTTP=$(lire_ou_none aws elbv2 describe-listeners --load-balancer-arn "$ALB_ARN" --query "Listeners[?Port==\`80\`].ListenerArn | [0]")
  LISTENER_HTTPS=$(lire_ou_none aws elbv2 describe-listeners --load-balancer-arn "$ALB_ARN" --query "Listeners[?Port==\`443\`].ListenerArn | [0]")
fi
ZONE_ID=$(lire_ou_none aws route53 list-hosted-zones-by-name --dns-name "$SOUS" --query "HostedZones[?Name=='$SOUS.'].Id | [0]")
CERT_ARN=$(lire_ou_none aws acm list-certificates --query "CertificateSummaryList[?DomainName=='$NOM'].CertificateArn | [0]")

echo "NOM=$NOM ZONE_ID=$ZONE_ID"
echo "VPC=$VPC SG alb=$SG_ALB app=$SG_APP"
echo "INSTANCES=$INSTANCES"
echo "ALB_DNS=$ALB_DNS"
echo "TG_ARN=$TG_ARN"
echo "LISTENER 80=$LISTENER_HTTP"
echo "LISTENER 443=$LISTENER_HTTPS"
echo "CERT_ARN=$CERT_ARN"

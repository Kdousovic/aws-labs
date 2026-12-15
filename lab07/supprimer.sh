# Supprime tout ce que le lab 7 a créé : ALB, target group, groupe Auto Scaling, launch template,
# instances, security groups, Flow Logs, rôles, journaux, alarme et sujet SNS. Le VPC reste.
# Lancer avec : bash supprimer.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

echo
echo "Suppression DÉFINITIVE : ALB $ALB_NOM, groupe $ASG_NOM et ses instances ($INSTANCES),"
echo "target group, launch template, Flow Logs, rôles $ROLE_APP et $ROLE_FLOW,"
echo "groupes de journaux $LOGS_APP et $LOGS_FLOW (leur contenu est perdu), alarme et sujet SNS."
read -r -p "Tapez oui pour continuer : " reponse
[ "$reponse" = oui ] || { echo "Annulé."; exit 1; }

essayer() {  # essayer <commande...> : réessaie 20 fois (15 s) ; sert aux ressources encore utilisées
  local i
  for i in $(seq 1 20); do
    if "$@" 2>/dev/null; then return 0; fi
    sleep 15
  done
  echo "Échec : $*" >&2
  return 1
}

# 1. Groupe Auto Scaling et instances
if [ "$ASG" != None ]; then
  aws autoscaling delete-auto-scaling-group --auto-scaling-group-name "$ASG_NOM" --force-delete
  echo "Arrêt des instances..."
  while [ "$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG_NOM" \
      --query "length(AutoScalingGroups)" --output text | tr -d '\r')" != 0 ]; do
    sleep 10
  done
fi

# 2. ALB (l'écouteur part avec lui), puis target group
if [ "$ALB_ARN" != None ]; then
  aws elbv2 delete-load-balancer --load-balancer-arn "$ALB_ARN"
  aws elbv2 wait load-balancers-deleted --load-balancer-arns "$ALB_ARN"
fi
if [ "$TG_ARN" != None ]; then
  essayer aws elbv2 delete-target-group --target-group-arn "$TG_ARN"
fi

# 3. Launch template, Flow Logs, alarme, sujet SNS
if [ "$LT_ID" != None ]; then aws ec2 delete-launch-template --launch-template-id "$LT_ID" >/dev/null; fi
if [ "$FLOW_LOG_ID" != None ]; then aws ec2 delete-flow-logs --flow-log-ids "$FLOW_LOG_ID" >/dev/null; fi
aws cloudwatch delete-alarms --alarm-names "$ALARME" || true   # absente sans l'étape facultative
aws sns delete-topic --topic-arn "$TOPIC_ARN"

# 4. Journaux (après les instances, sinon l'agent recrée le groupe)
for groupe in "$LOGS_APP" "$LOGS_FLOW"; do
  if aws logs describe-log-groups --log-group-name-prefix "$groupe" \
      --query "logGroups[?logGroupName=='$groupe'].logGroupName" --output text | grep -q .; then
    aws logs delete-log-group --log-group-name "$groupe"
  fi
done

# 5. Rôles
if aws iam get-instance-profile --instance-profile-name "$ROLE_APP" >/dev/null 2>&1; then
  aws iam remove-role-from-instance-profile --instance-profile-name "$ROLE_APP" --role-name "$ROLE_APP" 2>/dev/null || true
  aws iam delete-instance-profile --instance-profile-name "$ROLE_APP"
fi
if aws iam get-role --role-name "$ROLE_APP" >/dev/null 2>&1; then
  for politique in AmazonSSMManagedInstanceCore CloudWatchAgentServerPolicy; do
    aws iam detach-role-policy --role-name "$ROLE_APP" --policy-arn "arn:aws:iam::aws:policy/$politique" 2>/dev/null || true
  done
  aws iam delete-role --role-name "$ROLE_APP"
fi
if aws iam get-role --role-name "$ROLE_FLOW" >/dev/null 2>&1; then
  aws iam delete-role-policy --role-name "$ROLE_FLOW" --policy-name ecrire-flowlogs 2>/dev/null || true
  aws iam delete-role --role-name "$ROLE_FLOW"
fi

# 6. Security groups : les instances et l'ALB sont partis, mais l'ALB libère ses interfaces réseau avec un délai
for sg in "$SG_APP" "$SG_ALB"; do
  if [ "$sg" != None ]; then essayer aws ec2 delete-security-group --group-id "$sg"; fi
done

rm -f policy.tmp.json user-data.tmp.sh lt.tmp.json
echo "Terminé. Le VPC est conservé."

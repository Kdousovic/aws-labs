# 🚀 Lab 4 · TaskBoard sur EC2, géré sans SSH

[⬅️ Lab 3](../lab03/README.md) · [🏠 Accueil](../README.md) · [Lab 5 ➡️](../lab05/README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 90 min | Déployer TaskBoard, puis administrer l'instance sans SSH : Session Manager, rôle d'instance, audit et Patch Manager |

```mermaid
flowchart LR
    U[👤 Votre poste] -->|HTTP 80, votre IP/32| SG[🛡️ SG web]
    subgraph VPC["🏠 Votre VPC · sous-réseau public 1a"]
        SG --> EC2[🖥️ EC2 · service taskboard]
        EC2 --> F[(📄 tasks.json)]
    end
    GH[🐙 GitHub] -.->|git clone au démarrage| EC2
    SSM[🧰 Systems Manager] <-.->|shell et patchs, sans port 22| EC2
```

## ✅ Avant de commencer

Installez le [plugin Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html) pour Windows, puis **rouvrez Git Bash**. Contrôle :

```bash
session-manager-plugin --version
```

## 🏁 Point de départ

À la racine du dépôt :

```bash
source env.sh
cd lab04
source ids.sh
```

Si `VPC`, `SUBNET_PUB_A` ou `SG_WEB` vaut `None` (lab 3 absent ou incomplet) :

```bash
bash rattrapage.sh
source ids.sh
```

| Fichier | Contenu |
| --- | --- |
| `app/taskboard.py` | l'application (Python standard) |
| `app/taskboard.service` | le service systemd |
| `user-data.sh` | script exécuté au premier démarrage |
| `ids.sh` | retrouve vos identifiants par le tag `Name` |
| `role.sh`, `trust.json` | rôle de l'instance pour Systems Manager |
| `supprimer.sh` | termine l'instance et supprime le rôle |

| Route | Rôle |
| --- | --- |
| `GET /` | page web : lister et ajouter des tâches |
| `GET /api/tasks`, `POST /api/tasks` | les tâches, en JSON |
| `GET /health` | état de l'application |

## 👣 Étapes

### 1️⃣ Créer le rôle de l'instance

Sans rôle, l'instance ne peut pas parler à Systems Manager. [role.sh](role.sh) crée le rôle et l'*instance profile* `lab-<prenom>-ssm`, avec la policy AWS `AmazonSSMManagedInstanceCore`.

```bash
bash role.sh
```

### 2️⃣ Lancer l'instance

Lisez d'abord [user-data.sh](user-data.sh) et [app/taskboard.service](app/taskboard.service) : qu'est-ce qui sera installé et lancé ?

```bash
INSTANCE=$(aws ec2 run-instances \
  --image-id "$AMI" \
  --instance-type t3.micro \
  --subnet-id "$SUBNET_PUB_A" \
  --security-group-ids "$SG_WEB" \
  --iam-instance-profile "Name=lab-$PRENOM-ssm" \
  --user-data file://user-data.sh \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=lab-$PRENOM-taskboard},{Key=Patch Group,Value=lab-$PRENOM}]" \
  --query "Instances[0].InstanceId" --output text | tr -d '\r')
echo $INSTANCE
```

### 3️⃣ Tester la page

```bash
aws ec2 wait instance-running --instance-ids "$INSTANCE"
source ids.sh
curl --retry 30 --retry-delay 10 --retry-connrefused --connect-timeout 5 "http://$IP/health"
echo "http://$IP/"
```

Le user data travaille pendant 1 à 3 minutes, `curl` réessaie tout seul. Ouvrez ensuite l'adresse dans le navigateur (**http**, pas https), puis ajoutez une tâche dans la page et une avec l'API :

```bash
curl -X POST "http://$IP/api/tasks" -H "Content-Type: application/json" -d '{"title":"Tester le lab 4"}'
curl "http://$IP/api/tasks"
```

### 4️⃣ Couper le port 80

```bash
REGLE=$(aws ec2 describe-security-groups --group-ids "$SG_WEB" \
  --query "SecurityGroups[0].IpPermissions[].IpRanges[].CidrIp" --output text | tr -d '\r')
echo $REGLE

for cidr in $REGLE; do
  aws ec2 revoke-security-group-ingress --group-id "$SG_WEB" --protocol tcp --port 80 --cidr "$cidr"
done
curl --connect-timeout 5 "http://$IP/health"
```

Résultat attendu : **timeout**. L'application tourne toujours, mais le security group ne laisse plus passer. Remettez la règle :

```bash
for cidr in $REGLE; do
  aws ec2 authorize-security-group-ingress --group-id "$SG_WEB" --protocol tcp --port 80 --cidr "$cidr"
done
curl --connect-timeout 5 "http://$IP/health"
```

### 5️⃣ Arrêter puis redémarrer

```bash
echo "IP avant : $IP"
aws ec2 stop-instances --instance-ids "$INSTANCE"
aws ec2 wait instance-stopped --instance-ids "$INSTANCE"
aws ec2 start-instances --instance-ids "$INSTANCE"
aws ec2 wait instance-running --instance-ids "$INSTANCE"
source ids.sh
curl --retry 30 --retry-delay 10 --retry-connrefused --connect-timeout 5 "http://$IP/api/tasks"
```

L'IP publique a **changé**. Les tâches sont toujours là (le disque est conservé) et le service a redémarré tout seul.

### 6️⃣ Ouvrir un shell avec Session Manager

```bash
aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$INSTANCE" \
  --query "InstanceInformationList[0].PingStatus" --output text
```

Attendez `Online`, puis ouvrez la session :

```bash
aws ssm start-session --target "$INSTANCE"
```

Dans la session (vous êtes **sur l'instance**) :

```bash
systemctl status taskboard --no-pager
sudo tail -n 30 /var/log/cloud-init-output.log
exit
```

Variante console : **EC2 > Instances > votre instance > Connect > Session Manager > Connect**.

Aucune règle sur le port 22 n'a été nécessaire. Contrôlez :

```bash
aws ec2 describe-security-groups --group-ids "$SG_WEB" \
  --query "SecurityGroups[0].IpPermissions[].FromPort" --output text
```

### 7️⃣ Atteindre TaskBoard par redirection de port

Session Manager peut aussi relier un port de **votre poste** à un port de l'instance, sans règle sur le port 80 et sans votre adresse IP.

```bash
aws ssm start-session --target "$INSTANCE" \
  --document-name AWS-StartPortForwardingSession \
  --parameters "portNumber=80,localPortNumber=8080"
```

| Paramètre | Rôle |
| --- | --- |
| `AWS-StartPortForwardingSession` | document AWS qui crée le tunnel |
| `portNumber=80` | port **sur l'instance** (TaskBoard) |
| `localPortNumber=8080` | port **sur votre poste** |

La commande reste ouverte tant que le tunnel existe. Ouvrez un **second** Git Bash, puis :

```bash
source env.sh
cd lab04
curl http://localhost:8080/health
curl http://localhost:8080/api/tasks
```

Essayez aussi `http://localhost:8080/` dans le navigateur. Fermez le tunnel avec `Ctrl+C` dans le premier terminal.

> 💡 **Astuce**
>
> Pour constater que le tunnel n'utilise pas le security group, retirez la règle du port 80 (boucle de l'étape 4️⃣) : `localhost:8080` répond toujours. Remettez ensuite la règle.

### 8️⃣ Voir quelle identité l'instance utilise

Votre application n'a besoin d'aucune clé : l'instance reçoit des **identifiants temporaires** de son rôle, et la CLI les utilise automatiquement. Rouvrez une session :

```bash
aws ssm start-session --target "$INSTANCE"
```

Dans la session, demandez qui vous êtes :

```bash
aws sts get-caller-identity --region us-east-1
exit
```

L'`Arn` contient `assumed-role/lab-<prenom>-ssm/i-...` : l'instance agit avec le rôle, pas avec un utilisateur. Aucune clé n'est stockée sur l'instance et les identifiants se renouvellent seuls.

### 9️⃣ Auditer les sessions et exécuter sans session

Chaque `StartSession` est enregistré par **CloudTrail**. Retrouvez les vôtres :

```bash
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=StartSession \
  --max-results 5 \
  --query "Events[].[EventTime,Username,EventName]" --output table
```

> ℹ️ **À noter**
>
> CloudTrail met jusqu'à 15 minutes à afficher un événement. Si la liste est vide, continuez et revenez-y plus tard.

*Run Command* exécute une commande sur l'instance **sans ouvrir de session**. Redémarrez TaskBoard :

```bash
CMD=$(aws ssm send-command --instance-ids "$INSTANCE" --document-name AWS-RunShellScript \
  --parameters 'commands=["systemctl restart taskboard","systemctl is-active taskboard"]' \
  --query Command.CommandId --output text | tr -d '\r')

aws ssm get-command-invocation --command-id "$CMD" --instance-id "$INSTANCE" \
  --query "[Status,StandardOutputContent]" --output text
```

Relancez la seconde commande jusqu'à `Success` : la sortie doit contenir `active`. Vérifiez que la page répond encore :

```bash
curl "http://$IP/health"
```

### 🔟 Patch Manager : analyser (Scan)

`Scan` compare les paquets de l'instance à la *patch baseline* (la liste des correctifs approuvés), sans rien installer.

Vous ne vous connectez pas à l'instance : vous demandez à Systems Manager d'y exécuter un *document* (un script fourni par AWS).

| Commande | Ce qu'elle fait |
| --- | --- |
| `send-command` | envoie le document `AWS-RunPatchBaseline` à l'instance, avec `Operation=Scan` ; renvoie un identifiant, gardé dans `CMD` |
| `list-command-invocations` | affiche l'état de cet envoi : `InProgress`, puis `Success` ou `Failed` |
| `describe-instance-patch-states` | lit le bilan : correctifs installés, manquants, en échec, et date de l'analyse |

```bash
CMD=$(aws ssm send-command --instance-ids "$INSTANCE" --document-name AWS-RunPatchBaseline \
  --parameters Operation=Scan --query Command.CommandId --output text | tr -d '\r')

aws ssm list-command-invocations --command-id "$CMD" \
  --query "CommandInvocations[0].Status" --output text
```

Relancez la seconde commande jusqu'à `Success` (1 à 2 minutes), puis lisez la conformité :

```bash
aws ssm describe-instance-patch-states --instance-ids "$INSTANCE" \
  --query "InstancePatchStates[0].{Operation:Operation,Installes:InstalledCount,Manquants:MissingCount,Echecs:FailedCount,Fin:OperationEndTime}" \
  --output table
```

> ℹ️ **À noter**
>
> `Manquants = 0` est un résultat normal. Amazon Linux 2023 reste sur la version des dépôts de son AMI, et l'AMI utilisée ici est la plus récente.

### 1️⃣1️⃣ Patch Manager : installer (Install)

`Install` installe les correctifs manquants et peut redémarrer l'instance.

```bash
CMD=$(aws ssm send-command --instance-ids "$INSTANCE" --document-name AWS-RunPatchBaseline \
  --parameters Operation=Install --query Command.CommandId --output text | tr -d '\r')

aws ssm list-command-invocations --command-id "$CMD" \
  --query "CommandInvocations[0].Status" --output text
```

Après `Success`, relisez la conformité (commande de l'étape 🔟) : `Operation` vaut maintenant `Install`. Dans la console : **Systems Manager > Patch Manager**.

## 🔍 Vérification

```bash
curl "http://$IP/health"
curl "http://$IP/api/tasks"
```

> ✅ **Réussi si :** la page TaskBoard répond, un shell s'ouvre sans SSH, TaskBoard est joignable par `localhost:8080`, et le rapport de conformité est lisible (même sans correctif manquant).

## 🧹 Nettoyage

> ⚠️ **Attention**
>
> Terminer l'instance est **définitif** : les tâches enregistrées dessus sont perdues. **Gardez le VPC.**

Le script affiche l'instance et le rôle concernés, puis demande de taper `oui` :

```bash
bash supprimer.sh
```

## 🆘 Si ça bloque

**La page ne répond pas** : vérifiez dans cet ordre.

1. L'adresse commence par `http://`, pas `https://`.
2. Votre IP a-t-elle changé (autre Wi-Fi, VPN) ? `source ids.sh` relit `MON_IP`, puis :

```bash
aws ec2 authorize-security-group-ingress --group-id "$SG_WEB" --protocol tcp --port 80 --cidr "$MON_IP/32"
```

3. Le user data a-t-il réussi ? Lisez la console de l'instance (cherchez `error` ou `fatal`) :

```bash
aws ec2 get-console-output --instance-id "$INSTANCE" --latest --query Output --output text
```

**Session Manager et Patch Manager**

- `SessionManagerPlugin is not found` : installez le plugin, puis rouvrez Git Bash.
- L'affichage de la session bloque : `winpty aws ssm start-session --target "$INSTANCE"`, ou utilisez la console.
- `PingStatus` vaut `None` : attendez 2 minutes. Vérifiez que l'instance a été lancée avec `--iam-instance-profile`.
- `TargetNotConnected` : l'instance est arrêtée ou pas encore `Online`.
- `Invalid IAM Instance Profile name` : attendez 15 secondes, relancez `run-instances`.
- `AccessDenied` sur `ssm` ou `iam` : droits manquants, voyez le formateur.

**Redirection et audit**

- `curl: (7)` sur `localhost:8080` : le tunnel n'est pas ouvert, ou le premier terminal a été fermé.
- `Address already in use` : le port est pris, utilisez `localPortNumber=8081`.
- Liste CloudTrail vide : attendez 15 minutes. `AccessDenied` : droit `cloudtrail:LookupEvents` manquant, voyez le formateur.
- `get-command-invocation` renvoie `InvocationDoesNotExist` : relancez-la quelques secondes plus tard.

**Autres cas**

- `$'\r': command not found` dans la console : `user-data.sh` a des fins de ligne Windows. Faites `sed -i 's/\r$//' user-data.sh`, terminez l'instance et relancez-en une.
- `'charmap' codec can't encode` : `export AWS_CLI_OUTPUT_ENCODING=UTF-8`, puis relancez la commande.
- Le user data ne s'exécute qu'au **premier** démarrage : après correction, créez une nouvelle instance.
- `InvalidSubnetID.Malformed` ou `None` : `bash rattrapage.sh`, puis `source ids.sh`.
- Le `curl` de l'étape 4 ne fait pas de timeout : `echo $REGLE` doit lister les adresses autorisées.

---

[⬅️ Lab 3](../lab03/README.md) · [🏠 Accueil](../README.md) · [Lab 5 ➡️](../lab05/README.md)

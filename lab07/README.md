# 🕵️ Lab 7 · Retrouver la panne

[⬅️ Lab 6](../lab06/README.md) · [🏠 Accueil](../README.md) · [Lab 8 ➡️](../lab08/README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 50 min (+ 20 min facultatives) | Retrouver la cause d'une panne derrière un load balancer, avec des preuves : états des cibles, journaux, Flow Logs, CloudTrail |

🖱️ = console, pour **observer** (états, graphiques, rapports) · ⌨️ = CLI, pour **créer, corriger, vérifier**. L'outil est indiqué dans chaque titre d'étape.

```mermaid
flowchart LR
    U[👤 Votre poste] -->|HTTP 80, votre IP/32| ALB
    subgraph VPC["🏠 Votre VPC"]
        ALB["⚖️ ALB lab-prenom-alb<br/>SG alb-sg"]
        subgraph ASG["Groupe Auto Scaling · min 2, max 3"]
            I1[🖥️ Instance 1a]
            I2[🖥️ Instance 1b]
        end
        ALB -->|"80, SG app-sg"| I1
        ALB -->|"80, SG app-sg"| I2
    end
    ALB -.->|"health check /health"| I1
    ALB -.->|"health check /health"| I2
    I1 -->|"journaux de l'application"| CWL[📜 CloudWatch Logs]
    I2 --> CWL
    VPC -->|Flow Logs| CWL
    CT[🔎 CloudTrail] -.->|"qui a changé quoi"| VPC
```

| Fichier | Contenu |
| --- | --- |
| `preparer.sh` | crée tout l'environnement sain (avant le cours) |
| `panne.sh` | lance **deux pannes** sans dire lesquelles : ne le lisez pas |
| `corriger.sh` | dernier recours : remet tout en état |
| `panne3.sh` | panne facultative n° 3 |
| `ids.sh` | retrouve vos identifiants par leur nom |
| `rattrapage.sh` | crée ce qui manque **et** supprime les pannes |
| `supprimer.sh` | nettoyage de fin de lab |
| `user-data.sh`, `trust*.json`, `policy-flowlogs.json`, `reseau.sh` | modèles utilisés par `preparer.sh` |

> 📌 **Important**
>
> L'ALB est **facturé à l'heure** (avec deux instances en route). Faites le **nettoyage** dès la fin du lab.

## 👣 Étapes

### 1️⃣ ⌨️ Préparer l'environnement (avant le cours M7)

> 📌 **Important**
>
> Compter 10 à 15 minutes. Lancez cette étape **avant le module 7**.

À la racine du dépôt :

```bash
source env.sh
cd lab07
bash preparer.sh
```

Le script recrée le VPC du lab 3 s'il manque, puis crée : l'ALB `lab-<prenom>-alb` sur les deux sous-réseaux publics (TCP 80 depuis **votre IP** seulement), les instances (TCP 80 depuis **le security group de l'ALB** seulement), un launch template et un groupe Auto Scaling (2 à 3 instances, deux zones, health checks ELB), TaskBoard du lab 4, les journaux de l'application dans `lab-<prenom>-taskboard`, et les Flow Logs du VPC dans `lab-<prenom>-flowlogs` (rétention 1 jour).

Le *health check* de l'ALB appelle `/health` toutes les 10 secondes. Une cible est déclarée en échec après 2 réponses ratées, saine après 2 réussies.

Contrôle :

```bash
source ids.sh
curl -s -o /dev/null -w "%{http_code}\n" "http://$ALB_DNS/"
```

Résultat attendu : `200`. Ouvrez aussi `http://<ALB_DNS>/` dans le navigateur.

> 💡 **Astuce**
>
> En retard ou bloqué : `bash rattrapage.sh` crée tout ce qui manque et supprime les pannes.

### 2️⃣ ⌨️ Lancer la panne

```bash
bash panne.sh
```

> ⚠️ **Ne lisez pas** `panne.sh` : le but est de retrouver la cause avec les outils d'observation.

Attendez 1 à 2 minutes.

### 3️⃣ ⌨️ Constater

```bash
curl -s -o /dev/null -w "%{http_code}\n" --max-time 30 "http://$ALB_DNS/"
```

Notez le **code HTTP** et le **temps** de la réponse. Ce n'est plus `200`. Pour le temps : ajoutez `-w "%{http_code} en %{time_total}s\n"`.

### 4️⃣ 🖱️ Console : l'état de chaque cible

**EC2 > Target groups > `lab-<prenom>-tg` > Targets**.

Pour chaque cible, lisez **Health status** et **Health status details**. Puis l'onglet **Health checks** : quel chemin est appelé ?

| Raison | Ce que ça dit |
| --- | --- |
| `Target.Timeout` | l'ALB n'obtient aucune réponse : les paquets n'arrivent pas, ou rien ne répond |
| `Target.ResponseCodeMismatch` | l'application répond, mais pas avec le code attendu |
| `Target.FailedHealthChecks` | la connexion est refusée ou échoue |

Ouvrez aussi **EC2 > Auto Scaling groups > `lab-<prenom>-asg` > Activity**.

> 💡 **Astuce**
>
> Le groupe Auto Scaling remplace les instances que l'ALB juge en échec. Les identifiants changent, la panne reste : **remplacer une instance ne corrige pas une erreur de configuration**.

### 5️⃣ 🖱️ Console : les journaux de l'application

**CloudWatch > Logs Insights**. Choisissez le groupe `lab-<prenom>-taskboard`, plage **Last 1 hour** (ou 30 minutes), puis lancez :

```
fields @timestamp, @logStream, @message
| filter @message like /HTTP.* [45][0-9][0-9] /
| sort @timestamp desc
| limit 20
```

Puis cette requête, qui montre les dernières lignes reçues :

```
fields @timestamp, @logStream, @message
| sort @timestamp desc
| limit 20
```

Questions : à quelle heure la dernière ligne `GET /health` est-elle arrivée ? Quelle différence avec l'heure de `panne.sh` ?

> 💡 **Astuce**
>
> Des lignes d'erreur (`404`, `500`) prouvent que la requête **atteint** l'application. Aucune ligne du tout prouve qu'elle n'arrive pas jusque-là.

### 6️⃣ ⌨️ CLI : cibles, puis refus du réseau

```bash
aws elbv2 describe-target-health --target-group-arn "$TG_ARN" \
  --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State,TargetHealth.Reason,TargetHealth.Description]" \
  --output table
```

Les **Flow Logs** enregistrent les paquets acceptés (`ACCEPT`) et refusés (`REJECT`). Cherchez les refus vers le port 80 des 30 dernières minutes :

```bash
aws logs filter-log-events --log-group-name "lab-$PRENOM-flowlogs" \
  --start-time $(( ($(date +%s) - 1800) * 1000 )) \
  --filter-pattern '[v, a, eni, src, dst, sport, dport=80, proto=6, pkts, bytes, ws, we, action=REJECT, st]' \
  --limit 10 --query "events[].message" --output text | tr '\t' '\n'
```

Chaque ligne se lit : `... interface source destination port-source port-destination protocole ... REJECT`. Qui est la source ? Comparez avec les adresses de l'ALB :

```bash
aws ec2 describe-network-interfaces --filters "Name=description,Values=ELB app/lab-$PRENOM-alb/*" \
  --query "NetworkInterfaces[].PrivateIpAddress" --output text
```

Et la destination : à quelle instance appartient-elle ? (`describe-instances` avec `--filters "Name=private-ip-address,Values=<adresse>"`.)

> 📌 **Important**
>
> Les Flow Logs arrivent avec un retard de quelques minutes. Aucune ligne `REJECT` ? Patientez 2 minutes et relancez.

### 7️⃣ ⌨️ CLI ou 🖱️ Console : qui a changé quoi ? (CloudTrail)

CloudTrail enregistre les appels d'API de gestion. Cherchez les changements récents :

```bash
aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=RevokeSecurityGroupIngress \
  --max-results 5 --query "Events[].[EventTime,EventName,Username]" --output table

aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=ModifyTargetGroup \
  --max-results 5 --query "Events[].[EventTime,EventName,Username]" --output table
```

Pour lire le détail du dernier événement (quel groupe, quelle valeur) :

```bash
aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=ModifyTargetGroup \
  --max-results 1 --query "Events[0].CloudTrailEvent" --output text \
  | python -c "import sys,json; print(json.dumps(json.load(sys.stdin)['requestParameters'], indent=2))"
```

Même chose pour `RevokeSecurityGroupIngress`. En console : **CloudTrail > Event history**, filtre **Event name**.

> 📌 **Important**
>
> Les événements apparaissent avec un retard de quelques minutes. Rien ? Patientez, relancez, et vérifiez la région `us-east-1`.

### 8️⃣ ⌨️ CLI : corriger, puis vérifier

Corrigez ce que vos preuves désignent. Après chaque correction :

```bash
aws elbv2 describe-target-health --target-group-arn "$TG_ARN" \
  --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State,TargetHealth.Reason]" --output table
```

> 💡 **Astuce**
>
> Il y a **deux** pannes. Après la première correction, la raison affichée pour les cibles change : relisez-la.

<details>
<summary>🔎 Indice 1 : où chercher</summary>

Deux couches sont en cause : le **réseau** (qui a le droit d'appeler qui) et la **configuration de l'ALB**. Chaque preuve (raison de la cible, journaux, `REJECT`, CloudTrail) pointe vers l'une des deux.

</details>

<details>
<summary>🔎 Indice 2 : la nature de chaque panne</summary>

- Une raison `Target.Timeout` et des `REJECT` du sous-réseau de l'ALB vers l'instance : une **règle entrante** manque sur le security group des instances.
- Une fois ce point réglé, une raison `Target.ResponseCodeMismatch` et des lignes `404` dans les journaux : l'ALB appelle un **chemin** qui n'existe pas dans l'application (elle expose `/health`).

</details>

<details>
<summary>🔎 Indice 3 : les commandes</summary>

```bash
aws ec2 authorize-security-group-ingress --group-id "$SG_APP" --protocol tcp --port 80 --source-group "$SG_ALB"
aws elbv2 modify-target-group --target-group-arn "$TG_ARN" --health-check-path /health
```

</details>

**Dernier recours** : `bash corriger.sh` remet tout en état (sans rien vous apprendre : essayez d'abord les indices).

## 🔍 Vérification

```bash
curl -s -o /dev/null -w "%{http_code}\n" "http://$ALB_DNS/"
aws elbv2 describe-target-health --target-group-arn "$TG_ARN" \
  --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State]" --output text
```

Attendez `200` et deux cibles `healthy`.

> 📌 **Important**
>
> Si **toutes** les cibles sont en échec, l'ALB envoie quand même les requêtes à toutes les cibles : une page qui répond ne prouve donc pas que les cibles sont saines. Contrôlez toujours leur état.

> ✅ **Réussi si :** la cause est expliquée avec une preuve (raison de la cible, ligne de journal, `REJECT` ou événement CloudTrail) et la page répond.

## 🚀 Pour aller plus loin (facultatif, ~20 min)

Sans nouveau droit ni ressource facturée à l'heure. Vous pratiquez ici l'**alerte** et le diagnostic **par les journaux** d'une panne que l'ALB masque.

### A. 🖱️ Créer l'alarme et la notification e-mail

1. **SNS > Topics > Create topic** : type *Standard*, nom `lab-<prenom>-alerts`. Puis **Create subscription** : protocole *Email*, votre adresse. **Confirmez** le message reçu (sinon rien n'arrive).
2. **CloudWatch > Alarms > Create alarm > Select metric > ApplicationELB > Per AppELB, per TG Metrics** : métrique `UnHealthyHostCount` du target group `lab-<prenom>-tg`.
3. Statistique **Maximum**, période **1 minute**, condition **Greater/Equal** à `1`, **1 point sur 1**.
4. Notification : l'état *In alarm* envoie vers le sujet `lab-<prenom>-alerts`.
5. Nom de l'alarme : `lab-<prenom>-unhealthy`.

Vérifiez qu'elle est en `OK` (ou `INSUFFICIENT_DATA` au début) :

```bash
aws cloudwatch describe-alarms --alarm-names "lab-$PRENOM-unhealthy" --query "MetricAlarms[0].StateValue" --output text
```

### B. ⌨️ Désactiver temporairement le remplacement des instances

Sans cela, le groupe Auto Scaling remplace l'instance en échec et la panne disparaît.

```bash
source ids.sh
aws autoscaling suspend-processes --auto-scaling-group-name "$ASG_NOM" --scaling-processes ReplaceUnhealthy
```

### C. ⌨️ Lancer la troisième panne

```bash
bash panne3.sh
```

`panne3.sh` arrête l'application sur **une** instance avec Run Command, sans dire laquelle. Attendez 2 minutes puis testez la page :

```bash
curl -s -o /dev/null -w "%{http_code}\n" "http://$ALB_DNS/"
```

La page répond toujours : l'ALB n'envoie plus rien à l'instance en échec. Une panne que personne ne voit, sauf l'alarme.

### D. 🖱️ Diagnostiquer avec les journaux

1. **EC2 > Target groups** : quelle cible est en échec, avec quelle raison ?
2. **CloudWatch > Logs Insights**, groupe `lab-<prenom>-taskboard`, plage 30 minutes :

```
fields @timestamp, @logStream, @message
| sort @timestamp desc
| dedup @logStream
```

Une ligne par instance (flux = identifiant de l'instance) : la dernière ligne de chaque flux. Laquelle s'est arrêtée alors que l'autre continue ? Faites le lien avec la cible en échec relevée au point 1.

3. Confirmez avec Run Command (⌨️), sur cette instance :

```bash
aws ssm send-command --document-name AWS-RunShellScript --instance-ids <instance> \
  --parameters '{"commands":["systemctl is-active taskboard; journalctl -u taskboard -n 5 --no-pager"]}' \
  --query Command.CommandId --output text
aws ssm get-command-invocation --command-id <CommandId> --instance-id <instance> \
  --query StandardOutputContent --output text
```

### E. 🖱️ Voir l'alarme passer à ALARM

**CloudWatch > Alarms** : l'état passe à `In alarm` après 2 à 3 minutes, et l'e-mail arrive. Lisez l'onglet **History**.

### F. ⌨️ Réparer et rétablir le remplacement

```bash
aws ssm send-command --document-name AWS-RunShellScript --instance-ids <instance> \
  --parameters '{"commands":["systemctl start taskboard"]}' >/dev/null
aws autoscaling resume-processes --auto-scaling-group-name "$ASG_NOM" --scaling-processes ReplaceUnhealthy
```

> 📌 **Important**
>
> Ne terminez pas le lab avant d'avoir exécuté `resume-processes` : sinon le groupe ne remplace plus rien.

> ✅ **Réussi si :** la panne 3 est diagnostiquée avec les logs, et l'alarme est passée à `ALARM`.

## 🧹 Nettoyage

```bash
bash supprimer.sh
```

Le script supprime : le groupe Auto Scaling et ses instances, l'ALB, le target group, le launch template, les Flow Logs, les rôles, les groupes de journaux, les security groups, l'alarme et le sujet SNS. Il demande confirmation. Comptez 5 à 10 minutes.

> 📌 **Important**
>
> **Le VPC est conservé** pour la suite. Faites ce nettoyage **dès la fin** : l'ALB est facturé à l'heure.

## 🆘 Si ça bloque

**`preparer.sh` attend les cibles trop longtemps** : lisez la raison, puis la console d'une instance.

```bash
source ids.sh
aws elbv2 describe-target-health --target-group-arn "$TG_ARN" --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State,TargetHealth.Reason]" --output table
aws ec2 get-console-output --instance-id "<instance>" --latest --query Output --output text
```

**Autres cas**

- `curl` expire sur l'ALB : votre IP a changé. Relancez `bash preparer.sh` : la nouvelle IP est ajoutée au security group de l'ALB.
- Les identifiants d'instance changent pendant le lab : normal, le groupe Auto Scaling remplace les instances en échec.
- Logs Insights ne montre rien : attendez 2 minutes après le lancement des instances. L'agent est-il démarré ? `aws ssm start-session --target <instance>` puis `systemctl status amazon-cloudwatch-agent`.
- Flow Logs vides : première livraison jusqu'à quelques minutes après la création. État : `aws ec2 describe-flow-logs --query "FlowLogs[0].DeliverLogsStatus"`.
- CloudTrail vide : les événements arrivent avec quelques minutes de retard.
- `panne3.sh` refuse de démarrer : lancez d'abord l'étape B (suspendre `ReplaceUnhealthy`).
- `Invalid IAM Instance Profile name` : attendez 15 secondes, relancez `bash preparer.sh`.
- `supprimer.sh` réessaie longtemps sur un security group : l'ALB libère ses interfaces réseau avec retard, patientez.
- `'charmap' codec can't encode` : `export AWS_CLI_OUTPUT_ENCODING=UTF-8`.

---

[⬅️ Lab 6](../lab06/README.md) · [🏠 Accueil](../README.md) · [Lab 8 ➡️](../lab08/README.md)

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
| `panne.sh` | lance **une panne** sans dire laquelle : ne le lisez pas |
| `corriger.sh` | dernier recours : remet tout en état |
| `panne2.sh` | seconde panne, facultative |
| `ids.sh` | retrouve vos identifiants par leur nom |
| `rattrapage.sh` | crée ce qui manque **et** supprime les pannes |
| `supprimer.sh` | nettoyage de fin de lab |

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

Le script recrée le VPC du lab 3 s'il manque, puis crée :

- **ALB** `lab-<prenom>-alb` :
  - sur les deux sous-réseaux publics ;
  - TCP 80 depuis **votre IP** seulement.
- **Instances** :
  - TCP 80 depuis **le security group de l'ALB** seulement ;
  - application : TaskBoard du lab 4.
- **Auto Scaling** :
  - un launch template et un groupe de 2 à 3 instances ;
  - deux zones ;
  - health checks ELB.
- **Journaux** (rétention 1 jour) :
  - application : `lab-<prenom>-taskboard` ;
  - Flow Logs du VPC : `lab-<prenom>-flowlogs`.

Le *health check* de l'ALB :

- appelle `/health` toutes les 10 secondes ;
- déclare une cible **en échec** après 2 réponses ratées ;
- déclare une cible **saine** après 2 réponses réussies.

Contrôle :

```bash
source ids.sh
curl -s -o /dev/null -w "%{http_code}\n" "http://$ALB_DNS/"
```

Résultat attendu : `200`. Ouvrez aussi `http://<ALB_DNS>/` dans le navigateur.

> 📌 **Important**
>
> Une tâche ajoutée peut disparaître puis réapparaître au rafraîchissement : **ce n'est pas une panne**. Chaque instance garde ses tâches dans son propre fichier, et l'ALB répartit les requêtes entre les deux. Pour les partager, il faudrait une base commune (comme au [lab 6](../lab06/README.md)).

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
curl -s -o /dev/null -w "%{http_code} en %{time_total}s\n" --max-time 30 "http://$ALB_DNS/"
```

Notez le **code HTTP** et le **temps** de réponse. Ce n'est plus `200`.

### 4️⃣ 🖱️ Console : l'état de chaque cible

**EC2 > Target groups > `lab-<prenom>-tg` > Targets**.

Pour chaque cible, lisez **Health status** et **Health status details**. Puis l'onglet **Health checks** : quel chemin et quel port sont appelés ?

| Raison | Ce que ça dit |
| --- | --- |
| `Target.Timeout` | l'ALB n'obtient aucune réponse : les paquets n'arrivent pas, ou rien ne répond |
| `Target.ResponseCodeMismatch` | l'application répond, mais pas avec le code attendu |
| `Target.FailedHealthChecks` | la connexion est refusée ou échoue |

Ouvrez aussi **EC2 > Auto Scaling groups > `lab-<prenom>-asg` > Activity**.

> 💡 **Astuce**
>
> Le groupe Auto Scaling remplace les instances que l'ALB juge en échec. Les identifiants changent, la panne reste : **remplacer une instance ne corrige pas une erreur de configuration**.

> 🧾 **Preuve** : `Target.Timeout` **montre** que l'ALB n'obtient aucune réponse des instances. La cause peut être le réseau ou l'application.

### 5️⃣ 🖱️ Console : les journaux de l'application

**CloudWatch > Logs Insights**, groupe `lab-<prenom>-taskboard`, plage **30 minutes** :

```
fields @timestamp, @logStream, @message
| sort @timestamp desc
| limit 20
```

Questions : à quelle heure la dernière ligne `GET /health` est-elle arrivée ? Quelle différence avec l'heure de `panne.sh` ?

> 💡 **Astuce**
>
> Aucune nouvelle ligne : les requêtes n'arrivent plus jusqu'à l'application.

> 🧾 **Preuve** : plus aucun `GET /health` après la panne **montre** que les requêtes n'arrivent pas jusqu'à l'application.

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
  --filter-pattern '[v, a, eni, src=10.*, dst, sport, dport=80, proto=6, pkts, bytes, ws, we, action=REJECT, st]' \
  --query "events[].message" --output text | tr '\t' '\n' \
  | awk '{print $4, "->", $5, $13}' | sort | uniq -c
```

Résultat : `nombre  source -> destination REJECT` (`src=10.*` écarte le trafic venu d'Internet).

Qui est la source ? Comparez avec les adresses de l'ALB :

```bash
aws ec2 describe-network-interfaces --filters "Name=description,Values=ELB app/lab-$PRENOM-alb/*" \
  --query "NetworkInterfaces[].PrivateIpAddress" --output text
```

La destination est l'adresse privée d'une instance.

> 📌 **Important**
>
> Les Flow Logs arrivent avec un retard de quelques minutes. Aucune ligne `REJECT` ? Patientez 2 minutes et relancez.

> 🧾 **Preuve** : des `REJECT` de l'ALB vers les instances, port 80, **montrent** qu'un filtre réseau bloque. Un security group ne contient que des autorisations : il manque sans doute une règle (autre cause possible : une NACL).

### 7️⃣ ⌨️ CLI ou 🖱️ Console : qui a changé quoi ? (CloudTrail)

CloudTrail enregistre les appels d'API de gestion. Qui a retiré une règle de security group, et laquelle ?

```bash
aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=RevokeSecurityGroupIngress \
  --max-results 1 --query "Events[0].CloudTrailEvent" --output text \
  | python -c "import sys,json; e=json.load(sys.stdin); print(e['eventTime'], e['userIdentity']['arn']); print(json.dumps(e['requestParameters'], indent=2))"
```

En console : **CloudTrail > Event history**, filtre **Event name** = `RevokeSecurityGroupIngress`.

> 📌 **Important**
>
> Les événements arrivent avec quelques minutes de retard. Rien ? Patientez, puis relancez.

> 🧾 **Preuve** : l'événement `RevokeSecurityGroupIngress` **montre** qu'une règle a été retirée, quand et par qui. Vérifiez que `groupId` est bien `$SG_APP`.

### 8️⃣ ⌨️ CLI : corriger, puis vérifier

Corrigez ce que vos preuves désignent, puis contrôlez les cibles (comptez une minute) :

```bash
aws elbv2 describe-target-health --target-group-arn "$TG_ARN" \
  --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State,TargetHealth.Reason]" --output table
```

<details>
<summary>🔎 Indice 1 : où chercher</summary>

La cause est dans le **réseau** : qui a le droit d'appeler les instances ?

</details>

<details>
<summary>🔎 Indice 2 : la commande</summary>

Il manque la règle entrante « TCP 80 depuis le security group de l'ALB » :

```bash
aws ec2 authorize-security-group-ingress --group-id "$SG_APP" --protocol tcp --port 80 --source-group "$SG_ALB"
```

</details>

**Dernier recours** : `bash corriger.sh` remet tout en état (sans rien vous apprendre : essayez d'abord les indices).

## 🔍 Vérification

```bash
curl -s -o /dev/null -w "%{http_code}\n" "http://$ALB_DNS/"
```

Attendu : `200`, et les deux cibles `healthy` (commande de l'étape 8).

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

### C. ⌨️ Lancer la seconde panne

```bash
bash panne2.sh
```

`panne2.sh` arrête l'application sur **une** instance avec Run Command, sans dire laquelle. Attendez 2 minutes puis testez la page :

```bash
curl -s -o /dev/null -w "%{http_code}\n" "http://$ALB_DNS/"
```

La page répond toujours : l'ALB n'envoie plus rien à l'instance en échec. Une panne que personne ne voit, sauf l'alarme.

### D. 🖱️ Diagnostiquer et voir l'alarme

1. **EC2 > Target groups** : quelle cible est en échec, avec quelle raison ?
2. **CloudWatch > Logs Insights**, groupe `lab-<prenom>-taskboard`, plage **10 minutes** :

```
fields @timestamp, @logStream, @message
| sort @timestamp desc
| dedup @logStream
```

   Une ligne par instance : la dernière reçue. Laquelle s'est arrêtée alors que l'autre continue ?

3. **CloudWatch > Alarms** : après 2 à 3 minutes, l'état est `In alarm` et l'e-mail arrive.

### E. ⌨️ Réparer

```bash
bash corriger.sh
```

Le script redémarre l'application et rétablit le remplacement des instances.

> 📌 **Important**
>
> Lancez `corriger.sh` avant de terminer : sinon le groupe Auto Scaling ne remplace plus rien.

> ✅ **Réussi si :** la seconde panne est diagnostiquée avec les logs, et l'alarme est passée à `ALARM`.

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

- `curl` expire sur l'ALB depuis le début : votre IP a peut-être changé. Ajoutez la nouvelle :
  `source ids.sh`, puis `aws ec2 authorize-security-group-ingress --group-id "$SG_ALB" --protocol tcp --port 80 --cidr "$MON_IP/32"`
- Les identifiants d'instance changent pendant le lab : normal, le groupe Auto Scaling remplace les instances en échec.
- Logs Insights ne montre rien : attendez 2 minutes après le lancement des instances. L'agent est-il démarré ? `aws ssm start-session --target <instance>` puis `systemctl status amazon-cloudwatch-agent`.
- Flow Logs vides : première livraison jusqu'à quelques minutes après la création. État : `aws ec2 describe-flow-logs --query "FlowLogs[0].DeliverLogsStatus"`.
- CloudTrail vide : les événements arrivent avec quelques minutes de retard.
- `panne2.sh` refuse de démarrer : lancez d'abord l'étape B (suspendre `ReplaceUnhealthy`).
- `Invalid IAM Instance Profile name` : attendez 15 secondes, relancez `bash preparer.sh`.
- `supprimer.sh` réessaie longtemps sur un security group : l'ALB libère ses interfaces réseau avec retard, patientez.
- `'charmap' codec can't encode` : `export AWS_CLI_OUTPUT_ENCODING=UTF-8`.

---

[⬅️ Lab 6](../lab06/README.md) · [🏠 Accueil](../README.md) · [Lab 8 ➡️](../lab08/README.md)

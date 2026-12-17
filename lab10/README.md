# ⚡ Lab 10 · TaskBoard sans serveur

[⬅️ Lab 9](../lab09/README.md) · [🏠 Accueil](../README.md) · [Lab 11 ➡️](../lab11/README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 45 min (+ 20 min facultatives) | Faire tourner TaskBoard sans serveur, puis trouver la cause d'une panne dans les journaux |

🖱️ = console, pour **observer** · ⌨️ = CLI, pour **créer, modifier, vérifier**.

```mermaid
flowchart LR
    C[💻 curl] -->|HTTPS| API[🚪 API Gateway]
    API --> L[⚡ Lambda]
    L -->|lire, écrire| S3[(🪣 S3 · tasks.json)]
    L -.-> CW[📜 CloudWatch Logs]
```

| Brique | En une phrase |
| --- | --- |
| **API Gateway** | reçoit les requêtes web et les transmet à la fonction |
| **Lambda** | exécute votre code seulement quand une requête arrive |
| **S3** | garde les tâches, car la fonction ne garde rien |
| **Rôle** | dit ce que la fonction a le droit de faire |

**Le trajet d'une requête :** vous envoyez `POST /tasks`, API Gateway la transforme en **événement** (un texte JSON), Lambda exécute le code, le code lit puis réécrit `tasks.json` dans S3, et la réponse revient par le même chemin.

**Sans serveur** : vous n'installez et ne gérez aucune machine. Vous fournissez le code, AWS l'exécute.

> 💰 **Aucune ressource facturée à l'heure.** Faites quand même le **nettoyage** : l'API est publique, sans mot de passe.

## 🏁 Point de départ

À la racine du dépôt :

```bash
source env.sh
cd lab10
source ids.sh
```

Les commandes se copient **telles quelles**. Dans un nouveau terminal, refaites ces trois lignes.

## 👣 Étapes

### 1️⃣ ⌨️ CLI : créer le bucket et le rôle

Un bucket **privé** (il l'est par défaut), avec une liste de tâches vide :

```bash
aws s3api create-bucket --bucket "$BUCKET_TASKS"
echo '[]' | aws s3 cp - "s3://$BUCKET_TASKS/tasks.json"
```

`[]` est une liste vide. `aws s3 cp -` envoie dans S3 ce qui arrive par le `|`, sans créer de fichier sur votre poste.

Puis le rôle. Lisez [role.sh](role.sh) avant de le lancer :

```bash
bash role.sh
```

Une fonction n'a **aucun droit** par défaut. Le script crée son rôle, en deux questions :

| Question | Réponse | Où |
| --- | --- | --- |
| **Qui** peut prendre le rôle ? (*trust policy*) | le service Lambda | `trust.json` |
| **Que** peut-il faire ? (*permissions*) | écrire des journaux, lire et écrire `tasks.json`, rien d'autre | `role.sh` |

Attendez 10 secondes : IAM met un peu de temps à propager un nouveau rôle.

### 2️⃣ ⌨️ CLI : créer la fonction

Lisez [app/lambda_function.py](app/lambda_function.py), en commençant par `handler` : c'est la fonction appelée à chaque requête.

Lambda reçoit le code dans un fichier **zip** : la première commande le crée, la seconde crée la fonction.

```bash
(cd app && python -m zipfile -c ../fonction.zip lambda_function.py)

aws lambda create-function --function-name "$FONCTION" \
  --runtime python3.13 --handler lambda_function.handler \
  --role "$ROLE_LAMBDA_ARN" --zip-file fileb://fonction.zip \
  --timeout 10 --memory-size 256 \
  --environment "Variables={BUCKET=$BUCKET_TASKS}"
```

| Option | Sens |
| --- | --- |
| `--handler lambda_function.handler` | fichier `lambda_function.py`, fonction `handler` |
| `--timeout 10 --memory-size 256` | 10 secondes et 256 Mo au maximum |
| `--environment` | le code lit le nom du bucket dans `BUCKET` |

### 3️⃣ 🖱️ Console : découvrir la fonction

**Lambda > Functions > `lab-<prenom>-taskboard`** :

| Onglet | Ce qu'on y voit |
| --- | --- |
| **Code** | votre code |
| **Test** | envoyer un événement à la main |
| **Monitor** | les métriques et les journaux |
| **Configuration** | mémoire, timeout, variables, rôle |

### 4️⃣ ⌨️ CLI + 🖱️ Console : appeler la fonction sans API

Un **événement** est le JSON que la fonction reçoit. [test-get.json](test-get.json) imite un `GET /tasks` :

```bash
aws lambda invoke --function-name "$FONCTION" \
  --cli-binary-format raw-in-base64-out --payload file://test-get.json recu.json
cat recu.json
```

Attendu : `"statusCode": 200` et une liste vide.

`recu.json` contient ce que la fonction **renvoie** : un code HTTP (`statusCode`), des en-têtes et le corps (`body`). La ligne `StatusCode` affichée par la commande dit seulement que l'appel à Lambda a réussi.

🖱️ Onglet **Test** : collez le contenu de `test-get.json`, puis **Test**.

### 5️⃣ ⌨️ CLI : ouvrir l'API

La fonction marche, mais personne ne peut l'appeler par le web. Cinq commandes, dans l'ordre.

```mermaid
flowchart LR
    R["route<br/>POST /tasks"] --> I["intégration<br/>appelle la fonction"] --> F["fonction Lambda"]
```

Les lignes `VARIABLE=$(...)` gardent un identifiant renvoyé par AWS pour la commande suivante : lancez-les dans le **même terminal**.

**a.** Créer l'API, encore vide :

```bash
API_ID=$(aws apigatewayv2 create-api --name "$API_NOM" --protocol-type HTTP \
  --query ApiId --output text | tr -d '\r')
```

**b.** L'intégration : « pour répondre, appelle cette fonction » (`$FONCTION_ARN`, son identifiant complet, vient de `ids.sh`) :

```bash
INTEG=$(aws apigatewayv2 create-integration --api-id "$API_ID" --integration-type AWS_PROXY \
  --integration-uri "$FONCTION_ARN" --payload-format-version 2.0 \
  --query IntegrationId --output text | tr -d '\r')
```

**c.** Les routes : les deux requêtes acceptées :

```bash
aws apigatewayv2 create-route --api-id "$API_ID" --route-key "GET /tasks" --target "integrations/$INTEG"
aws apigatewayv2 create-route --api-id "$API_ID" --route-key "POST /tasks" --target "integrations/$INTEG"
```

**d.** Le stage : publier l'API, et republier à chaque changement :

```bash
aws apigatewayv2 create-stage --api-id "$API_ID" --stage-name '$default' --auto-deploy
```

**e.** La permission : autoriser **cette** API à appeler la fonction :

```bash
aws lambda add-permission --function-name "$FONCTION" --statement-id apigateway \
  --action lambda:InvokeFunction --principal apigateway.amazonaws.com \
  --source-arn "arn:aws:execute-api:$AWS_REGION:$ACCOUNT:$API_ID/*/*"
```

Il y a donc **deux droits différents** : le **rôle** dit ce que la fonction peut faire ; cette **permission** dit qui peut appeler la fonction. `/*/*` : tous les stages et toutes les routes de cette API seulement.

### 6️⃣ ⌨️ CLI + 🖱️ Console : tester

```bash
source ids.sh
curl -i -X POST "$API_URL/tasks" -H "Content-Type: application/json" -d '{"title":"Tester le lab 10"}'
curl "$API_URL/tasks"
```

Attendu : `201`, puis votre tâche.

`-X POST` envoie une donnée, `-d` en donne le contenu, `-i` affiche le code HTTP. Codes à connaître : `200` réussi, `201` créé, `500` erreur dans la fonction.

🖱️ Regardez :

- **API Gateway > `lab-<prenom>-api`** : **Routes**, **Integrations**, **Stages**, **Invoke URL** ;
- **S3 > votre bucket > `tasks.json` > Open**.

### 7️⃣ ⌨️ CLI + 🖱️ Console : panne et diagnostic

```bash
bash casse.sh
```

> ⚠️ **Ne lisez pas** `casse.sh` avant d'avoir trouvé la cause.

Attendez 30 secondes, puis :

```bash
curl -i -X POST "$API_URL/tasks" -H "Content-Type: application/json" -d '{"title":"Pendant la panne"}'
```

Attendu : `500`. La réponse ne dit pas pourquoi : cherchez dans les journaux.

C'est voulu : on ne montre pas les détails d'une erreur au client. Le code les écrit dans les journaux.

🖱️ **CloudWatch > Logs Insights**, groupe `/aws/lambda/lab-<prenom>-taskboard`, plage **30 minutes** :

```
fields @timestamp, @message
| filter @message like /AccessDenied|ERROR/
| sort @timestamp desc
| limit 20
```

Dépliez la ligne trouvée et cherchez : **quelle action** est refusée (`s3:...`) et **sur quelle ressource** ? Regardez ensuite **IAM > Roles > `lab-<prenom>-lambda-role` > Permissions** : que manque-t-il ?

<details>
<summary>🔎 Indice</summary>

Le rôle doit avoir deux politiques : `AWSLambdaBasicExecutionRole` (journaux) et `s3-tasks` (accès à `tasks.json`). Comptez-les.

</details>

Puis réparez :

```bash
bash repare.sh
```

Attendez 30 secondes et refaites un POST : `201`.

### 8️⃣ 🖱️ Console : lire une ligne REPORT

Lambda écrit une ligne `REPORT` à la fin de chaque appel. Dans **Logs Insights**, même groupe :

```
filter @type = "REPORT"
| fields @timestamp, @duration, @initDuration, @maxMemoryUsed / 1000000 as memoireMo
| sort @timestamp asc
```

| Colonne | Sens |
| --- | --- |
| `@duration` | temps d'exécution (ms) |
| `memoireMo` | mémoire utilisée, sur 256 Mo |
| `@initDuration` | temps de préparation : **démarrage à froid** |

**Démarrage à froid** : quand aucune copie de la fonction n'est prête, Lambda doit en préparer une avant d'exécuter le code. Ensuite la copie est réutilisée un moment.

Quels appels ont un `@initDuration` ? Pourquoi pas tous ?

> ✅ **Réussi si :** `POST /tasks` ajoute une tâche, `GET /tasks` la renvoie, et la panne du rôle a été trouvée dans les journaux puis corrigée.

## 🚀 Pour aller plus loin (facultatif, ~20 min)

Ici, on envoie des messages sans appeler directement celui qui les traite.

```mermaid
flowchart LR
    P[⌨️ publish] --> T[📣 topic SNS] --> Q[📥 file SQS]
    Q -->|lu 2 fois sans être supprimé| D[⚰️ DLQ]
```

| Brique | En une phrase |
| --- | --- |
| **topic SNS** | diffuse chaque message à ses abonnés |
| **file SQS** | garde le message jusqu'à ce qu'il soit traité et supprimé |
| **DLQ** | file de côté pour les messages jamais traités |

### A. ⌨️ CLI : tout créer

```bash
bash bonus.sh
source ids.sh
```

Le script crée les deux files et le topic, puis les relie : chaque message publié sur le topic est copié dans la file (**abonnement**).

### B. ⌨️ CLI : publier, lire, supprimer

**1.** Publier un message sur le topic :

```bash
aws sns publish --topic-arn "$TOPIC_ARN" --message "Bonjour la file"
```

**2.** Le lire dans la file, et garder son « reçu » (`ReceiptHandle`) :

```bash
RECU=$(aws sqs receive-message --queue-url "$FILE_URL" --wait-time-seconds 10 \
  --query "Messages[0].ReceiptHandle" --output text | tr -d '\r')
```

**3.** Le supprimer, comme après un traitement réussi :

```bash
aws sqs delete-message --queue-url "$FILE_URL" --receipt-handle "$RECU"
```

### C. ⌨️ CLI : un message jamais supprimé

Publiez un nouveau message :

```bash
aws sns publish --topic-arn "$TOPIC_ARN" --message "Jamais supprime"
```

Lancez cette lecture **3 fois**, en attendant **15 secondes** entre deux :

```bash
aws sqs receive-message --queue-url "$FILE_URL" --wait-time-seconds 3 --query "Messages[].Body"
```

| Lecture | Résultat |
| --- | --- |
| 1 et 2 | le message revient : lu, il est seulement **caché** 10 secondes |
| 3 | rien : après 2 essais, la file l'a déplacé dans la **DLQ** |

Vérifiez :

```bash
aws sqs receive-message --queue-url "$DLQ_URL" --wait-time-seconds 10 --query "Messages[].Body"
```

### D. 🖱️ Console : observer

**SQS > Queues** : regardez **Messages available** pour les deux files. Sur `lab-<prenom>-queue`, onglet **Dead-letter queue** : la DLQ est reliée.

> ✅ **Réussi si :** un message publié sur le topic est lu dans la file, et un message non supprimé arrive dans la DLQ.

## 🧹 Nettoyage

```bash
bash supprimer.sh
```

Il supprime tout (bonus compris) et peut être relancé sans erreur.

## 🆘 Si ça bloque

- **En retard** : `bash rattrapage.sh` fait les étapes 1 à 5.
- `BucketAlreadyExists` : le nom est pris. `export BUCKET_TASKS="lab-$PRENOM-tasks-$ACCOUNT"`, puis `source ids.sh`, et reprenez à l'étape 1.
- `The role defined for the function cannot be assumed by Lambda` : attendez 10 secondes et relancez.
- `ResourceConflictException` ou `ConflictException` : c'est déjà créé, passez à la suite.
- `500` dès l'étape 4 ou 6 : lisez les journaux (requête de l'étape 7). Si c'est `AccessDenied`, relancez `bash role.sh` et vérifiez que `tasks.json` existe (étape 1).
- `{"message":"Internal Server Error"}` sans journal : refaites l'étape 5e.
- `{"message":"Not Found"}` : refaites l'étape 5c.
- Logs Insights vide : attendez 1 minute.
- Bonus, aucun message reçu : relancez `bash bonus.sh`, puis publiez à nouveau. `QueueDeletedRecently` : attendez 60 secondes.

---

[⬅️ Lab 9](../lab09/README.md) · [🏠 Accueil](../README.md) · [Lab 11 ➡️](../lab11/README.md)

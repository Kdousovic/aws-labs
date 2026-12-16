# ⚡ Lab 10 · TaskBoard sans serveur

[⬅️ Lab 9](../lab09/README.md) · [🏠 Accueil](../README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 60 min (+ 20 min facultatives) | Exposer TaskBoard avec API Gateway, Lambda et S3, puis diagnostiquer une panne dans les journaux |

🖱️ = console, pour **observer** · ⌨️ = CLI, pour **créer, modifier, vérifier**. L'outil est indiqué dans chaque titre d'étape.

```mermaid
flowchart LR
    C[💻 curl] -->|HTTPS| API[🚪 API Gateway<br/>lab-prenom-api]
    API --> L[⚡ Lambda<br/>lab-prenom-taskboard]
    L -->|lire, écrire| S3[(🪣 lab-prenom-tasks<br/>tasks.json)]
    L --> CW[📜 CloudWatch Logs]
    R[🎭 rôle d'exécution] -.->|droits| L
```

> 💰 **Aucune ressource facturée à l'heure** : dans ce lab, vous payez à l'usage. Faites quand même le **nettoyage** : l'API est publique, sans authentification.

| Fichier | Contenu |
| --- | --- |
| `app/lambda_function.py` | le code de la fonction |
| `test-get.json` | un événement de test |
| `trust.json`, `role.sh` | le rôle d'exécution |
| `casse.sh`, `repare.sh` | la panne de l'étape 7 |
| `bonus.sh` | files SQS et topic SNS |
| `ids.sh`, `rattrapage.sh`, `supprimer.sh` | identifiants, rattrapage, nettoyage |

## ✍️ Comment lire les commandes

Les commandes des étapes 1 à 5 sont données **dans les grandes lignes** : remplacez chaque `<...>`. Les variables (`$FONCTION`, `$BUCKET_TASKS`...) viennent de `ids.sh`. Pour l'aide d'une commande : `aws lambda create-function help`.

## 🏁 Point de départ

À la racine du dépôt :

```bash
source env.sh
cd lab10
source ids.sh
```

`env.sh` définit `MSYS_NO_PATHCONV=1` : sans lui, Git Bash transforme `GET /tasks` en chemin Windows.

## 👣 Étapes

### 1️⃣ ⌨️ CLI : préparer le bucket et le rôle

1. Créez le bucket **privé** :

```bash
aws s3api create-bucket --bucket <votre bucket de tâches>
aws s3api get-public-access-block --bucket <votre bucket de tâches>
```

Attendu : les quatre protections à `true`.

2. Déposez une liste vide dans l'objet `tasks.json` :

```bash
echo '[]' | aws s3 cp - "s3://<bucket>/tasks.json"
```

3. Lisez [role.sh](role.sh) et [trust.json](trust.json), puis :

```bash
bash role.sh
```

**Qui** peut prendre le rôle ? **Que** peut-il faire, et sur quel objet ? Attendez 10 secondes (propagation IAM).

### 2️⃣ 🖱️ Console : découvrir Lambda

Ouvrez **Lambda > Functions** (région `us-east-1`). Après l'étape 3, ouvrez votre fonction et parcourez ses onglets :

| Onglet | Ce qu'on y voit |
| --- | --- |
| **Code** | le code et le handler (*Runtime settings*) |
| **Test** | envoyer un événement à la main |
| **Monitor** | les métriques et le lien vers les journaux |
| **Configuration** | mémoire, timeout, variables d'environnement, rôle, triggers, VPC |

### 3️⃣ ⌨️ CLI : créer la fonction

Lisez [app/lambda_function.py](app/lambda_function.py) : quelles routes ? que se passe-t-il en cas d'erreur ?

Zippez le code (le fichier doit être **à la racine** du zip) :

```bash
(cd app && python -m zipfile -c ../fonction.zip lambda_function.py)
```

Créez la fonction :

```bash
aws lambda create-function --function-name "$FONCTION" \
  --runtime <runtime> --handler <fichier.fonction> \
  --role "$ROLE_LAMBDA_ARN" --zip-file fileb://fonction.zip \
  --timeout <secondes> --memory-size <Mo> \
  --environment "Variables={<NOM>=<valeur>}"
```

| Réglage | Valeur |
| --- | --- |
| runtime | Python 3.13 |
| handler | la fonction `handler` du fichier `lambda_function.py` |
| timeout / mémoire | 10 s / 256 Mo |
| variable d'environnement | `BUCKET`, le nom de votre bucket de tâches |
| VPC | **aucun** |

Retournez ensuite à l'étape 2 (🖱️).

### 4️⃣ ⌨️ CLI + 🖱️ Console : invoquer la fonction directement

```bash
aws lambda invoke --function-name "$FONCTION" \
  --cli-binary-format raw-in-base64-out --payload file://<événement de test> recu.json
cat recu.json
```

Attendu : `"statusCode": 200` et une liste vide.

🖱️ **Console** : onglet **Test**, créez un événement, collez le contenu de [test-get.json](test-get.json), puis **Test**. Lisez la réponse et les journaux affichés.

### 5️⃣ ⌨️ CLI : ouvrir l'API

| Commande `aws ...` | Ce qu'elle fait |
| --- | --- |
| `apigatewayv2 create-api` | crée l'API HTTP, encore vide |
| `apigatewayv2 create-integration` | dit à l'API d'appeler la fonction et sous quel format |
| `apigatewayv2 create-route` | relie une méthode et un chemin à l'intégration |
| `apigatewayv2 create-stage` | publie l'API à une adresse |
| `lambda add-permission` | autorise **cette** API à invoquer la fonction |

```bash
API_ID=$(aws apigatewayv2 create-api --name "$API_NOM" --protocol-type <type> \
  --query ApiId --output text | tr -d '\r')

FONCTION_ARN=$(aws lambda get-function --function-name "$FONCTION" \
  --query Configuration.FunctionArn --output text | tr -d '\r')

INTEG=$(aws apigatewayv2 create-integration --api-id "$API_ID" --integration-type <type proxy> \
  --integration-uri "$FONCTION_ARN" --payload-format-version <version> \
  --query IntegrationId --output text | tr -d '\r')

# À faire deux fois : GET /tasks et POST /tasks
aws apigatewayv2 create-route --api-id "$API_ID" --route-key "<MÉTHODE /chemin>" --target "integrations/$INTEG"

aws apigatewayv2 create-stage --api-id "$API_ID" --stage-name '$default' <option de déploiement automatique>

aws lambda add-permission --function-name "$FONCTION" --statement-id apigateway \
  --action lambda:InvokeFunction --principal <service appelant> \
  --source-arn "arn:aws:execute-api:$AWS_REGION:$ACCOUNT:$API_ID/*/*"
```

> 💡 Gardez les guillemets **simples** autour de `'$default'` : c'est un nom, pas une variable.

Bloqué ou en retard : `bash rattrapage.sh` fait les étapes 1 à 5.

### 6️⃣ ⌨️ CLI + 🖱️ Console : tester

```bash
source ids.sh
curl -i -X POST "$API_URL/tasks" -H "Content-Type: application/json" -d '{"title":"Tester le lab 10"}'
curl "$API_URL/tasks"
```

Attendu : `201` pour le POST, puis la tâche dans la réponse du GET.

🖱️ **Console** :

- **API Gateway > APIs > `lab-<prenom>-api`** : **Routes**, **Integrations**, **Stages** et l'**Invoke URL**.
- **S3 > votre bucket > `tasks.json` > Open**.

### 7️⃣ ⌨️ CLI + 🖱️ Console : panne et diagnostic (module 7)

```bash
bash casse.sh
```

> ⚠️ **Ne lisez pas** `casse.sh` avant d'avoir trouvé la cause.

Attendez 30 secondes, puis :

```bash
curl -i -X POST "$API_URL/tasks" -H "Content-Type: application/json" -d '{"title":"Pendant la panne"}'
```

Attendu : `500`. Le message ne dit rien : la cause est dans les journaux.

🖱️ **CloudWatch > Logs Insights**, groupe `/aws/lambda/lab-<prenom>-taskboard`, plage **30 minutes** :

```
fields @timestamp, @message
| filter @message like /AccessDenied|ERROR/
| sort @timestamp desc
| limit 20
```

Quelle action est refusée ? Pour quel rôle ? Sur quelle ressource ? Vérifiez dans **IAM > Roles > `lab-<prenom>-lambda-role`**, puis réparez :

```bash
bash repare.sh
```

Attendez 30 secondes et refaites un POST : `201`.

### 8️⃣ 🖱️ Console : lire une ligne REPORT

Dans **Logs Insights**, même groupe :

```
filter @type = "REPORT"
| fields @timestamp, @duration, @initDuration, @maxMemoryUsed / 1000000 as memoireMo
| sort @timestamp asc
```

- Quelle durée, quelle mémoire utilisée sur les 256 Mo ?
- Quels appels ont un `Init Duration` (**démarrage à froid**) ?
- Le premier appel est-il plus lent que les suivants ? Pourquoi ?

## 🔍 Vérification

```bash
curl -i -X POST "$API_URL/tasks" -H "Content-Type: application/json" -d '{"title":"Verification"}'
curl "$API_URL/tasks"
```

> ✅ **Réussi si :** `POST /tasks` ajoute une tâche, `GET /tasks` la renvoie, et la panne du rôle a été diagnostiquée à partir des journaux puis corrigée.

## 🚀 Pour aller plus loin (facultatif, ~20 min)

**SNS**, **SQS** et la file de lettres mortes (**DLQ**). Droits nécessaires en plus : SQS et SNS. Rien n'est facturé à l'heure.

```mermaid
flowchart LR
    P[⌨️ publish] --> T[📣 topic SNS] --> Q[📥 file]
    Q -->|lu 2 fois, jamais supprimé| D[⚰️ DLQ]
```

### A. ⌨️ CLI : créer les files, le topic et l'abonnement

Lisez [bonus.sh](bonus.sh) : à quoi servent `RedrivePolicy` et `Policy` ? Puis :

```bash
bash bonus.sh
source ids.sh
```

### B. ⌨️ CLI : publier, lire, supprimer

```bash
aws sns publish --topic-arn "$TOPIC_ARN" --message "Bonjour la file"
aws sqs receive-message --queue-url "$FILE_URL" --wait-time-seconds 10
```

Relancez tout de suite `receive-message` : rien. Le message est **invisible** pendant 30 secondes. Copiez le `ReceiptHandle` reçu, puis supprimez le message :

```bash
aws sqs delete-message --queue-url "$FILE_URL" --receipt-handle "<ReceiptHandle>"
```

> 💡 `MessageId` n'est pas le `ReceiptHandle`. Le `ReceiptHandle` change à chaque lecture.

### C. ⌨️ CLI : envoyer un message dans la DLQ

Réduisez le délai à 5 secondes, publiez, puis lisez sans supprimer :

```bash
aws sqs set-queue-attributes --queue-url "$FILE_URL" --attributes VisibilityTimeout=5
aws sns publish --topic-arn "$TOPIC_ARN" --message "Jamais supprime"

for lecture in 1 2 3; do
  echo "--- lecture $lecture"
  aws sqs receive-message --queue-url "$FILE_URL" --wait-time-seconds 3 \
    --message-system-attribute-names ApproximateReceiveCount --query "Messages[].[Body,Attributes]"
  sleep 7
done

aws sqs receive-message --queue-url "$DLQ_URL" --wait-time-seconds 10 --query "Messages[].Body"
```

Les lectures 1 et 2 renvoient le message. À la 3ᵉ, la file ne le donne plus : elle le déplace dans la DLQ.

### D. 🖱️ Console : observer les files

**SQS > Queues** : lisez **Messages available** et **Messages in flight**. Sur `lab-<prenom>-queue`, onglet **Dead-letter queue** : la DLQ est-elle bien reliée ?

> 💡 Le bouton **Poll for messages** compte aussi comme une lecture.

> ✅ **Réussi si :** un message publié sur le topic est lu dans la file, et un message non supprimé arrive dans la DLQ.

## 🧹 Nettoyage

```bash
bash supprimer.sh
```

Le script supprime : l'API, la fonction, son groupe de journaux, le rôle, `tasks.json` et le bucket, les files, le topic et l'abonnement. Il peut être relancé sans erreur.

## 🆘 Si ça bloque

- `BucketAlreadyExists` : le nom est pris par un autre compte. `export BUCKET_TASKS="lab-$PRENOM-tasks-$ACCOUNT"`, puis `source ids.sh`.
- `The role defined for the function cannot be assumed by Lambda` : attendez 10 secondes et relancez.
- `ResourceConflictException` : la fonction ou l'autorisation existe déjà.
- `fonction.zip` introuvable : lancez les commandes depuis `lab10`.
- `Invalid base64` à l'invocation : ajoutez `--cli-binary-format raw-in-base64-out`.
- `500` dès le début : lisez les journaux (étape 7). `NoSuchBucket` : mauvaise variable `BUCKET`. `AccessDenied` : `bash role.sh` ; si `tasks.json` n'existe pas, refaites l'étape 1 (sans droit de lister le bucket, S3 répond `AccessDenied` pour un objet absent).
- `Runtime.ImportModuleError` : handler ou contenu du zip incorrect.
- `{"message":"Internal Server Error"}` et aucun journal : l'autorisation `add-permission` manque ou vise une autre API.
- `{"message":"Not Found"}` : route absente. Les clés doivent être exactement `GET /tasks` et `POST /tasks` (`aws apigatewayv2 get-routes --api-id "$API_ID"`).
- Logs Insights vide : attendez 1 minute et élargissez la plage.
- Bonus : `QueueDeletedRecently` : attendez 60 secondes. Aucun message reçu : relancez `bash bonus.sh`, puis publiez à nouveau.
- En retard : `bash rattrapage.sh`.

---

[⬅️ Lab 9](../lab09/README.md) · [🏠 Accueil](../README.md)

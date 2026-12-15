# 🎭 Lab 8 · Un rôle pour un pipeline

[⬅️ Lab 7](../lab07/README.md) · [🏠 Accueil](../README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 45 min (+ 20 min facultatives) | Donner à un pipeline GitHub Actions un rôle sans clé d'accès, qui n'écrit que dans `releases/`, créé par un modèle CloudFormation |

🖱️ = console, pour **observer** (états, événements, comparaisons) · ⌨️ = CLI, pour **créer, modifier, vérifier**. L'outil est indiqué dans chaque titre d'étape.

```mermaid
flowchart LR
    GH["🐙 GitHub Actions"] -->|"jeton OIDC : aud + sub"| STS["🔑 STS<br/>AssumeRoleWithWebIdentity"]
    OIDC["🪪 Fournisseur OIDC<br/>token.actions.githubusercontent.com"] -.->|"fait confiance à"| STS
    STS -->|"aud et sub exacts"| R["🎭 Rôle lab-prenom-deploy"]
    R -->|"PutObject, GetObject"| A[("🪣 releases/*")]
    R -.->|"⛔ AccessDenied"| B[("🪣 reste du bucket")]
    CFN["📦 CloudFormation<br/>role-cicd.yaml"] -.->|crée| OIDC
    CFN -.->|crée| R
```

Le pipeline ne détient **aucune clé** : GitHub lui remet un jeton signé, et AWS l'échange contre des identifiants temporaires **seulement si** le jeton vient du bon dépôt (`sub`) et vise la bonne audience (`aud`).

| Fichier | Contenu |
| --- | --- |
| `role-cicd.yaml` | le modèle CloudFormation : fournisseur OIDC, bucket, rôle |
| `ids.sh` | noms, paramètres de la pile (`PARAMS`) et fonction `simuler` |
| `rattrapage.sh` | déploie la pile de départ si elle manque |
| `supprimer.sh` | supprime la pile et vide le bucket |
| `workflow-exemple.yml` | exemple de workflow GitHub Actions (facultatif, inactif ici) |

## 🏁 Point de départ

À la racine du dépôt :

```bash
source env.sh
cd lab08
source ids.sh
```

`ids.sh` affiche l'état de la pile (`STACK_ETAT=None` au départ) et, si votre compte a **déjà** un fournisseur OIDC GitHub, son ARN (`OIDC_ARN`). Un compte ne peut en avoir qu'un : le modèle sait s'en passer.

`GITHUB_SUB` est la valeur **complète** du `sub` accepté par le rôle. Par défaut, un exemple fictif : `repo:Kdousovic/aws-labs:ref:refs/heads/main` (dépôt `Kdousovic/aws-labs`, branche `main`). Pour votre propre dépôt, faites `export GITHUB_SUB="repo:ORG/DEPOT:ref:refs/heads/main"` puis `source ids.sh` à nouveau.

## 👣 Étapes

### 1️⃣ 🖱️ Console : lire le modèle

**CloudFormation > Infrastructure Composer** (appelé *Application Composer* dans les anciennes versions de la console) > créer un projet, **importer** `role-cicd.yaml`, puis passez de la vue **Canvas** à la vue **Template**. Parcourez aussi le fichier dans votre éditeur.

Répondez :

1. Quelles ressources le modèle crée-t-il ?
2. Quelle ressource n'est créée que sous **condition**, et pourquoi (un seul fournisseur par compte) ?
3. Dans `AssumeRolePolicyDocument` : quelles deux clés sont comparées, et avec quel opérateur ? Pourquoi **pas de joker** ?
4. Dans `Policies` : sur quelles ressources chaque action s'applique-t-elle ? Que limite la condition `s3:prefix` ?

### 2️⃣ ⌨️ CLI : valider, puis déployer

```bash
aws cloudformation validate-template --template-body file://role-cicd.yaml \
  --query "Parameters[].[ParameterKey,Description]" --output table
```

`validate-template` contrôle la **syntaxe** du modèle, pas les droits ni les noms déjà pris.

```bash
aws cloudformation deploy --template-file role-cicd.yaml --stack-name "$STACK" \
  --capabilities CAPABILITY_NAMED_IAM --parameter-overrides "${PARAMS[@]}" \
  --tags "Name=$STACK"
```

| Partie | Rôle |
| --- | --- |
| `deploy` | crée la pile, ou la met à jour via un *change set* |
| `--capabilities CAPABILITY_NAMED_IAM` | vous reconnaissez que le modèle crée un rôle IAM **nommé** |
| `--parameter-overrides "${PARAMS[@]}"` | `Prenom`, `GitHubSub` et `FournisseurOidcArn` (vide : la pile crée le fournisseur) |

Sans la capability, la commande échoue : c'est volontaire.

> 💡 **Astuce**
>
> `deploy` bloque le terminal pendant environ une minute. Passez tout de suite à l'étape 3 dans le navigateur.

### 3️⃣ 🖱️ Console : les événements de la pile et les sorties

**CloudFormation > Stacks > `lab-<prenom>-cicd`**.

- Onglet **Events** : suivez `CREATE_IN_PROGRESS` puis `CREATE_COMPLETE`, ressource par ressource. Dans quel ordre ? Pourquoi le rôle vient-il après le fournisseur ?
- Onglet **Resources** : les identifiants physiques créés.
- Onglet **Outputs** : `RoleArn` et `NomBucket`. C'est ce `RoleArn` que GitHub recevrait dans `role-to-assume`.

### 4️⃣ ⌨️ CLI : tester le rôle sans l'utiliser

`simulate-principal-policy` demande à IAM ce qu'il **déciderait**, sans rien exécuter. Il évalue les policies de **droits** du rôle, pas sa politique de confiance.

```bash
aws iam simulate-principal-policy --policy-source-arn "$ROLE_DEPLOY_ARN" \
  --action-names s3:PutObject s3:GetObject \
  --resource-arns "arn:aws:s3:::$BUCKET_DEPLOY/releases/app-1.zip" \
  --query "EvaluationResults[].[EvalActionName,EvalDecision]" --output table
```

Attendu : `allowed` pour les deux. La fonction `simuler` (dans `ids.sh`) fait la même chose pour une action. Essayez ce qui doit être **refusé** :

```bash
simuler s3:PutObject    "arn:aws:s3:::$BUCKET_DEPLOY/config/app-1.zip"
simuler s3:DeleteObject "arn:aws:s3:::$BUCKET_DEPLOY/releases/app-1.zip"
simuler s3:PutObject    "arn:aws:s3:::lab-autre-bucket/releases/app-1.zip"
simuler s3:AbortMultipartUpload "arn:aws:s3:::$BUCKET_DEPLOY/releases/app-1.zip"
```

Attendu : `implicitDeny` quatre fois. Une action absente de la policy est **refusée par défaut**. Enfin, la liste du bucket :

```bash
simuler s3:ListBucket "arn:aws:s3:::$BUCKET_DEPLOY" \
  --context-entries "ContextKeyName=s3:prefix,ContextKeyValues=releases/,ContextKeyType=string"
simuler s3:ListBucket "arn:aws:s3:::$BUCKET_DEPLOY" \
  --context-entries "ContextKeyName=s3:prefix,ContextKeyValues=config/,ContextKeyType=string"
```

Attendu : `allowed` pour `releases/`, `implicitDeny` pour `config/`.

### 5️⃣ ⌨️ CLI + 🖱️ Console : modifier le modèle avec un change set

Un *change set* montre ce que CloudFormation **ferait**, avant de le faire. Copiez le modèle et ajoutez un droit : l'annulation d'un envoi fractionné (`s3:AbortMultipartUpload`), utile pour les gros fichiers.

```bash
sed 's|^\( *\)- s3:GetObject$|&\n\1- s3:AbortMultipartUpload|' role-cicd.yaml > role-cicd.tmp.yaml
diff role-cicd.yaml role-cicd.tmp.yaml
```

Vous pouvez aussi ajouter la ligne `- s3:AbortMultipartUpload` à la main sous `- s3:GetObject`. Le `diff` doit montrer **une seule ligne** ajoutée.

Créez le change set **sans l'exécuter** :

```bash
aws cloudformation deploy --template-file role-cicd.tmp.yaml --stack-name "$STACK" \
  --capabilities CAPABILITY_NAMED_IAM --parameter-overrides "${PARAMS[@]}" --no-execute-changeset
```

🖱️ **Console** : **CloudFormation > Stacks > `lab-<prenom>-cicd` > Change sets**, ouvrez le change set. Lisez la colonne **Action** (`Add`, `Modify`, `Remove`), la colonne **Replacement** et l'onglet **JSON changes**. Que va-t-il arriver au rôle ? Le rôle est-il remplacé ?

Puis exécutez-le :

```bash
CS=$(aws cloudformation list-change-sets --stack-name "$STACK" \
  --query "Summaries[?ExecutionStatus=='AVAILABLE'].ChangeSetId | [0]" --output text | tr -d '\r')
aws cloudformation execute-change-set --change-set-name "$CS"
aws cloudformation wait stack-update-complete --stack-name "$STACK"
simuler s3:AbortMultipartUpload "arn:aws:s3:::$BUCKET_DEPLOY/releases/app-1.zip"
```

Le dernier test de l'étape 4 donnait `implicitDeny` pour cette action : elle est maintenant `allowed`.

### 6️⃣ ⌨️ CLI : supprimer la pile

```bash
bash supprimer.sh
```

Le script demande confirmation, vide le bucket (une pile ne supprime pas un bucket plein), puis supprime la pile : le rôle, le bucket et, **si la pile l'a créé**, le fournisseur OIDC.

## 🔍 Vérification

Avant de supprimer la pile (étape 6), ou après `bash rattrapage.sh` :

```bash
source ids.sh
simuler s3:PutObject    "arn:aws:s3:::$BUCKET_DEPLOY/releases/app-1.zip"
simuler s3:PutObject    "arn:aws:s3:::$BUCKET_DEPLOY/config/app-1.zip"
simuler s3:DeleteObject "arn:aws:s3:::$BUCKET_DEPLOY/releases/app-1.zip"
```

> ✅ **Réussi si :** le rôle écrit dans `releases/` et rien d'autre.

## 🚀 Pour aller plus loin (facultatif, ~20 min)

Sans nouveau droit ni ressource facturée à l'heure. Vous pratiquez ici la **dérive** (*drift*) et la **lecture d'un change set**.

> 📌 **Important**
>
> La pile a été supprimée à l'étape 6. Recréez-la à l'état de départ (1 minute) :
>
> ```bash
> bash rattrapage.sh
> source ids.sh
> ```

### A. 🖱️ Console : modifier le rôle à la main

**IAM > Roles > `lab-<prenom>-deploy` > Permissions > `deploy-releases` > Edit**. Dans le JSON, ajoutez `"s3:DeleteObject"` à la liste d'actions du premier bloc. Enregistrez.

```bash
simuler s3:DeleteObject "arn:aws:s3:::$BUCKET_DEPLOY/releases/app-1.zip"
```

Le rôle peut maintenant supprimer, alors que le modèle ne le dit pas.

### B. 🖱️ Console : détecter la dérive

**CloudFormation > Stacks > `lab-<prenom>-cicd` > Stack actions > Detect drift**. Quand l'opération est terminée, **Stack actions > View drift results**.

Lisez : l'état de la pile (`DRIFTED`), la ressource en écart (`RoleDeploy`, `MODIFIED`), puis **View drift details** : la valeur **attendue** (le modèle) face à la valeur **actuelle** (IAM). Expliquez en une phrase ce qui a changé et qui a pu le faire (la réponse est dans CloudTrail, comme au lab 7).

> 💡 **Astuce**
>
> Relancer `deploy` avec le **même** modèle ne corrige pas une dérive : CloudFormation ne voit aucun changement à appliquer. Retirez `s3:DeleteObject` dans IAM, relancez **Detect drift** : la pile redevient `IN_SYNC`.

### C. ⌨️ CLI : un Output et une Condition, puis relire le change set

Repartez du modèle de départ :

```bash
cp role-cicd.yaml role-cicd.tmp.yaml
```

Puis modifiez `role-cicd.tmp.yaml` :

1. Sous `Parameters`, après `FournisseurOidcArn` :

```yaml
  CreerBucket:
    Type: String
    Default: "oui"
    AllowedValues: ["oui", "non"]
```

2. Sous `Conditions` :

```yaml
  AvecBucket: !Equals [!Ref CreerBucket, "oui"]
```

3. Dans la ressource `Bucket`, juste sous `Type: AWS::S3::Bucket` : `Condition: AvecBucket`
4. Dans `Outputs`, ajoutez `Condition: AvecBucket` sous `NomBucket:` (une sortie ne peut pas référencer un bucket qui n'existe pas), puis un nouvel Output :

```yaml
  SubAutorise:
    Description: Seul sub accepte par le role
    Value: !Ref GitHubSub
```

Contrôlez, puis créez un change set qui demande de **ne pas** créer le bucket :

```bash
aws cloudformation validate-template --template-body file://role-cicd.tmp.yaml --query "Parameters[].ParameterKey" --output text
aws cloudformation deploy --template-file role-cicd.tmp.yaml --stack-name "$STACK" \
  --capabilities CAPABILITY_NAMED_IAM --parameter-overrides "${PARAMS[@]}" CreerBucket=non --no-execute-changeset
```

🖱️ **Console** : **Change sets**, ouvrez-le. Quelle ressource porte l'action `Remove` ? Que perdriez-vous si le bucket contenait des versions de la release ? Voilà pourquoi on **relit** un change set avant de l'exécuter.

Exécutez-le (le bucket est vide) :

```bash
CS=$(aws cloudformation list-change-sets --stack-name "$STACK" \
  --query "Summaries[?ExecutionStatus=='AVAILABLE'].ChangeSetId | [0]" --output text | tr -d '\r')
aws cloudformation execute-change-set --change-set-name "$CS"
aws cloudformation wait stack-update-complete --stack-name "$STACK"
```

Lisez l'onglet **Outputs** de la pile : `SubAutorise` est apparu, `NomBucket` a disparu. Rétablissez le bucket :

```bash
aws cloudformation deploy --template-file role-cicd.tmp.yaml --stack-name "$STACK" \
  --capabilities CAPABILITY_NAMED_IAM --parameter-overrides "${PARAMS[@]}" CreerBucket=oui
```

Le dernier `deploy` recrée le bucket (`Add`).

> ✅ **Réussi si :** la dérive est détectée et expliquée, et le change set relu.

### D. Facultatif (compte GitHub) : un vrai workflow

Si vous avez un dépôt GitHub, copiez [workflow-exemple.yml](workflow-exemple.yml) dans `.github/workflows/deploy.yml`, remplacez `<ACCOUNT>` et `<prenom>`, et lancez-le (**Actions > deploy > Run workflow**). Il utilise `aws-actions/configure-aws-credentials` et la permission `id-token: write` : sans elle, GitHub ne délivre pas de jeton.

**Lire la valeur exacte du `sub`.** Pour un dépôt ordinaire, le `sub` vaut `repo:ORG/DEPOT:ref:refs/heads/BRANCHE` (ou `repo:ORG/DEPOT:environment:NOM`, ou `repo:ORG/DEPOT:pull_request`). Mais **les dépôts créés après le 15/07/2026 ont un `sub` qui contient des identifiants numériques** : ne le reconstituez pas de mémoire, **lisez-le** :

1. Le premier pas du workflow d'exemple (*Lire les revendications du jeton*) affiche `sub`, `aud`, `repository_id`… Le `sub` n'est pas un secret, le jeton lui-même l'est : ne l'affichez jamais.
2. Avec la CLI `gh`, la configuration du `sub` du dépôt : `gh api repos/ORG/DEPOT/actions/oidc/customization/sub`.

Copiez la valeur **telle quelle**, puis mettez la pile à jour :

```bash
export GITHUB_SUB='<valeur lue dans le journal du workflow>'
source ids.sh
aws cloudformation deploy --template-file role-cicd.yaml --stack-name "$STACK" \
  --capabilities CAPABILITY_NAMED_IAM --parameter-overrides "${PARAMS[@]}"
```

Une erreur `Not authorized to perform sts:AssumeRoleWithWebIdentity` veut presque toujours dire : le `sub` (ou l'`aud`) du jeton n'est pas **exactement** celui du modèle.

## 🧹 Nettoyage

```bash
bash supprimer.sh
```

> 📌 **Important**
>
> Si le fournisseur OIDC existait avant la pile, il est conservé. Supprimez aussi le projet importé dans Infrastructure Composer s'il a été sauvegardé. Rien dans ce lab n'est facturé à l'heure.

## 🆘 Si ça bloque

**La pile reste en `ROLLBACK_COMPLETE`** : la création a échoué. Lisez la cause dans **Events**, puis `bash rattrapage.sh` (il supprime la pile vide et recommence).

**Autres cas**

- `Provider with url ... already exists` : le compte a déjà un fournisseur GitHub. Faites `source ids.sh` : `OIDC_ARN` doit être renseigné et passé via `PARAMS`. Sinon : `aws iam list-open-id-connect-providers`.
- `Requires capabilities : [CAPABILITY_NAMED_IAM]` : ajoutez `--capabilities CAPABILITY_NAMED_IAM`.
- `Parameter validation failed` ou `does not match the allowed pattern` : `GitHubSub` ne doit contenir ni `*` ni `?`. `Prenom` : minuscules, sans accent.
- `No changes to deploy` : le modèle est identique à celui de la pile (le `sed` n'a rien ajouté, ou le change set a déjà été exécuté).
- `AccessDenied` sur `simulate-principal-policy` : votre profil n'a pas `iam:SimulatePrincipalPolicy` ; signalez-le à l'animateur.
- `BucketName` déjà pris : un bucket du même nom existe (autre pile, compte précédent). Supprimez-le ou changez `Prenom`.
- `The bucket you tried to delete is not empty` : `aws s3 rm "s3://$BUCKET_DEPLOY" --recursive`, puis `bash supprimer.sh`.
- Dérive : `Detect drift` dure quelques secondes à une minute ; attendez la fin avant **View drift results**.
- `'charmap' codec can't encode` : `export AWS_CLI_OUTPUT_ENCODING=UTF-8`.

---

[⬅️ Lab 7](../lab07/README.md) · [🏠 Accueil](../README.md)

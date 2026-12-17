# 📝 Lab 13 · Résumer des comptes rendus (FSx for Lustre + Bedrock)

[⬅️ Lab 12](../lab12/README.md) · [🏠 Accueil](../README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 45 min | Lire des fichiers S3 comme un disque (FSx), les faire résumer par une IA (Bedrock), puis renvoyer les résumés dans S3 |

🖱️ = console · ⌨️ = CLI. Ici, **vous tapez vous-même les commandes**.

```mermaid
flowchart LR
    S3[(🪣 S3 · lab-prenom-docs)] -->|import| FSX[💾 FSx for Lustre]
    FSX -->|monté sur /mnt/fsx| EC2[🖥️ EC2]
    EC2 -->|converse| BR[🤖 Bedrock · résumé]
    BR --> EC2
    EC2 -->|écrit resumes/| FSX
    FSX -->|export| S3
```

> 💰 **FSx est facturé à l'heure tant qu'il existe** (environ 0,25 $/h pour la taille minimale). Faites le **nettoyage** à la fin.

## ✅ Avant de commencer

- Le VPC du lab 3 doit exister (sous-réseau public `10.0.1.0/24`, groupe `lab-<prenom>-web`). Sinon, voir « Si ça bloque ».
- Ajoutez dans votre `env.sh` la ligne `export MODEL_ID="amazon.nova-lite-v1:0"` si elle manque (voir `env.sh.example`).

## 🏁 Point de départ

À la racine du dépôt :

```bash
source env.sh
cd lab13
source ids.sh
```

Dans un nouveau terminal, refaites ces trois lignes. Une ressource absente vaut `None`.

| Fichier | Contenu |
| --- | --- |
| `docs/` | 3 comptes rendus fictifs en `.txt` |
| `trust.json` | qui peut prendre le rôle : le service EC2 |
| `role-bedrock.json.modele` | ce que le rôle peut faire : appeler un modèle Bedrock |
| `rattrapage.sh`, `supprimer.sh` | rattrapage et nettoyage |

## 👣 Étapes

### 1️⃣ ⌨️ CLI : créer le bucket et y copier les comptes rendus

```bash
aws s3api create-bucket --bucket "$BUCKET_DOCS"
aws s3 cp docs/ "s3://$BUCKET_DOCS/" --recursive
aws s3 ls "s3://$BUCKET_DOCS/"
```

Crée le bucket, y copie le dossier `docs/`, puis le liste. Attendu : trois lignes `reunion-1.txt`, `reunion-2.txt`, `reunion-3.txt`.

### 2️⃣ ⌨️ + 🖱️ Créer le système de fichiers FSx

> 💡 **FSx for Lustre** : un disque réseau très rapide, lié à un bucket S3. Il présente les objets S3 comme des fichiers. **Scratch** = sans copie de sécurité, parfait pour un lab.

⌨️ D'abord le réseau. Le nom DNS d'un système FSx ne fonctionne que si le VPC a les **noms d'hôte DNS** activés, et le groupe de sécurité doit laisser passer Lustre (TCP 988 et 1018-1023) depuis votre instance **et** entre les éléments de FSx :

```bash
aws ec2 modify-vpc-attribute --vpc-id "$VPC" --enable-dns-hostnames
SG_FSX=$(aws ec2 create-security-group --group-name "$SG_FSX_NOM" --description "FSx Lustre lab 13" --vpc-id "$VPC" \
  --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=$SG_FSX_NOM}]" \
  --query GroupId --output text | tr -d '\r')
echo "$SG_FSX"
```

```bash
for source in "$SG_WEB" "$SG_FSX"; do
  aws ec2 authorize-security-group-ingress --group-id "$SG_FSX" --ip-permissions \
    "IpProtocol=tcp,FromPort=988,ToPort=988,UserIdGroupPairs=[{GroupId=$source}]" \
    "IpProtocol=tcp,FromPort=1018,ToPort=1023,UserIdGroupPairs=[{GroupId=$source}]" >/dev/null
done
```

Les deux boucles ouvrent les ports depuis `lab-<prenom>-web` (le client) et depuis le groupe lui-même (sans cela, FSx refuse de se créer : `InvalidNetworkSettings`).

🖱️ **FSx > Create file system > Amazon FSx for Lustre** :

1. **Name** : `lab-<prenom>-fsx`
2. **Deployment and storage type** : **Scratch, SSD** (`Scratch 2`). **Throughput** et **capacité** : gardez le minimum proposé (1,2 TiB).
3. **Lustre version** : **2.15** (le client installé à l'étape 5 est en 2.15 : une autre version refuse le montage).
4. **Network** : votre VPC `lab-<prenom>-vpc`, sous-réseau `lab-<prenom>-public-1a`, groupe de sécurité `lab-<prenom>-fsx` (retirez le groupe par défaut).
5. Section **Data Repository Import/Export** :
   - **File system path** : `/`
   - **Data repository path** : `s3://lab-<prenom>-docs`
   - **Import metadata from repository** : laissez coché
   - **Import policy** : laissez les cases par défaut
   - **Export policy** : cliquez **Deselect all** (l'export se fera à la main à l'étape 7, sinon FSx enverrait les résumés vers S3 tout seul)
6. Cliquez sur **Create file system**.

Attendu : statut **Creating**. Comptez 7 à 10 minutes. **Pendant l'attente, faites les étapes 3 et 4.**

### 3️⃣ ⌨️ CLI : demander un résumé à Bedrock

> 💡 **Bedrock** : des modèles d'IA appelables par API. `converse` envoie une conversation et renvoie la réponse.

```bash
aws bedrock-runtime converse --model-id "$MODEL_ID" \
  --messages 'role=user,content=[{text="Résume en une phrase : Bruno signale que la maquette n est pas validée. Décision : il la termine avant vendredi."}]' \
  --query "[output.message.content[0].text, usage.inputTokens, usage.outputTokens]" --output text
```

| Partie | Sens |
| --- | --- |
| `aws bedrock-runtime converse` | appelle l'API de conversation de Bedrock |
| `--model-id "$MODEL_ID"` | le modèle qui répond (`amazon.nova-lite-v1:0`) |
| `--messages 'role=user,content=[{text="..."}]'` | votre message : un rôle (`user`) et un texte, **le prompt tapé à la main** |
| `--query "[...]"` | ne garde que le texte de la réponse et le nombre de tokens |
| `output.message.content[0].text` | le résumé |
| `usage.inputTokens`, `usage.outputTokens` | tokens envoyés, tokens reçus |
| `--output text` | affichage en texte simple |

Attendu : un résumé en français, puis deux nombres (tokens envoyés, tokens reçus). Changez la consigne (« en 3 mots », « en anglais ») et relancez.

### 4️⃣ ⌨️ CLI : créer le rôle de l'instance

Sans rôle, l'instance ne peut appeler ni Bedrock ni Systems Manager.

```bash
aws iam create-role --role-name "$ROLE_BEDROCK" --assume-role-policy-document file://trust.json \
  --query Role.Arn --output text
```

Crée le rôle ; `trust.json` dit que seul **EC2** peut le prendre.

```bash
sed "s/MODEL_ID/$MODEL_ID/" role-bedrock.json.modele > role-bedrock.json
cat role-bedrock.json
aws iam put-role-policy --role-name "$ROLE_BEDROCK" --policy-name bedrock-invoke --policy-document file://role-bedrock.json
aws iam attach-role-policy --role-name "$ROLE_BEDROCK" --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
```

`sed` met votre modèle dans la policy : le rôle ne peut appeler **que ce modèle** (`bedrock:InvokeModel`). La 2ᵉ policy, fournie par AWS, permet Session Manager.

```bash
aws iam create-instance-profile --instance-profile-name "$ROLE_BEDROCK"
aws iam add-role-to-instance-profile --instance-profile-name "$ROLE_BEDROCK" --role-name "$ROLE_BEDROCK"
aws iam list-roles --query "Roles[?RoleName=='$ROLE_BEDROCK'].RoleName" --output text
```

Le **profil d'instance** est l'enveloppe qui attache un rôle à une instance. Attendu : `lab-<prenom>-bedrock`.

### 5️⃣ ⌨️ CLI : lancer l'instance et monter FSx

```bash
INSTANCE=$(aws ec2 run-instances --image-id "$AMI" --instance-type t3.micro \
  --subnet-id "$SUBNET_PUB_A" --security-group-ids "$SG_WEB" \
  --iam-instance-profile "Name=$ROLE_BEDROCK" \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=lab-$PRENOM-lustre}]" \
  --query "Instances[0].InstanceId" --output text | tr -d '\r')
echo "$INSTANCE"
```

Pas de NAT : l'instance sort par son IP publique (sous-réseau public) pour joindre Bedrock et Systems Manager.

Attendez que FSx soit prêt :

```bash
source ids.sh
aws fsx describe-file-systems --file-system-ids "$FS_ID" --query "FileSystems[0].Lifecycle" --output text
```

Répétez jusqu'à `AVAILABLE`. Puis vérifiez le lien S3 :

```bash
aws fsx describe-data-repository-associations --query "Associations[].[Lifecycle,DataRepositoryPath]" --output text
```

Attendu : `AVAILABLE   s3://lab-<prenom>-docs`. Le lien reste en `CREATING` **5 à 10 minutes** après FSx : c'est normal, relancez la commande de temps en temps.

Affichez la commande de montage à copier :

```bash
echo "sudo mount -t lustre -o relatime,flock $FS_DNS@tcp:/$FS_MOUNT /mnt/fsx"
aws ssm start-session --target "$INSTANCE"
```

Dans la session (vous êtes **sur l'instance**) :

```bash
sudo dnf install -y lustre-client jq
```

Installe le client Lustre et `jq` (outil JSON). Attendez la fin (`Complete!`) avant de continuer.

```bash
sudo mkdir -p /mnt/fsx
```

Crée le dossier où FSx sera monté. Il est **vide** tant que FSx n'est pas monté dessus.

**Collez la commande `sudo mount -t lustre ...` affichée plus haut** (votre DNS et votre `mountname` y sont déjà remplis). Elle relie FSx au dossier. Attendu : aucun message, le montage prend quelques secondes. Puis :

```bash
ls /mnt/fsx
```

Attendu : `reunion-1.txt  reunion-2.txt  reunion-3.txt` : **les fichiers viennent de S3**.

### 6️⃣ ⌨️ Sur l'instance : résumer chaque compte rendu

Toujours dans la session :

```bash
MODEL_ID=amazon.nova-lite-v1:0
```

```bash
sudo chown $(whoami) /mnt/fsx
```

`chown` vous donne le droit d'écrire sur le disque. **Une commande `sudo` se tape seule** : elle avale les lignes collées après elle.

```bash
mkdir /mnt/fsx/resumes
```

Crée le dossier des résumés sur FSx. Puis la boucle :

```bash
for f in /mnt/fsx/*.txt; do
  n=$(basename "$f" .txt)
  jq -n --rawfile t "$f" '[{role:"user",content:[{text:("Résume ce compte rendu en 3 phrases, en français :\n\n"+$t)}]}]' > /tmp/msg.json
  aws bedrock-runtime converse --model-id "$MODEL_ID" --messages file:///tmp/msg.json > "/mnt/fsx/resumes/$n.json"
  echo "résumé de $n fait"
done
```

| Ligne | Sens |
| --- | --- |
| `for f in /mnt/fsx/*.txt` | chaque compte rendu lu **sur FSx** |
| `jq -n --rawfile t "$f" ...` | construit le message : votre consigne + le texte du fichier |
| `converse ... > resumes/$n.json` | **Bedrock** résume ; la réponse est écrite sur FSx |

```bash
ls -l /mnt/fsx/resumes
jq -r '.output.message.content[0].text' /mnt/fsx/resumes/reunion-1.json
exit
```

Attendu : trois fichiers `.json`, puis le résumé du premier compte rendu. `exit` ferme la session.

### 7️⃣ ⌨️ Depuis le poste : exporter les résumés vers S3

```bash
source ids.sh
TACHE=$(aws fsx create-data-repository-task --type EXPORT_TO_REPOSITORY --file-system-id "$FS_ID" \
  --paths resumes --report Enabled=false --query DataRepositoryTask.TaskId --output text | tr -d '\r')
echo "$TACHE"
```

Demande à FSx de copier le dossier `resumes` vers le bucket. `--report Enabled=false` : pas de rapport.

```bash
aws fsx describe-data-repository-tasks --task-ids "$TACHE" --query "DataRepositoryTasks[0].Lifecycle" --output text
```

Répétez jusqu'à `SUCCEEDED` (environ 30 secondes). Puis :

```bash
aws s3 ls "s3://$BUCKET_DOCS/resumes/"
```

Attendu : `reunion-1.json`, `reunion-2.json` et `reunion-3.json` : **les résumés sont dans S3**.

> ✅ **Réussi si :** les résumés des 3 comptes rendus sont dans le bucket S3, et vous savez dire quel élément a **lu** les fichiers (FSx) et lequel les a **résumés** (Bedrock).

## 🧹 Nettoyage

```bash
bash supprimer.sh
```

Il termine l'instance, supprime **FSx en premier** (facturé tant qu'il existe) et attend sa suppression, puis le profil d'instance, le rôle, le groupe de sécurité, et vide puis supprime le bucket. Comptez 3 à 10 minutes. Il peut être relancé sans erreur. L'option « noms d'hôte DNS » du VPC reste activée : elle est sans effet sur les autres labs.

## 🆘 Si ça bloque

- **En retard** : `bash rattrapage.sh` fait les étapes 1 à 5 (comptez 15 à 20 minutes). Reprenez à l'étape 6 : `source ids.sh`, `aws ssm start-session --target "$INSTANCE"`.
- `VPC`, `SUBNET_PUB_A` ou `SG_WEB` vaut `None` : lab 3 absent, voir [lab 3](../lab03/README.md).
- `InvalidNetworkSettings` à la création de FSx : les règles du groupe `lab-<prenom>-fsx` manquent (étape 2).
- `Can't parse NID` au montage : le nom DNS ne se résout pas. Activez les noms d'hôte DNS (étape 2) et **recréez** FSx, ou montez avec l'adresse IP d'une interface réseau de FSx à la place du nom DNS.
- `mount ... Invalid argument` : version de Lustre incompatible. Le système doit être en **2.15**.
- `ls /mnt/fsx` est vide : le lien S3 n'est pas `AVAILABLE` (étape 5), ou `Import metadata` n'a pas été coché. Recréez l'association.
- `AccessDeniedException` sur `converse` : le rôle n'est pas attaché à l'instance, ou `MODEL_ID` ne correspond pas à la policy. Attendez 1 minute après le lancement.
- `ls /mnt/fsx` est vide : le `sudo mount ...` n'a pas été lancé (ou le lien S3 n'est pas `AVAILABLE`). Vérifiez avec `mount | grep lustre`.
- `ls: cannot access '/mnt/fsx'` : le dossier n'existe pas, refaites `sudo mkdir -p /mnt/fsx`. Les commandes `sudo` se tapent **une par une** : elles avalent les lignes collées après elles.
- `No such file or directory` sur `/mnt/fsx/resumes/...` : le dossier manque, faites `mkdir /mnt/fsx/resumes`, puis relancez la boucle.
- `Permission denied` en écrivant dans `/mnt/fsx` : faites `sudo chown $(whoami) /mnt/fsx`.
- Accents illisibles dans le terminal : `source ids.sh` règle l'encodage de la CLI.
- Export en `FAILED` : lisez `aws fsx describe-data-repository-tasks --task-ids "$TACHE" --query "DataRepositoryTasks[0].FailureDetails"`. Le dossier `resumes` doit exister sur FSx.
- `EntityAlreadyExists` / `InvalidGroup.Duplicate` / `BucketAlreadyOwnedByYou` : déjà créé, continuez.
- `supprimer.sh` attend longtemps : normal, FSx met quelques minutes à disparaître.

---

[⬅️ Lab 12](../lab12/README.md) · [🏠 Accueil](../README.md)

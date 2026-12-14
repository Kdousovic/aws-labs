# 🔒 Lab 5 · Bucket sécurisé et secret

[⬅️ Lab 4](../lab04/README.md) · [🏠 Accueil](../README.md) · [Lab 6 ➡️](../lab06/README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 45 min | Protéger les fichiers de TaskBoard et lire un secret sans aucune clé dans le code |

```mermaid
flowchart LR
    U[👤 Vous] -->|HTTPS| B[(🪣 Bucket privé, versionné)]
    A[🌍 Anonyme ou HTTP] -.->|⛔ 403| B
    K[🗝️ Clé KMS] -->|chiffre| B
    EC2[🖥️ EC2 + rôle] -->|lire ce seul secret| S[🔑 api-token]
    EC2 -.->|⛔ AccessDenied| S2[🔑 autre secret]
```

## 🏁 Point de départ

Ce lab utilise le VPC par défaut. À la racine du dépôt :

```bash
source env.sh
cd lab05
source ids.sh
```

Les ressources pas encore créées valent `None`. En retard ou bloqué : `bash rattrapage.sh` crée tout ce qui manque.

## 👣 Étapes

### 1️⃣ Créer le bucket

```bash
aws s3 mb "s3://$BUCKET_FICHIERS"
aws s3api put-bucket-tagging --bucket "$BUCKET_FICHIERS" \
  --tagging "TagSet=[{Key=Name,Value=$BUCKET_FICHIERS}]"
```

### 2️⃣ Vérifier « Block public access » et activer le versioning

```bash
aws s3api get-public-access-block --bucket "$BUCKET_FICHIERS"
```

Les quatre valeurs doivent être `true`.

```bash
aws s3api put-bucket-versioning --bucket "$BUCKET_FICHIERS" --versioning-configuration Status=Enabled
aws s3api get-bucket-versioning --bucket "$BUCKET_FICHIERS"
```

### 3️⃣ Chiffrer avec votre clé KMS

Créez la clé et son *alias* (un nom lisible) :

```bash
CLE_ARN=$(aws kms create-key --description "lab-$PRENOM" --tags "TagKey=Name,TagValue=lab-$PRENOM" \
  --query KeyMetadata.Arn --output text | tr -d '\r')
aws kms create-alias --alias-name "alias/lab-$PRENOM" --target-key-id "$CLE_ARN"
```

Faites-en le chiffrement par défaut du bucket (SSE-KMS). La *Bucket Key* réduit le nombre d'appels à KMS, donc le coût.

```bash
sed "s|__CLE_ARN__|$CLE_ARN|" chiffrement.json > chiffrement.tmp.json
aws s3api put-bucket-encryption --bucket "$BUCKET_FICHIERS" \
  --server-side-encryption-configuration file://chiffrement.tmp.json
```

### 4️⃣ Refuser les appels sans HTTPS

Lisez [bucket-policy.json](bucket-policy.json) : elle **refuse** tout appel quand `aws:SecureTransport` vaut `false`.

```bash
sed "s/__BUCKET__/$BUCKET_FICHIERS/g" bucket-policy.json > bucket-policy.tmp.json
aws s3api put-bucket-policy --bucket "$BUCKET_FICHIERS" --policy file://bucket-policy.tmp.json
```

### 5️⃣ Retrouver un fichier supprimé grâce au versioning

Avec le versioning, S3 ne remplace ni n'efface un fichier : il garde chaque version. On le vérifie en trois temps.

**a. Envoyer deux versions du même fichier.** On modifie une copie entre les deux envois.

```bash
cp export.json export.tmp.json
aws s3 cp export.tmp.json "s3://$BUCKET_FICHIERS/export.json"
sed -i 's/"done": false/"done": true/' export.tmp.json
aws s3 cp export.tmp.json "s3://$BUCKET_FICHIERS/export.json"
```

**b. Supprimer le fichier.** Il disparaît de la liste :

```bash
aws s3 rm "s3://$BUCKET_FICHIERS/export.json"
aws s3 ls "s3://$BUCKET_FICHIERS/"
```

Rien n'est effacé : S3 a posé un **marqueur de suppression** par-dessus les deux versions.

```bash
aws s3api list-object-versions --bucket "$BUCKET_FICHIERS" --prefix export.json \
  --query "{Versions:Versions[].VersionId,Marqueurs:DeleteMarkers[].VersionId}"
```

**c. Retirer le marqueur.** La dernière version redevient visible. On récupère l'identifiant du marqueur dans `MARQUEUR`, puis on supprime **le marqueur**, pas le fichier :

```bash
MARQUEUR=$(aws s3api list-object-versions --bucket "$BUCKET_FICHIERS" --prefix export.json \
  --query "DeleteMarkers[?IsLatest].VersionId | [0]" --output text | tr -d '\r')
aws s3api delete-object --bucket "$BUCKET_FICHIERS" --key export.json --version-id="$MARQUEUR"
aws s3 ls "s3://$BUCKET_FICHIERS/"
```

### 6️⃣ URL simple, URL présignée

URL simple, anonyme : attendu `403`.

```bash
curl -s -o /dev/null -w "%{http_code}\n" "https://$BUCKET_FICHIERS.s3.us-east-1.amazonaws.com/export.json"
```

URL présignée, signée avec vos droits, valable 5 minutes :

```bash
URL=$(aws s3 presign "s3://$BUCKET_FICHIERS/export.json" --expires-in 300 | tr -d '\r')
curl -s "$URL" -o recu.json
cat recu.json
```

La même URL en HTTP est refusée (`403`) par votre bucket policy :

```bash
curl -s -o /dev/null -w "%{http_code}\n" "${URL/https:/http:}"
```

> ⚠️ **Attention**
>
> Toute personne qui a l'URL présignée peut télécharger le fichier tant qu'elle est valide. En HTTP, elle circule en clair : ne faites cet essai qu'avec des données fictives.

### 7️⃣ Créer les secrets

Deux valeurs **fictives** : l'application aura droit à la première seulement.

```bash
aws secretsmanager create-secret --name "lab-$PRENOM/api-token" \
  --secret-string "tk-FICTIF-123456" --tags "Key=Name,Value=lab-$PRENOM/api-token"
aws secretsmanager create-secret --name "lab-$PRENOM/autre" \
  --secret-string "autre-valeur-fictive" --tags "Key=Name,Value=lab-$PRENOM/autre"
source ids.sh
```

### 8️⃣ Créer le rôle et lancer l'instance

[role.sh](role.sh) crée un rôle limité au secret `api-token` ([policy.json](policy.json)), plus `AmazonSSMManagedInstanceCore`.

```bash
bash role.sh

INSTANCE=$(aws ec2 run-instances --image-id "$AMI" --instance-type t3.micro \
  --iam-instance-profile "Name=lab-$PRENOM-secret" --user-data file://user-data.sh \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=lab-$PRENOM-secret}]" \
  --query "Instances[0].InstanceId" --output text | tr -d '\r')
echo $INSTANCE
```

### 9️⃣ Lire le secret depuis l'instance

Attendez `Online` (1 à 3 minutes) :

```bash
aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$INSTANCE" \
  --query "InstanceInformationList[0].PingStatus" --output text
```

Affichez les deux commandes à copier (l'instance ne connaît pas votre prénom), puis ouvrez la session :

```bash
echo "/opt/venv/bin/python /opt/aws-labs/lab05/app/lire_secret.py lab-$PRENOM/api-token"
echo "/opt/venv/bin/python /opt/aws-labs/lab05/app/lire_secret.py lab-$PRENOM/autre"
aws ssm start-session --target "$INSTANCE"
```

Dans la session, attendez la fin de l'installation, puis collez les deux commandes affichées :

```bash
cloud-init status --wait
```

La première affiche `tk-F****`, la seconde `Refus : AccessDeniedException`. Tapez `exit` pour quitter.

## 🔍 Vérification

```bash
aws s3api get-public-access-block --bucket "$BUCKET_FICHIERS"
aws s3api head-object --bucket "$BUCKET_FICHIERS" --key export.json \
  --query "[ServerSideEncryption,SSEKMSKeyId,BucketKeyEnabled]" --output text
```

> ✅ **Réussi si :** le bucket reste privé et chiffré, et le secret est lu sans aucune clé dans le code.

## 🧹 Nettoyage

> ⚠️ **Attention**
>
> La suppression est **définitive** : instance, rôle, secrets (sans période de récupération), toutes les versions des fichiers et le bucket. La clé KMS est détruite après 7 jours. Le script affiche les noms et demande de taper `oui`.

```bash
bash supprimer.sh
```

## 🆘 Si ça bloque

- `BucketAlreadyOwnedByYou` : le bucket existe déjà, continuez.
- `AlreadyExistsException` sur l'alias : `source ids.sh`, la clé existe déjà.
- `ResourceExistsException` sur un secret : il existe déjà, continuez.
- `MARQUEUR` vaut `None` : le marqueur est déjà retiré.
- URL présignée en `403` : elle a expiré, refaites `presign`.
- `PingStatus` vaut `None` : attendez 2 minutes, vérifiez le rôle (`bash role.sh`).
- `SessionManagerPlugin is not found` : installez le plugin (lab 4). Sinon : **EC2 > Connect > Session Manager**.
- `No such file or directory` pour `/opt/venv` : l'installation n'est pas finie, `cloud-init status --wait`.
- `No default VPC` : `bash rattrapage.sh`.
- `AccessDenied` sur `kms` ou `secretsmanager` depuis votre poste : droits manquants, voyez le formateur.

---

[⬅️ Lab 4](../lab04/README.md) · [🏠 Accueil](../README.md) · [Lab 6 ➡️](../lab06/README.md)

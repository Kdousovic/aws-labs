# 🗄️ Lab 6 · Base de données dans le VPC

[⬅️ Lab 5](../lab05/README.md) · [🏠 Accueil](../README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 50 min | Stocker les tâches dans PostgreSQL, dans les sous-réseaux privés, sans mot de passe en clair |

```mermaid
flowchart LR
    U[👤 Votre poste] -->|HTTP 80| EC2
    U -.->|⛔ 5432| DB
    subgraph VPC["🏠 Votre VPC"]
        subgraph PUB["Sous-réseau public"]
            EC2[🖥️ EC2 + rôle IAM]
        end
        subgraph PRIV["Sous-réseaux privés"]
            DB[(🐘 RDS PostgreSQL)]
        end
    end
    EC2 -->|5432, TLS| DB
    EC2 -->|lire le secret| SM[🔑 Secrets Manager]
```

| Fichier | Contenu |
| --- | --- |
| `app/` | TaskBoard version PostgreSQL (pilote pg8000) |
| `user-data.sh` | modèle du script de démarrage |
| `role.sh`, `trust.json`, `policy.json` | rôle de l'instance |
| `ids.sh` | retrouve vos identifiants par leur nom |
| `rattrapage.sh` (et `reseau.sh`) | crée réseau, base et rôle manquants |
| `supprimer.sh` | supprime instance, base, subnet group et rôle |

## 👣 Étapes

### 1️⃣ Lancer la création de la base (avant le cours)

> 📌 **Important**
>
> La base met environ 5 à 10 minutes à être créée. Faites cette étape **maintenant**, avant le module 6.

À la racine du dépôt :

```bash
source env.sh
cd lab06
source ids.sh
```

Si `VPC`, `SUBNET_PRIV_A` ou `SG_DB` vaut `None` : `bash rattrapage.sh` fait toute cette étape pour vous.

Un *DB subnet group* indique à RDS les sous-réseaux où il peut placer la base : les deux privés.

```bash
aws rds create-db-subnet-group --db-subnet-group-name "lab-$PRENOM-db-subnets" \
  --db-subnet-group-description "TaskBoard prive" \
  --subnet-ids "$SUBNET_PRIV_A" "$SUBNET_PRIV_B" \
  --tags "Key=Name,Value=lab-$PRENOM-db-subnets"

aws rds create-db-instance --db-instance-identifier "lab-$PRENOM-db" \
  --engine postgres --db-instance-class db.t4g.micro \
  --allocated-storage 20 --storage-type gp3 --storage-encrypted \
  --db-name taskboard --master-username taskboard --manage-master-user-password \
  --db-subnet-group-name "lab-$PRENOM-db-subnets" \
  --vpc-security-group-ids "$SG_DB" \
  --no-publicly-accessible --no-multi-az \
  --tags "Key=Name,Value=lab-$PRENOM-db" \
  --query "DBInstance.DBInstanceStatus" --output text
```

`--manage-master-user-password` : RDS génère le mot de passe et le range dans **Secrets Manager**. Vous ne le voyez jamais.

### 2️⃣ Attendre la base et récupérer l'endpoint

```bash
aws rds wait db-instance-available --db-instance-identifier "lab-$PRENOM-db"
source ids.sh
```

`DB_ENDPOINT` est le nom DNS de la base, `SECRET_ARN` désigne son secret.

### 3️⃣ Créer le rôle de l'instance

Lisez [policy.json](policy.json) : le rôle peut lire **ce seul secret**.

```bash
bash role.sh
```

### 4️⃣ Préparer le user data et lancer l'instance

Le user data reçoit l'adresse de la base et l'ARN du secret, jamais le mot de passe.

```bash
sed -e "s|__DB_HOST__|$DB_ENDPOINT|" -e "s|__SECRET_ARN__|$SECRET_ARN|" user-data.sh > user-data.tmp.sh

INSTANCE=$(aws ec2 run-instances \
  --image-id "$AMI" \
  --instance-type t3.micro \
  --subnet-id "$SUBNET_PUB_A" \
  --security-group-ids "$SG_WEB" \
  --iam-instance-profile "Name=lab-$PRENOM-taskboard-app" \
  --user-data file://user-data.tmp.sh \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=lab-$PRENOM-taskboard-app}]" \
  --query "Instances[0].InstanceId" --output text | tr -d '\r')
echo $INSTANCE
```

### 5️⃣ Tester et ajouter des tâches

```bash
aws ec2 wait instance-running --instance-ids "$INSTANCE"
source ids.sh
curl --retry 30 --retry-delay 10 --retry-connrefused --connect-timeout 5 "http://$IP/health"
```

`/health` répond même sans la base. Attendez une minute de plus, puis :

```bash
curl -X POST "http://$IP/api/tasks" -H "Content-Type: application/json" -d '{"title":"Tache gardee en base"}'
curl "http://$IP/api/tasks"
echo "http://$IP/"
```

Ajoutez aussi une tâche depuis la page web.

### 6️⃣ Remplacer l'instance

Terminer est définitif : vérifiez que `$INSTANCE` est bien la vôtre.

```bash
echo $INSTANCE
aws ec2 terminate-instances --instance-ids "$INSTANCE"
aws ec2 wait instance-terminated --instance-ids "$INSTANCE"
```

Relancez les commandes de l'**étape 4**, puis celles de l'**étape 5** (sans le `POST`). L'IP a changé, mais les tâches sont toujours là : elles sont dans la base, pas sur l'instance.

### 7️⃣ Essayer de joindre la base depuis votre poste

```bash
python -c "import socket; print(socket.gethostbyname('$DB_ENDPOINT'))"
python -c "import socket; socket.create_connection(('$DB_ENDPOINT', 5432), timeout=5)"
```

L'adresse est privée (`10.0.11.x` ou `10.0.12.x`) et la connexion échoue avec `TimeoutError`.

## 🔍 Vérification

```bash
curl "http://$IP/api/tasks"
aws rds describe-db-instances --db-instance-identifier "lab-$PRENOM-db" \
  --query "DBInstances[0].[PubliclyAccessible,MultiAZ,DBInstanceClass]" --output text
```

> ✅ **Réussi si :** les tâches survivent au remplacement de l'instance, et la base est injoignable depuis votre poste.

## 🧹 Nettoyage

**À la fin de ce lab**, terminez seulement l'instance :

```bash
source ids.sh
echo $INSTANCE
aws ec2 terminate-instances --instance-ids "$INSTANCE"
```

**À la fin du jour 2**, supprimez la base, le subnet group et le rôle :

> ⚠️ **Attention**
>
> La base est supprimée **sans sauvegarde** : les tâches sont perdues. Elle est **facturée tant qu'elle existe**, ne l'oubliez pas. Le script demande de taper `oui`.

```bash
bash supprimer.sh
```

Lancez ce script **avant** `lab03/supprimer.sh` : le VPC ne peut pas être supprimé tant que la base existe.

## 🆘 Si ça bloque

**La page répond mais les tâches non (`503`)** : la base est injoignable ou le rôle est incorrect. Lisez la console de l'instance :

```bash
aws ec2 get-console-output --instance-id "$INSTANCE" --latest --query Output --output text
```

Contrôlez aussi : security group `db` (port 5432 depuis `web`), `bash role.sh`, `DB_ETAT=available`.

**Autres cas**

- `DBInstanceAlreadyExists` : la base existe déjà, passez à l'étape 2.
- `DBSubnetGroupAlreadyExists` : continuez avec `create-db-instance`.
- `Invalid IAM Instance Profile name` : attendez 15 secondes, relancez `run-instances`.
- `DB_ENDPOINT=None` : la base n'est pas encore disponible.
- `/health` ne répond pas : mêmes contrôles qu'au [lab 4](../lab04/README.md) (`http`, IP du poste, user data).
- `'charmap' codec can't encode` : `export AWS_CLI_OUTPUT_ENCODING=UTF-8`.

---

[⬅️ Lab 5](../lab05/README.md) · [🏠 Accueil](../README.md)

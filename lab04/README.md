# 🚀 Lab 4 · TaskBoard sur EC2

[⬅️ Lab 3](../lab03/README.md) · [🏠 Accueil](../README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 40 min | Déployer automatiquement TaskBoard sur une instance, dans votre VPC |

```mermaid
flowchart LR
    U[👤 Votre poste] -->|HTTP 80, votre IP/32| SG[🛡️ SG web]
    subgraph VPC["🏠 Votre VPC · sous-réseau public 1a"]
        SG --> EC2[🖥️ EC2 · service taskboard]
        EC2 --> F[(📄 tasks.json)]
    end
    GH[🐙 GitHub] -.->|git clone au démarrage| EC2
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

| Route | Rôle |
| --- | --- |
| `GET /` | page web : lister et ajouter des tâches |
| `GET /api/tasks`, `POST /api/tasks` | les tâches, en JSON |
| `GET /health` | état de l'application |

## 👣 Étapes

### 1️⃣ Lire le user data

Ouvrez [user-data.sh](user-data.sh) et [app/taskboard.service](app/taskboard.service). Qu'est-ce qui sera installé et lancé ?

### 2️⃣ Lancer l'instance

```bash
INSTANCE=$(aws ec2 run-instances \
  --image-id "$AMI" \
  --instance-type t3.micro \
  --subnet-id "$SUBNET_PUB_A" \
  --security-group-ids "$SG_WEB" \
  --user-data file://user-data.sh \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=lab-$PRENOM-taskboard}]" \
  --query "Instances[0].InstanceId" --output text | tr -d '\r')
echo $INSTANCE
```

### 3️⃣ Attendre et récupérer l'IP publique

```bash
aws ec2 wait instance-running --instance-ids "$INSTANCE"
IP=$(aws ec2 describe-instances --instance-ids "$INSTANCE" \
  --query "Reservations[0].Instances[0].PublicIpAddress" --output text | tr -d '\r')
echo "http://$IP/"
```

### 4️⃣ Tester

L'instance tourne, mais le user data travaille encore (1 à 3 minutes). `curl` réessaie tout seul :

```bash
curl --retry 30 --retry-delay 10 --retry-connrefused --connect-timeout 5 "http://$IP/health"
```

Puis ouvrez `http://<IP>/` dans le navigateur (**http**, pas https).

### 5️⃣ Ajouter une tâche

Ajoutez une tâche dans la page, puis une autre avec l'API :

```bash
curl -X POST "http://$IP/api/tasks" -H "Content-Type: application/json" -d '{"title":"Tester le lab 4"}'
curl "http://$IP/api/tasks"
```

### 6️⃣ Couper le port 80

```bash
aws ec2 revoke-security-group-ingress --group-id "$SG_WEB" --protocol tcp --port 80 --cidr "$MON_IP/32"
curl --connect-timeout 5 "http://$IP/health"
```

Résultat attendu : **timeout**. L'application tourne toujours, mais le security group ne laisse plus passer. Remettez la règle :

```bash
aws ec2 authorize-security-group-ingress --group-id "$SG_WEB" --protocol tcp --port 80 --cidr "$MON_IP/32"
curl --connect-timeout 5 "http://$IP/health"
```

## 🔍 Vérification

```bash
curl "http://$IP/health"
curl "http://$IP/api/tasks"
```

> ✅ **Réussi si :** la page TaskBoard répond depuis votre poste et affiche vos tâches.

## 🧹 Nettoyage

> ⚠️ **Attention**
>
> Terminer l'instance est **définitif** : les tâches enregistrées dessus sont perdues. **Gardez le VPC.**

```bash
source ids.sh
echo $INSTANCE
```

Vérifiez que c'est bien **votre** instance, puis :

```bash
aws ec2 terminate-instances --instance-ids "$INSTANCE"
aws ec2 wait instance-terminated --instance-ids "$INSTANCE"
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

**Autres cas**

- `$'\r': command not found` dans la console : `user-data.sh` a des fins de ligne Windows. Faites `sed -i 's/\r$//' user-data.sh`, terminez l'instance et relancez-en une.
- `'charmap' codec can't encode` : `export AWS_CLI_OUTPUT_ENCODING=UTF-8`, puis relancez la commande.
- Le user data ne s'exécute qu'au **premier** démarrage : après correction, créez une nouvelle instance.
- `InvalidSubnetID.Malformed` ou `None` : `bash rattrapage.sh`, puis `source ids.sh`.
- `InvalidPermission.NotFound` à l'étape 6 : la règle porte une ancienne IP. Voyez-la dans la console (security group `lab-<prenom>-web`).

---

[⬅️ Lab 3](../lab03/README.md) · [🏠 Accueil](../README.md)

# 🖥️ Lab 1 · Une instance EC2, trois outils

[⬅️ Lab 0](../lab00/README.md) · [🏠 Accueil](../README.md) · [Lab 2 ➡️](../lab02/README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 35 min | Créer et observer des serveurs pour TaskBoard avec la console, la CLI et boto3 |

Les trois outils appellent la **même API AWS** :

```mermaid
flowchart LR
    A[🖱️ Console] --> API((API EC2))
    B[⌨️ CLI] --> API
    C[🐍 boto3] --> API
    API --> I[🖥️ Vos instances]
```

## 🏁 Point de départ

À la racine du dépôt :

```bash
source env.sh
cd lab01
```

## 👣 Étapes

### 1️⃣ Créer une instance dans la console

Ouvrez la console depuis le portail SSO, Région **us-east-1 (N. Virginia)**, puis **EC2 > Launch instance** :

| Champ | Valeur |
| --- | --- |
| Name | `lab-<prenom>-console` |
| AMI | Amazon Linux 2023 |
| Instance type | `t3.micro` |
| Key pair | Proceed without a key pair |
| Security group | Select existing > `default` |

### 2️⃣ Créer une instance avec la CLI

D'abord un essai à blanc : `--dry-run` vérifie vos droits sans rien créer.

```bash
aws ec2 run-instances \
  --image-id "$AMI" \
  --instance-type t3.micro \
  --security-groups default \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=lab-$PRENOM-cli}]" \
  --dry-run
```

> ℹ️ **À noter**
>
> Le message `DryRunOperation ... Request would have succeeded` s'affiche comme une erreur, mais c'est le résultat attendu.

La même commande, sans `--dry-run` :

```bash
aws ec2 run-instances \
  --image-id "$AMI" \
  --instance-type t3.micro \
  --security-groups default \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=lab-$PRENOM-cli}]" \
  --query "Instances[0].InstanceId" --output text
```

### 3️⃣ Lister avec la CLI

```bash
aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=lab-$PRENOM-*" \
  --query "Reservations[].Instances[].[InstanceId,State.Name,InstanceType,Tags[?Key=='Name']|[0].Value]" \
  --output table
```

### 4️⃣ Lister avec boto3

Lisez [list_instances.py](list_instances.py), puis lancez-le :

```bash
python list_instances.py
```

## 🔍 Vérification

Comparez la console, le tableau de la CLI et la sortie du script : les deux mêmes identifiants doivent apparaître.

## 🧹 Nettoyage

> ⚠️ **Attention**
>
> Terminer une instance est **définitif**. Récupérez d'abord les identifiants :

```bash
IDS=$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=lab-$PRENOM-*" \
            "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query "Reservations[].Instances[].InstanceId" --output text | tr -d '\r')
echo $IDS
```

Vérifiez la liste : uniquement **vos deux** instances. Puis seulement :

```bash
aws ec2 terminate-instances --instance-ids $IDS
aws ec2 wait instance-terminated --instance-ids $IDS
python list_instances.py
```

> ✅ **Réussi si :** les trois outils ont montré les mêmes instances, et elles sont maintenant à l'état `terminated`.

## 🆘 Si ça bloque

- `VPCIdNotSpecified` ou `No default VPC` : `bash rattrapage.sh`, puis recommencez.
- `InvalidAMIID.Malformed` ou `<inconnu>` : `echo $AMI`, puis relancez `source ../env.sh`.
- La console ne montre pas l'instance de la CLI : vérifiez la Région, puis rafraîchissez.
- Le script n'affiche rien : `echo $PRENOM` doit correspondre au nom de vos instances.
- `No module named 'boto3'` : `python -m pip install boto3`.

---

[⬅️ Lab 0](../lab00/README.md) · [🏠 Accueil](../README.md) · [Lab 2 ➡️](../lab02/README.md)

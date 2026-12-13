# 🔐 Lab 2 · Rôle et policy minimale

[⬅️ Lab 1](../lab01/README.md) · [🏠 Accueil](../README.md) · [Lab 3 ➡️](../lab03/README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 35 min | Donner à un rôle le droit de lire les tâches publiques de TaskBoard, et rien d'autre |

```mermaid
flowchart LR
    U[👤 Vous] -->|sts:AssumeRole| R[🎭 Rôle]
    R -->|✅ lire| P[📂 public/]
    R -.->|⛔ refusé| S[🔒 prive/]
```

## 🏁 Point de départ

À la racine du dépôt :

```bash
source env.sh
cd lab02
```

| Fichier | Contenu |
| --- | --- |
| `data/public/tasks.json` | tâches fictives, lisibles par le rôle |
| `data/prive/secret.txt` | faux secret, interdit au rôle |
| `trust.json` | qui peut endosser le rôle |
| `policy.json` | droits du rôle, à compléter |
| `as_role.sh` | exécute une commande avec les identifiants du rôle |

## 👣 Étapes

### 1️⃣ Créer le bucket et les fichiers

```bash
aws s3 mb "s3://$BUCKET"
aws s3 cp data/public/tasks.json "s3://$BUCKET/public/tasks.json"
aws s3 cp data/prive/secret.txt "s3://$BUCKET/prive/secret.txt"
```

### 2️⃣ Créer un rôle sans aucun droit

La *trust policy* dit **qui** peut endosser le rôle : ici, les identités de votre compte.

```bash
sed "s/__ACCOUNT__/$ACCOUNT/" trust.json > trust.tmp.json
aws iam create-role --role-name "$ROLE" --assume-role-policy-document file://trust.tmp.json
```

Attendez une dizaine de secondes (propagation IAM).

### 3️⃣ Charger as_role

`as_role` demande à STS des identifiants temporaires, puis exécute la commande avec eux.

```bash
source as_role.sh
as_role aws sts get-caller-identity
```

L'`Arn` doit contenir `assumed-role/` suivi du nom de votre rôle.

### 4️⃣ Constater le refus

```bash
as_role aws s3api get-object --bucket "$BUCKET" --key public/tasks.json recu.json
```

Résultat attendu : `AccessDenied`. Lisez le message : qui, quelle action, sur quelle ressource ?

### 5️⃣ Compléter la policy

Ouvrez `policy.json`. Le bloc `ListerPublic` est fourni. Dans `LirePublic`, remplacez les deux `A_COMPLETER` pour autoriser la lecture des objets sous `public/`. Gardez `__BUCKET__` pour le nom du bucket.

<details>
<summary>💡 Solution (essayez d'abord)</summary>

```json
{
  "Sid": "LirePublic",
  "Effect": "Allow",
  "Action": "s3:GetObject",
  "Resource": "arn:aws:s3:::__BUCKET__/public/*"
}
```

</details>

Appliquez la policy, puis attendez une dizaine de secondes :

```bash
sed "s/__BUCKET__/$BUCKET/g" policy.json > policy.tmp.json
aws iam put-role-policy --role-name "$ROLE" --policy-name lab-lire-public \
  --policy-document file://policy.tmp.json
```

## 🔍 Vérification

✅ **Autorisé**

```bash
as_role aws s3 ls "s3://$BUCKET/public/"
as_role aws s3api get-object --bucket "$BUCKET" --key public/tasks.json recu.json
cat recu.json
```

⛔ **Refusé** (`AccessDenied` attendu pour les deux)

```bash
as_role aws s3api get-object --bucket "$BUCKET" --key prive/secret.txt recu.txt
as_role aws s3api delete-object --bucket "$BUCKET" --key public/tasks.json
```

> ✅ **Réussi si :** `public/` est lisible, `prive/` et la suppression sont refusés.

## 🧹 Nettoyage

> ⚠️ **Attention**
>
> Ces commandes suppriment définitivement la policy, le rôle et le bucket. Vérifiez d'abord les noms :

```bash
echo "$ROLE | $BUCKET"
```

```bash
aws iam delete-role-policy --role-name "$ROLE" --policy-name lab-lire-public
aws iam delete-role --role-name "$ROLE"
aws s3 rm "s3://$BUCKET" --recursive
aws s3 rb "s3://$BUCKET"
rm -f recu.json recu.txt trust.tmp.json policy.tmp.json
```

## 🆘 Si ça bloque

- `as_role: command not found` : `source as_role.sh`.
- `AccessDenied` sur `AssumeRole`, juste après la création du rôle : attendez 10 secondes et réessayez.
- `MalformedPolicyDocument` : il reste un `A_COMPLETER`, ou le JSON est cassé (`python -m json.tool policy.tmp.json`).
- Toujours `AccessDenied` sur `public/` : attendez, puis contrôlez `cat policy.tmp.json` (`/public/*` à la fin de la ressource).
- `EntityAlreadyExists` : le rôle existe déjà, passez à l'étape 3.
- `DeleteConflict` : supprimez d'abord la policy (`delete-role-policy`).

---

[⬅️ Lab 1](../lab01/README.md) · [🏠 Accueil](../README.md) · [Lab 3 ➡️](../lab03/README.md)

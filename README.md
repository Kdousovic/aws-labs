<div align="center">

# ☁️ aws-labs

**Formation AWS · Fondamentaux**

Fil rouge : **TaskBoard**, une petite application de suivi de tâches.

</div>

---

## 🗺️ Parcours

| | Lab | Ce que vous apprenez | ⏱️ |
| :---: | --- | --- | :---: |
| 🧰 | [**Lab 0** · Environnement](lab00/README.md) | Se connecter à AWS depuis le terminal | 10 min |
| 🖥️ | [**Lab 1** · EC2, trois outils](lab01/README.md) | Console, CLI et boto3 | 35 min |
| 🔐 | [**Lab 2** · Rôle et policy](lab02/README.md) | Le moindre privilège avec IAM | 35 min |
| 🌐 | [**Lab 3** · Le VPC de TaskBoard](lab03/README.md) | Réseau public, réseau privé, security groups | 55 min |
| 🚀 | [**Lab 4** · TaskBoard sur EC2](lab04/README.md) | User data, Session Manager, rôle d'instance, Patch Manager | 90 min |
| 🔒 | [**Lab 5** · Bucket sécurisé et secret](lab05/README.md) | S3, KMS, Secrets Manager, rôle d'instance | 45 min |
| 🗄️ | [**Lab 6** · Base de données dans le VPC](lab06/README.md) | RDS PostgreSQL privé, TLS | 50 min |
| 🕵️ | [**Lab 7** · Retrouver la panne](lab07/README.md) | ALB, Auto Scaling, CloudWatch Logs, Flow Logs, CloudTrail | 50 min (+ 20) |
| 🎭 | [**Lab 8** · Un rôle pour un pipeline](lab08/README.md) | CloudFormation, OIDC GitHub, change set, drift | 45 min (+ 20) |
| 🚢 | [**Lab 9** · De l'image Docker à EKS](lab09/README.md) | Docker, ECR, Kubernetes sur EKS | 60 min (+ 20) |
| ⚡ | [**Lab 10** · TaskBoard sans serveur](lab10/README.md) | Lambda, API Gateway, S3, journaux, SQS et SNS | 45 min (+ 20) |
| 🔒 | [**Lab 11** · TaskBoard en HTTPS](lab11/README.md) | Route 53, certificat ACM, ALB en HTTPS | 45 min (+ 15) |
| 🛡️ | [**Lab 12** · CloudFront, WAF et un 403](lab12/README.md) | S3 privé, CloudFront OAC, AWS WAF | 45 min (+ 15) |
| 📝 | [**Lab 13** · Résumer des comptes rendus](lab13/README.md) | FSx for Lustre lié à S3, Bedrock | 45 min |

## 📐 Cadre

| | |
| --- | --- |
| **Terminal** | Git Bash sous Windows, AWS CLI v2 |
| **Profil SSO** | `lab` |
| **Région** | `us-east-1` |
| **Compte** | un compte AWS par participant |
| **Nommage** | préfixe `lab-<prenom>-` |

> 📌 **Important**
>
> Données fictives uniquement. Faites le **nettoyage** à la fin de chaque lab (sauf le VPC du lab 3, gardé pour la suite, et la base du lab 6, supprimée à la fin du jour 2).

## 🚀 Démarrer un terminal

À la racine du dépôt, dans chaque nouveau terminal :

```bash
source env.sh
```

✅ La ligne affichée doit commencer par `OK`. Puis allez dans le dossier du lab, par exemple `cd lab01`.

> 💡 **Astuce**
>
> Chaque dossier contient tout son point de départ : un lab non terminé ne bloque pas le suivant.

## Si ça bloque (tous les labs)

| Symptôme | Solution |
| --- | --- |
| `Token has expired` ou `Error loading SSO Token` | `aws sso login --profile lab`, puis `source env.sh` à la racine |
| La ligne commence par `INCOMPLET` | Vérifiez `PRENOM` dans `env.sh` et la connexion SSO |
| Une variable est vide dans une commande | Nouveau terminal : relancez `source env.sh` à la racine |
| Un argument `/...` devient `C:/Program Files/Git/...` | `export MSYS_NO_PATHCONV=1` (déjà fait par `env.sh`) |
| Fichier `/tmp/...` introuvable par la CLI | Utilisez un chemin relatif, aussi avec `file://` |
| `$'\r': command not found` | Le script a des fins de ligne Windows : `sed -i 's/\r$//' fichier.sh` |
| `python3` introuvable | Utilisez `python` |
| Une commande interactive reste figée | Préfixez-la par `winpty` |

## 🎓 Prérequis (formateur)

- Droits des participants : EC2, S3, IAM (dont `iam:PassRole` et `iam:CreateServiceLinkedRole`), STS, lecture SSM, RDS, Secrets Manager, KMS, SSM (Session Manager, Run Command, Patch Manager), CloudTrail (`cloudtrail:LookupEvents`), `iam:CreateRole`, `iam:CreateInstanceProfile`.
- Lab 9 : droits `cloudformation:*`, `eks:*`, `ecr:*` et lecture Elastic Load Balancing , droits EC2/VPC et IAM (`CreateRole`, `AttachRolePolicy`, `PassRole`) ; Docker Desktop et `kubectl` sur les postes ([installation](lab09/README.md)).
- Lab 10 : droits `lambda:*`, `apigateway:*`, `logs:*`, IAM (`CreateRole`, `PassRole`, `PutRolePolicy`) et, pour le bonus, `sqs:*` et `sns:*`.
- Lab 11 : droits `route53:*`, `acm:*`, `elasticloadbalancing:*` et EC2 ; le domaine `taskboards.click` et une zone `<prenom>.taskboards.click` déléguée dans chaque compte.
- Lab 12 : droits `s3:*`, `cloudfront:*` et `wafv2:*`.
- Lab 13 : droits `fsx:*`, `bedrock:InvokeModel`, EC2 (`ModifyVpcAttribute`, groupes de sécurité), IAM (rôle et profil d'instance), SSM (Session Manager, Run Command) et S3. Modèle Bedrock `amazon.nova-lite-v1:0` (variable `MODEL_ID`), activé sans formulaire ; un modèle Anthropic exigerait le formulaire d'usage dans chaque compte. FSx est facturé à l'heure (environ 0,25 $/h).
- Un VPC par défaut en `us-east-1` dans chaque compte (sinon : `lab01/rattrapage.sh`).
- Communiquer aux participants l'URL de démarrage SSO (Région d'IAM Identity Center : `us-east-1`).

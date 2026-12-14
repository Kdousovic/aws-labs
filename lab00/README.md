# 🧰 Lab 0 · Environnement

[🏠 Accueil](../README.md) · [Lab 1 ➡️](../lab01/README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 10 min | Connecter votre terminal à votre compte AWS |

> ℹ️ **À noter**
>
> Les logiciels sont installés **avant** la formation.

```mermaid
flowchart LR
    A[💻 Git Bash] -->|aws sso login| B[🔑 IAM Identity Center]
    B -->|identifiants temporaires| C[☁️ Votre compte AWS]
```

## 📦 Avant la formation

Installez :

1. [Git pour Windows](https://git-scm.com/download/win) (fournit Git Bash).
2. [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html).
3. [Python](https://www.python.org/downloads/windows/) (cochez « Add python.exe to PATH »).
4. [VS Code](https://code.visualstudio.com/), pour lire les README.
5. [Plugin Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html) (lab 4).
6. boto3, dans Git Bash :

```bash
python -m pip install boto3
```

Contrôle :

```bash
git --version
aws --version
session-manager-plugin --version
python --version
python -c "import boto3; print(boto3.__version__)"
```

## 👣 Étapes

### 1️⃣ Configurer le profil SSO

```bash
aws configure sso
```

| Question | Réponse |
| --- | --- |
| SSO session name | `lab` |
| SSO start URL | fournie par le formateur |
| SSO region | fournie par le formateur |
| SSO registration scopes | Entrée (valeur par défaut) |
| Compte et rôle | ceux de la formation (après la page du navigateur) |
| Default client Region | `us-east-1` |
| CLI default output format | `json` |
| Profile name | `lab` |

### 2️⃣ Se connecter

```bash
aws sso login --profile lab
```

### 3️⃣ Cloner le dépôt

```bash
git clone https://github.com/Kdousovic/aws-labs.git
cd aws-labs
```

### 4️⃣ Lire les README dans VS Code

Dans le dossier `aws-labs`, ouvrez VS Code :

```bash
code .
```

- Les README s'ouvrent directement en aperçu. Si vous voyez le texte brut, appuyez sur `Ctrl+Shift+V`.
- Si VS Code demande si vous faites confiance au dossier, répondez oui.
- Si l'aperçu n'a pas le style attendu : `Ctrl+Shift+P` > **Developer: Reload Window**.
- Pour modifier un fichier `.md` (rare) : clic droit > **Open With** > **Text Editor**.

Continuez à taper les commandes dans Git Bash.

### 5️⃣ Créer votre env.sh

```bash
cp env.sh.example env.sh
notepad env.sh
```

Remplacez `<prenom>` par votre prénom (minuscules, sans accent ni espace), enregistrez, puis :

```bash
source env.sh
```

## 🔍 Vérification

```bash
aws sts get-caller-identity
```

> ✅ **Réussi si :** `Account` est le numéro de **votre** compte de formation, et `source env.sh` affiche `OK`.

## 🧹 Nettoyage

Rien à supprimer : ce lab ne crée aucune ressource.

## 🆘 Si ça bloque

- `aws configure sso` reste figé : `winpty aws configure sso`.
- Le navigateur ne s'ouvre pas : copiez l'URL affichée dans le terminal.
- `python` ouvre le Microsoft Store : désactivez l'alias « python.exe » dans Paramètres > Applications > Alias d'exécution d'application.
- `aws: command not found` : fermez puis rouvrez Git Bash après l'installation.
- Autres cas : voir le [README principal](../README.md#si-ça-bloque-tous-les-labs).

---

[🏠 Accueil](../README.md) · [Lab 1 ➡️](../lab01/README.md)

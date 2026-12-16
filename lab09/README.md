# 🚢 Lab 9 · De l'image Docker à EKS

[⬅️ Lab 8](../lab08/README.md) · [🏠 Accueil](../README.md) · [Lab 10 ➡️](../lab10/README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 60 min (+ 20 min facultatives) | Mettre TaskBoard dans une image, la publier dans ECR et la faire tourner sur un cluster Kubernetes (EKS) |

🖱️ = console, pour **observer** · ⌨️ = CLI, pour **créer, modifier, vérifier**. L'outil est indiqué dans chaque titre d'étape.

```mermaid
flowchart LR
    P[💻 Votre poste] -->|docker push| ECR[(📦 ECR)]
    U[👤 Navigateur] -->|HTTP 80, votre IP/32| LB[⚖️ Load balancer]
    subgraph EKS["☸️ Cluster lab-prenom · 2 nœuds, 2 zones"]
        LB --> A[🟦 pod taskboard]
        LB --> B[🟦 pod taskboard]
    end
    ECR -.->|image v1| A
    ECR -.->|image v1| B
```

> ⚠️ **Facturé à l'heure** : le cluster EKS, ses 2 nœuds, le load balancer (et l'instance Docker de secours). Faites le **nettoyage** à la fin , cluster compris.

| Mot | En une phrase |
| --- | --- |
| **image** | l'application et tout ce qu'il lui faut, dans un paquet |
| **pod** | un ou plusieurs conteneurs qui tournent dans le cluster |
| **Deployment** | maintient le nombre de pods demandé |
| **Service** | une adresse stable devant les pods |

| Fichier | Contenu |
| --- | --- |
| `app/taskboard.py`, `Dockerfile` | l'application du lab 4 et la recette de son image |
| `taskboard.yaml` | Deployment (2 réplicas) et Service (load balancer) |
| `eks-cluster.yaml` | le modèle CloudFormation du cluster |
| `ids.sh` | noms, image, zones et votre adresse IP |
| `rattrapage.sh`, `supprimer.sh` | rattraper, nettoyer |
| `demo-pod-identity.sh` | un pod lit un bucket S3 sans clé |

## 🧰 Installer le nécessaire (une seule fois)

Vérifiez d'abord ce que vous avez déjà :

```bash
docker version
kubectl version --client
envsubst --version
```

`envsubst` est fourni avec Git Bash. S'il manque Docker ou `kubectl`, dans **PowerShell en administrateur** :

```powershell
wsl --install
winget install -e --id Docker.DockerDesktop
winget install -e --id Kubernetes.kubectl
```

Puis **redémarrez le poste**, lancez **Docker Desktop** (attendez **Engine running**) et ouvrez un nouveau Git Bash. `docker version` doit afficher une partie `Client` **et** une partie `Server`.

> 💡 Installation impossible sur votre poste : voir **Pas de Docker** dans [Si ça bloque](#-si-ça-bloque).

## 🏁 Point de départ

Docker Desktop doit être démarré. À la racine du dépôt :

```bash
source env.sh
cd lab09
source ids.sh
```

Attendu : `CLUSTER=lab-<prenom> (None)` : le cluster n'existe pas encore.

## 👣 Étapes

### 1️⃣ ⌨️ CLI : lancer la création du cluster

Le modèle [eks-cluster.yaml](eks-cluster.yaml) crée un réseau, le cluster, 2 nœuds sur 2 zones et l'agent Pod Identity.

```bash
aws cloudformation create-stack --stack-name "$STACK" --template-body file://eks-cluster.yaml \
  --capabilities CAPABILITY_NAMED_IAM --parameters "${PARAMS[@]}"
```

La création prend **15 à 20 minutes** : la commande rend la main tout de suite, continuez avec l'étape 2. Vous pouvez suivre dans **CloudFormation > Stacks > `lab-<prenom>-eks` > Events** (🖱️).

### 2️⃣ ⌨️ CLI : construire l'image et la tester sur le poste

Lisez le [Dockerfile](Dockerfile), puis :

```bash
docker build --platform linux/amd64 --provenance=false -t "$IMAGE" .
docker run -d --name taskboard -p 8080:80 "$IMAGE"
curl --retry 5 --retry-all-errors --retry-delay 2 http://localhost:8080/health
docker rm -f taskboard
```

Attendu : `{"status": "ok"}`.

| Partie | Rôle |
| --- | --- |
| `--platform linux/amd64` | même processeur que les nœuds du cluster |
| `--provenance=false` | une image simple, qu'ECR sait analyser |
| `-p 8080:80` | port 8080 du poste vers port 80 du conteneur |

### 3️⃣ ⌨️ CLI : publier l'image dans ECR

```bash
aws ecr create-repository --repository-name "$REPO" --image-scanning-configuration scanOnPush=true
aws ecr get-login-password | docker login --username AWS --password-stdin "$REGISTRE"
docker push "$IMAGE"
```

`$IMAGE` contient l'adresse du registre, le repository et le tag `v1` (`echo $IMAGE`) : l'image a été taguée dès le `build`. Pour taguer une image existante, on utiliserait `docker tag`.

### 4️⃣ 🖱️ Console : l'image et son analyse

**ECR > Repositories > `lab-<prenom>-taskboard`** : repérez le tag `v1`, la taille, puis le résultat de l'analyse (**Vulnerabilities**). Des vulnérabilités viennent souvent de l'image de base, pas de votre code.

### 5️⃣ ⌨️ CLI : se connecter au cluster

Attendez la fin de la création lancée à l'étape 1, puis :

```bash
aws cloudformation wait stack-create-complete --stack-name "$STACK"
aws eks update-kubeconfig --name "$CLUSTER"
kubectl get nodes
```

Attendu : 2 nœuds `Ready`.

### 6️⃣ ⌨️ CLI : déployer

`envsubst` remplace `${IMAGE}` et `${MON_IP}` dans [taskboard.yaml](taskboard.yaml), et `kubectl apply` envoie le résultat au cluster.

```bash
envsubst '$IMAGE $MON_IP' < taskboard.yaml | kubectl apply -f -
kubectl rollout status deployment/taskboard
kubectl get pods
```

Attendu : 2 pods `Running`, `READY 1/1`.

### 7️⃣ 🖱️ Console : les pods et le load balancer

- **EKS > Clusters > `lab-<prenom>` > Resources > Pods** : retrouvez vos 2 pods et leur nœud.
- **EC2 > Load balancers** : le Service l'a créé. Quel est son **type** ? Ses instances sont-elles les nœuds ?

### 8️⃣ ⌨️ CLI : tester l'application

```bash
LB=$(kubectl get service taskboard -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "http://$LB/"
curl --retry 30 --retry-delay 10 --retry-all-errors --connect-timeout 5 "http://$LB/health"
```

L'adresse met **quelques minutes** à répondre : `curl` réessaie tout seul. Ouvrez-la ensuite dans le navigateur (**http**).

> ℹ️ Une tâche ajoutée peut disparaître puis réapparaître : chaque pod garde ses propres tâches. Ce n'est pas une panne.

### 9️⃣ ⌨️ CLI : supprimer un pod

```bash
POD=$(kubectl get pods -l app=taskboard -o jsonpath='{.items[0].metadata.name}')
kubectl delete pod "$POD"
kubectl get pods
```

Un **nouveau** pod apparaît (autre nom, âge récent) : le Deployment veut toujours 2 pods.

### 🔟 ⌨️ CLI : lire S3 depuis un pod, sans aucune clé

Lisez [demo-pod-identity.sh](demo-pod-identity.sh), puis :

```bash
bash demo-pod-identity.sh
```

| Ce que crée le script | Rôle |
| --- | --- |
| un bucket et un fichier | la donnée à lire |
| un rôle IAM, principal `pods.eks.amazonaws.com` | les droits : lire ce bucket |
| un *service account* `demo-s3` | l'identité du pod dans Kubernetes |
| une association **Pod Identity** | relie le service account au rôle |

Le pod affiche le contenu du fichier : aucune clé n'est écrite nulle part. L'ancienne méthode, **IRSA**, fait la même chose avec un fournisseur OIDC par cluster et une annotation sur le service account.

## 🔍 Vérification

```bash
curl "http://$LB/health"
kubectl get pods
kubectl get deployment taskboard -o jsonpath='{.spec.template.spec.containers[0].image}'; echo
```

> ✅ **Réussi si :** la page répond depuis le cluster avec l'image d'ECR, et un pod supprimé est recréé.

## 🚀 Pour aller plus loin (facultatif, ~20 min)

### A. ⌨️ CLI : passer à 4 réplicas

```bash
kubectl scale deployment taskboard --replicas=4
kubectl get pods -o wide
```

Comment les pods se répartissent-ils entre les nœuds (colonne `NODE`) ?

### B. ⌨️ CLI : mise à jour progressive, puis retour arrière

```bash
sed -i 's|<h1>TaskBoard</h1>|<h1>TaskBoard v2</h1>|' app/taskboard.py
docker build --platform linux/amd64 --provenance=false -t "$REGISTRE/$REPO:v2" .
docker push "$REGISTRE/$REPO:v2"
kubectl set image deployment/taskboard taskboard="$REGISTRE/$REPO:v2"
kubectl rollout status deployment/taskboard
```

Rafraîchissez la page : le titre est **TaskBoard v2**. Les pods ont été remplacés petit à petit. Puis revenez en arrière :

```bash
kubectl rollout undo deployment/taskboard
kubectl rollout status deployment/taskboard
sed -i 's|<h1>TaskBoard v2</h1>|<h1>TaskBoard</h1>|' app/taskboard.py
```

> ✅ **Réussi si :** la v2 a été visible, puis la page est revenue à la v1.

## 🧹 Nettoyage

```bash
bash supprimer.sh
```

Le script supprime les ressources de l'étape 🔟, fait `kubectl delete -f taskboard.yaml` (ce qui supprime le **load balancer**), supprime le repository ECR avec `--force` (et l'instance Docker si vous l'avez créée), puis supprime le **cluster** (environ 15 minutes).

> 📌 **Important**
>
> Ne fermez pas le terminal avant `Terminé.` : le cluster est facturé à l'heure.

## 🆘 Si ça bloque

- `error during connect` ou `Cannot connect to the Docker daemon` : démarrez Docker Desktop.
- `port is already allocated` ou `name is already in use` : `docker rm -f taskboard`, ou utilisez `-p 8081:80`.
- `denied: Your authorization token has expired` : relancez `docker login` (étape 3).
- `RepositoryAlreadyExistsException` : le repository existe, passez à la suite.
- La pile est en `ROLLBACK_COMPLETE` : lisez la cause dans **Events**, puis `aws cloudformation delete-stack --stack-name "$STACK"` et relancez l'étape 1.
- `AlreadyExistsException` à l'étape 1 : la pile existe, passez à la suite.
- `You must be logged in to the server` ou `Unauthorized` : seul le rôle qui a créé le cluster y a accès. Vérifiez `AWS_PROFILE` (`source env.sh`).
- Pod en `ImagePullBackOff` : `kubectl describe pod <nom>`. L'image a-t-elle été poussée ? Avez-vous fait `source ids.sh` avant `envsubst` ?
- `LB` est vide : le load balancer n'est pas encore créé ; `kubectl describe service taskboard`.
- La page ne répond pas : attendez 5 minutes. Si votre IP a changé : `source ids.sh`, puis relancez la commande `envsubst` de l'étape 6.
- En retard : `bash rattrapage.sh`.

**Pas de Docker sur le poste** : installez le [plugin Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html), puis créez le repository depuis votre poste (l'instance n'en a pas le droit), lancez l'instance et ouvrez la session affichée :

```bash
aws ecr create-repository --repository-name "$REPO" --image-scanning-configuration scanOnPush=true
bash docker-ec2.sh
```

Dans l'instance (remplacez `<prenom>` ; si le dossier n'existe pas encore, attendez 1 minute) :

```bash
cd /opt/aws-labs/lab09
REPO=lab-<prenom>-taskboard
REGISTRE=$(aws sts get-caller-identity --query Account --output text).dkr.ecr.us-east-1.amazonaws.com
sudo docker build -t "$REGISTRE/$REPO:v1" .
sudo docker run -d --name taskboard -p 8080:80 "$REGISTRE/$REPO:v1"
sleep 3; curl http://localhost:8080/health
aws ecr get-login-password --region us-east-1 | sudo docker login --username AWS --password-stdin "$REGISTRE"
sudo docker push "$REGISTRE/$REPO:v1"
exit
```

Reprenez ensuite à l'étape 4 sur votre poste.

---

[⬅️ Lab 8](../lab08/README.md) · [🏠 Accueil](../README.md) · [Lab 10 ➡️](../lab10/README.md)

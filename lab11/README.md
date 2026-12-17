# 🔒 Lab 11 · TaskBoard en HTTPS sur votre domaine

[⬅️ Lab 10](../lab10/README.md) · [🏠 Accueil](../README.md) · [Lab 12 ➡️](../lab12/README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 45 min (+ 15 min facultatives) | Publier TaskBoard sur `https://app.<prenom>.taskboards.click`, avec un certificat valide |

🖱️ = console, pour **observer** · ⌨️ = CLI, pour **créer, modifier, vérifier**.

```mermaid
flowchart LR
    N[💻 Navigateur] -->|1. quelle adresse ?| R[📒 Route 53]
    N -->|2. HTTPS 443| ALB[⚖️ ALB]
    N -.->|HTTP 80 : 301 vers HTTPS| ALB
    ACM[📜 ACM · certificat] --- ALB
    ALB -->|HTTP 80| A[🖥️ TaskBoard A]
    ALB -->|HTTP 80| B[🖥️ TaskBoard B]
```

| Brique | En une phrase |
| --- | --- |
| **Zone DNS** | la liste des enregistrements de votre domaine `<prenom>.taskboards.click` |
| **Alias** | un nom qui pointe vers l'ALB, même si ses adresses changent |
| **ACM** | délivre et renouvelle gratuitement le certificat |
| **Listener** | ce que l'ALB fait sur un port : transmettre ou rediriger |

Le formateur a déjà créé le domaine `taskboards.click` et votre zone `<prenom>.taskboards.click`. **Ne les supprimez pas.**

> 💰 **L'ALB et les deux instances sont facturés à l'heure.** Faites le **nettoyage** à la fin.

## 🏁 Point de départ

Le VPC du lab 3 doit exister. Votre `env.sh` doit contenir ces trois lignes, sous `PRENOM` (voir `env.sh.example`) :

```bash
export DOMAINE=taskboards.click
export SOUS="${PRENOM}.${DOMAINE}"
export NOM="app.${SOUS}"
```

Puis, à la racine du dépôt :

```bash
source env.sh
cd lab11
source ids.sh
```

Vous ne tapez aucun nom de domaine : les commandes utilisent `$SOUS` et `$NOM`. Dans un nouveau terminal, refaites ces trois lignes.

> ⚠️ **Ne testez pas le nom `app.<prenom>.taskboards.click` avant l'étape 3** (ni `curl`, ni navigateur, ni `nslookup`) : une réponse « n'existe pas » peut rester en mémoire plusieurs minutes.

## 👣 Étapes

### 1️⃣ ⌨️ CLI + 🖱️ Console : recréer l'environnement web

```bash
bash preparer.sh
source ids.sh
```

Environ 3 minutes. Le script [preparer.sh](preparer.sh) crée, dans le VPC du lab 3 :

| Ressource | Rôle |
| --- | --- |
| Security group `lab-<prenom>-alb` | entrée 80 et 443 depuis Internet |
| Security group `lab-<prenom>-app` | entrée 80 depuis l'ALB seulement |
| Deux instances TaskBoard | une par sous-réseau public |
| Target group + ALB + listener 80 | répartit les requêtes entre les deux instances |

Testez :

```bash
curl "http://$ALB_DNS/health"
```

Attendu : `{"status": "ok"}`.

🖱️ **EC2 > Load balancers** : `lab-<prenom>-alb` est **Active**. **EC2 > Target groups > `lab-<prenom>-tg`** : deux cibles **healthy**.

### 2️⃣ 🖱️ Console + ⌨️ CLI : découvrir votre zone

> 💡 **Zone et délégation** : une zone est la liste des enregistrements d'un domaine. La zone parente `taskboards.click` renvoie vers la vôtre : c'est la délégation.

🖱️ **Route 53 > Hosted zones > `<prenom>.taskboards.click`** : deux enregistrements, **NS** (les serveurs qui répondent pour la zone) et **SOA** (la fiche de la zone).

```bash
nslookup -type=NS $SOUS
```

Attendu : **4** serveurs de noms, les mêmes que dans la console. La mention « Réponse ne faisant pas autorité » est normale.

### 3️⃣ 🖱️ Console : donner un nom à l'ALB

> 💡 **Alias** : l'ALB n'a pas d'adresse IP fixe. L'alias, propre à Route 53, le suit tout seul.

**Route 53 > Hosted zones > `<prenom>.taskboards.click` > Create record** :

1. **Record name** : `app`.
2. **Record type** : `A`.
3. Activez **Alias**.
4. **Route traffic to** : **Alias to Application and Classic Load Balancer**, **US East (N. Virginia)**, puis `lab-<prenom>-alb` (affiché avec le préfixe `dualstack.`).
5. Désactivez **Evaluate target health**.
6. **Create records**, puis attendez 1 minute avant de tester.

> En cas de blocage avec la console : `bash alias.sh` ([alias.sh](alias.sh)) crée le même enregistrement.

Testez :

```bash
curl -s "http://$NOM" | grep TaskBoard
```

Attendu : des lignes HTML qui contiennent `TaskBoard`.

### 4️⃣ ⌨️ CLI + 🖱️ Console : obtenir un certificat

> 💡 **Certificat** : il prouve que le serveur est bien `app.<prenom>.taskboards.click` et permet de chiffrer (TLS). **ACM** le délivre gratuitement et le renouvelle.

Demandez le certificat, **une seule fois** (chaque exécution en crée un nouveau) :

```bash
CERT_ARN=$(aws acm request-certificate --domain-name "$NOM" --validation-method DNS \
  --query CertificateArn --output text | tr -d '\r')
echo "$CERT_ARN"
```

Attendu : un identifiant qui commence par `arn:aws:acm:us-east-1:`. `--validation-method DNS` : la preuve se fera par un enregistrement dans votre zone.

> En cas de blocage : `bash certificat.sh` ([certificat.sh](certificat.sh)) demande le certificat, puis faites `source ids.sh`.

🖱️ **Certificate Manager** (région **us-east-1**) : ouvrez le certificat de `app.<prenom>.taskboards.click`. État : **En attente de validation**. Cliquez **Créer les enregistrements dans Route 53**, puis **Créer**.

Vous prouvez ainsi que le domaine est à vous : ACM demande un enregistrement précis, et vous seul pouvez l'écrire dans la zone.

```bash
aws acm wait certificate-validated --certificate-arn "$CERT_ARN"
```

C'est la seule étape qui attend : en général 1 à 5 minutes. La commande n'affiche rien quand c'est fini. Rafraîchissez la console : état **Émis**.

### 5️⃣ ⌨️ CLI + 🖱️ Navigateur : ouvrir le HTTPS

> 💡 **Listener** : ce que l'ALB fait des requêtes reçues sur un port.

Ajoutez le listener HTTPS à l'ALB :

```bash
source ids.sh
aws elbv2 create-listener --load-balancer-arn "$ALB_ARN" --protocol HTTPS --port 443 \
  --certificates "CertificateArn=$CERT_ARN" --ssl-policy ELBSecurityPolicy-TLS13-1-2-2021-06 \
  --default-actions "Type=forward,TargetGroupArn=$TG_ARN"
```

| Option | Sens |
| --- | --- |
| `--protocol HTTPS --port 443` | l'ALB écoute en HTTPS |
| `--certificates` | votre certificat |
| `--ssl-policy` | les versions de TLS acceptées (1.2 et 1.3) |
| `--default-actions` | transmettre au même target group ; l'ALB parle en HTTP aux instances |

> En cas de blocage : `bash https.sh` ([https.sh](https.sh)) crée le même listener.

La commande affiche le listener créé. Attendez **30 secondes**, puis testez :

```bash
curl -si "https://$NOM" | head -n 1
```

Attendu : `HTTP/1.1 200 OK`.

> `curl -I` renverrait ici `501` : il envoie une requête `HEAD`, que TaskBoard ne sait pas traiter.

🖱️ Ouvrez `https://app.<prenom>.taskboards.click` dans le navigateur : le **cadenas** s'affiche. Cliquez dessus pour voir le certificat (nom, émetteur Amazon, dates).

### 6️⃣ ⌨️ CLI : rediriger le HTTP

> 💡 **301** : redirection permanente. Le port 80 reste ouvert pour ceux qui tapent l'adresse sans `https://`.

Le listener du port 80 ne transmet plus aux instances : il répond **301** vers le HTTPS.

```bash
source ids.sh
aws elbv2 modify-listener --listener-arn "$LISTENER_HTTP" --default-actions \
  '[{"Type":"redirect","RedirectConfig":{"Protocol":"HTTPS","Port":"443","StatusCode":"HTTP_301"}}]'
```

> En cas de blocage : `bash redirection.sh` ([redirection.sh](redirection.sh)) fait la même modification.

Attendez **30 secondes**, puis testez :

```bash
curl -I "http://$NOM"
```

Attendu : `HTTP/1.1 301 Moved Permanently` et `Location: https://app.<prenom>.taskboards.click:443/`.

> ✅ **Réussi si :** `https://app.<prenom>.taskboards.click` affiche TaskBoard avec un certificat valide, et le HTTP est redirigé vers le HTTPS.

## 🚀 Pour aller plus loin (facultatif, 15 min) : diagnostiquer une panne HTTPS

```bash
bash casse.sh
```

> ⚠️ **Ne lisez pas** `casse.sh` avant d'avoir trouvé la cause.

```bash
curl -I --max-time 10 "https://$NOM"
```

Attendu : après 10 secondes, `Connection timed out`.

Vérifiez dans cet ordre, et arrêtez-vous à la première anomalie :

| # | Question | Vérification |
| --- | --- | --- |
| 1 | Le nom se résout-il ? | ⌨️ `nslookup $NOM` |
| 2 | Le certificat est-il **Émis** ? | 🖱️ Certificate Manager |
| 3 | Le listener 443 existe-t-il ? | 🖱️ EC2 > Load balancers > **Listeners** |
| 4 | Le port 443 est-il autorisé ? | 🖱️ Security group de l'ALB > **Inbound rules** |

Nommez la cause, puis corrigez et vérifiez :

```bash
bash repare.sh
curl -si --max-time 10 "https://$NOM" | head -n 1
```

> ✅ **Réussi si :** le HTTPS répond de nouveau et vous avez nommé la cause.

### Option, si le temps le permet : un endpoint S3

Il permet aux sous-réseaux **privés** de joindre S3 sans passer par Internet. Gratuit.

🖱️ **VPC > Endpoints > Create endpoint** :

1. Name tag : `lab-<prenom>-s3` (le nettoyage le retrouve par ce nom).
2. Service : `com.amazonaws.us-east-1.s3`, de type **Gateway**.
3. VPC : `lab-<prenom>-vpc`.
4. Route tables : `lab-<prenom>-rt-private`.
5. **Create endpoint**.

🖱️ **VPC > Route tables > `lab-<prenom>-rt-private` > Routes** : une route est apparue, destination `pl-...` (les adresses de S3), cible `vpce-...`.

## 🧹 Nettoyage

```bash
bash supprimer.sh
```

Environ 2 minutes. Il supprime les enregistrements `app` et de validation, les listeners, l'ALB, le target group, les instances, les security groups, le certificat et l'endpoint S3. Il peut être relancé sans erreur. **La zone et le VPC restent.**

## 🆘 Si ça bloque

- **En retard** : `bash rattrapage.sh` fait les étapes 1 à 6 (environ 10 minutes).
- `VPC du lab 3 introuvable` : `bash ../lab07/reseau.sh`, puis relancez.
- `Zone ... introuvable` : vérifiez `PRENOM`, puis prévenez le formateur.
- Cibles pas saines : attendez 2 minutes, puis relancez `bash preparer.sh`.
- Une variable est vide (`$ALB_DNS`, `$CERT_ARN`) : `source ids.sh`.
- `Could not resolve host` sur `app.<prenom>.taskboards.click` : `ipconfig //flushdns`, puis attendez 5 minutes.
- Certificat toujours en attente après 10 minutes : vérifiez qu'un enregistrement **CNAME** est dans votre zone (bouton de l'étape 4).
- `Could not connect` juste après l'étape 5 : attendez 30 secondes.
- `ResourceInUseException` sur le certificat : un listener l'utilise encore, relancez `bash supprimer.sh`.

---

[⬅️ Lab 10](../lab10/README.md) · [🏠 Accueil](../README.md) · [Lab 12 ➡️](../lab12/README.md)

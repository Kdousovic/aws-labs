# 🛡️ Lab 12 · CloudFront, WAF et un 403

[⬅️ Lab 11](../lab11/README.md) · [🏠 Accueil](../README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 45 min (+ 15 min facultatives) | Publier une page depuis un bucket privé, puis savoir **qui** répond `403` |

🖱️ = console · ⌨️ = CLI. Ici, **vous tapez vous-même les commandes**.

```mermaid
flowchart LR
    C[💻 curl] -->|HTTPS| W[🛡️ AWS WAF]
    W --> CF[🌍 CloudFront · cache]
    CF -->|OAC| S3[(🪣 S3 privé · index.html)]
```

> 💰 **Les ressources WAF sont facturées à l'heure.** Faites le **nettoyage** à la fin.

## 🏁 Point de départ

À la racine du dépôt :

```bash
source env.sh
cd lab12
source ids.sh
```

Les commandes se copient **telles quelles**. Dans un nouveau terminal, refaites ces trois lignes.

## 👣 Étapes

### 1️⃣ ⌨️ CLI : créer le bucket privé et y copier la page

```bash
aws s3api create-bucket --bucket "$BUCKET_SITE"
```

Crée le bucket. Il est privé par défaut.

```bash
aws s3 cp site/index.html "s3://$BUCKET_SITE/index.html"
aws s3 ls "s3://$BUCKET_SITE/"
```

Copie la page, puis liste le bucket. Attendu : une ligne qui finit par `index.html`.

### 2️⃣ 🖱️ Console : créer la distribution CloudFront

> 💡 **CloudFront** : un cache proche des utilisateurs. **OAC** (*Origin Access Control*) : CloudFront signe ses requêtes vers S3, pour que le bucket reste privé.

**CloudFront > Distributions > Create distribution** :

1. Si un **forfait** (*plan*) est proposé : choisissez **Pay as you go**.
2. **Distribution name** : `lab-<prenom>-cdn`, type **Single website or app**.
3. **Origin type** : **Amazon S3**, puis choisissez `lab-<prenom>-site-...` avec **Browse S3**.
4. **Settings** : laissez **Allow private S3 bucket access to CloudFront** coché (c'est lui qui crée l'**OAC**) et les réglages **recommended**.
5. **Web Application Firewall** : **Do not enable security protections**.
6. **Create distribution**.
7. Onglet **General > Settings > Edit** : **Default root object** = `index.html`, puis **Save changes**.

> ⚠️ Le forfait gratuit empêche de retirer le web ACL et de supprimer la distribution : prenez bien **Pay as you go**.

🖱️ Onglet **Origins** : l'origine S3 utilise un **Origin access control**. Onglet **Security > Origin access** : il y est listé.

Attendu : la distribution est en **Deploying**. **Pendant l'attente, faites l'étape 5.**

### 3️⃣ ⌨️ CLI : premier essai

CloudFront a aussi écrit une policy sur votre bucket. Pour comprendre à quoi elle sert, **retirez-la** :

```bash
source ids.sh
aws s3api delete-bucket-policy --bucket "$BUCKET_SITE"
aws s3api get-bucket-policy --bucket "$BUCKET_SITE"
```

`source ids.sh` retrouve `DIST_ID` et le domaine `CF`. La 3ᵉ commande doit répondre `NoSuchBucketPolicy` : le bucket n'a plus de policy. Puis attendez la fin du déploiement :

```bash
aws cloudfront wait distribution-deployed --id "$DIST_ID"
```

Premier essai :

```bash
curl -4 -i "https://$CF/"
```

`-4` force l'IPv4, `-i` affiche le code HTTP. Attendu : **403 n°1**, avec `<Code>AccessDenied</Code>`. S3 refuse : aucune policy ne l'autorise à répondre à CloudFront.

### 4️⃣ ⌨️ CLI : écrire la policy du bucket

Complétez le modèle [policy.json.modele](policy.json.modele) :

```bash
sed -e "s/BUCKET/$BUCKET_SITE/" -e "s/ACCOUNT/$ACCOUNT/" -e "s/DIST_ID/$DIST_ID/" policy.json.modele > policy.json
cat policy.json
```

`sed` remplace les trois mots en majuscules par vos valeurs.

| Ligne | Sens |
| --- | --- |
| `Principal` : `cloudfront.amazonaws.com` | le service CloudFront |
| `Action` : `s3:GetObject` | lire un fichier, rien d'autre |
| `Condition` : `AWS:SourceArn` | seulement **votre** distribution |

```bash
aws s3api put-bucket-policy --bucket "$BUCKET_SITE" --policy file://policy.json
```

Attache la policy au bucket. Attendez 15 secondes (CloudFront garde un instant l'erreur en cache), puis **deux fois** :

```bash
curl -4 -i "https://$CF/"
```

Attendu : **200** et la page TaskBoard. Au 2ᵉ appel : `X-Cache: Hit from cloudfront` (réponse servie par le cache).

### 5️⃣ ⌨️ CLI : créer un IP Set avec votre adresse

> 💡 **IP Set** : une liste d'adresses, que les règles WAF utilisent. `/32` = une seule adresse.

```bash
MON_IP=$(curl -4 -s https://checkip.amazonaws.com | tr -d '\r')
echo "$MON_IP"
```

Votre adresse publique.

```bash
aws wafv2 create-ip-set --name "$IPSET_NOM" --scope CLOUDFRONT --region us-east-1 \
  --ip-address-version IPV4 --addresses "$MON_IP/32"
```

`--scope CLOUDFRONT` : liste utilisable avec CloudFront (toujours en `us-east-1`).

```bash
aws wafv2 list-ip-sets --scope CLOUDFRONT --region us-east-1 --query "IPSets[].Name"
```

Attendu : `lab-<prenom>-ipset` dans la liste.

### 6️⃣ 🖱️ Console : créer le web ACL

> 💡 **Web ACL** : les règles WAF appliquées à chaque requête, avec une action par défaut. La nouvelle console l'appelle **protection pack**.

Ouvrez **WAF & Shield**, puis **Add protection pack (web ACL)** :

1. **Tell us about your app** : choisissez n'importe quelle catégorie (par exemple **Content & publishing systems**). Cet écran ne sert qu'à recommander des protections.
2. **Add resources** : **Amazon CloudFront distributions**, puis votre distribution.
3. **Choose initial protections** : **You build it** (pas de règles managées, elles sont payantes).
4. Nom : `lab-<prenom>-acl`.
5. Ajoutez une **règle personnalisée** de type **IP set** : nom `bloquer-ip`, votre IP Set `lab-<prenom>-ipset`, action **Block**.
6. Action par défaut : **Allow**.
7. Gardez le reste, puis créez le protection pack.

> L'ancienne console s'appelle **Create web ACL** : mêmes réglages (type **Amazon CloudFront distributions**, règle **IP set** en **Block**, **Default action** = **Allow**).

Attendu : la règle `bloquer-ip` est visible, et la distribution figure dans les ressources associées.

### 7️⃣ ⌨️ CLI + 🖱️ Console : le second 403

Attendez 1 minute, puis :

```bash
curl -4 -i "https://$CF/"
```

Attendu : **403 n°2**, avec `Request blocked`. La page était en cache, mais WAF passe **avant** le cache.

🖱️ Dans le web ACL, **Sampled requests** (vue d'ensemble du trafic) : votre requête apparaît avec la règle `bloquer-ip`.

**Notez qui a produit chaque 403 :**

| | Indice dans la réponse | Qui a refusé ? |
| --- | --- | --- |
| 403 n°1 | `AccessDenied`, en XML | ? |
| 403 n°2 | `Request blocked`, page CloudFront | ? |

### 8️⃣ ⌨️ CLI : lever le blocage

```bash
source ids.sh
aws wafv2 get-ip-set --name "$IPSET_NOM" --id "$IPSET_ID" --scope CLOUDFRONT --region us-east-1
```

Affiche l'IP Set et son `LockToken` : un jeton qui évite d'écraser la modification de quelqu'un d'autre.

```bash
JETON=$(aws wafv2 get-ip-set --name "$IPSET_NOM" --id "$IPSET_ID" --scope CLOUDFRONT --region us-east-1 \
  --query LockToken --output text | tr -d '\r')
aws wafv2 update-ip-set --name "$IPSET_NOM" --id "$IPSET_ID" --scope CLOUDFRONT --region us-east-1 \
  --addresses 192.0.2.1/32 --lock-token "$JETON"
```

Remplace votre adresse par une adresse réservée aux exemples, que personne n'utilise. Attendez 1 minute :

```bash
curl -4 -i "https://$CF/"
```

Attendu : de nouveau **200**.

> ✅ **Réussi si :** vous obtenez un 200 servi par le cache, puis un 403 du WAF, puis vous le levez, et vous savez dire qui a produit chaque 403.

## 🚀 Pour aller plus loin (facultatif, 15 min) : limiter le débit

> 💡 **Règle rate-based** : elle bloque une adresse qui envoie trop de requêtes pendant une fenêtre de temps.

🖱️ Dans le web ACL, ajoutez une règle **Rate-based rule** : nom `limite`, limite **10**, fenêtre **1 minute**, action **Block**.

⌨️ Attendez 1 minute, puis envoyez une rafale :

```bash
for i in $(seq 1 40); do curl -4 -s -o nul -w "%{http_code} " "https://$CF/"; done; echo
```

`-o nul` jette le contenu, `-w` n'affiche que le code. Attendu : des `200`, puis des `403`. WAF compte avec un léger retard : si vous n'avez que des `200`, relancez la rafale.

## 🧹 Nettoyage

```bash
bash supprimer.sh
```

Il retire le web ACL, supprime web ACL et IP Set, désactive puis supprime la distribution, l'OAC et le bucket. Compter 5 à 10 minutes. Il peut être relancé sans erreur.

## 🆘 Si ça bloque

- **En retard** : `bash rattrapage.sh` fait les étapes 1 à 6.
- `DIST_ID=None` : la distribution n'utilise pas votre bucket, ou n'est pas créée. Vérifiez l'origine.
- 200 à l'étape 3 : la policy est encore là. Refaites `aws s3api delete-bucket-policy --bucket "$BUCKET_SITE"`, puis `aws cloudfront create-invalidation --distribution-id "$DIST_ID" --paths "/*"`.
- 403 après l'étape 4 : vérifiez `cat policy.json`, attendez 1 minute. L'origine doit utiliser l'OAC.
- `AccessDenied` sur `/` mais pas sur `/index.html` : **Default root object** manque (étape 2).
- Pas de 403 à l'étape 7 : attendez 2 minutes ; vérifiez l'association et que l'IP Set contient votre adresse (`curl -4 https://checkip.amazonaws.com`).
- `WAFDuplicateItemException` : c'est déjà créé, passez à la suite.
- `WAFOptimisticLockException` : reprenez le jeton (`JETON=...`) et relancez.
- Nettoyage refusé à cause d'un forfait : dans la distribution, résiliez le forfait, puis relancez `bash supprimer.sh`.

---

[⬅️ Lab 11](../lab11/README.md) · [🏠 Accueil](../README.md)

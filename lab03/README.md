# 🌐 Lab 3 · Le VPC de TaskBoard

[⬅️ Lab 2](../lab02/README.md) · [🏠 Accueil](../README.md) · [Lab 4 ➡️](../lab04/README.md)

| ⏱️ Durée | 🎯 Objectif |
| :---: | --- |
| 55 min | Construire le réseau de TaskBoard : une partie publique et une partie privée |

```mermaid
flowchart TB
    I((🌍 Internet)) <--> IGW[🚪 Internet gateway]
    subgraph VPC["🏠 VPC 10.0.0.0/16"]
        subgraph PUB["Sous-réseaux publics"]
            P1[10.0.1.0/24 · 1a]
            P2[10.0.2.0/24 · 1b]
        end
        subgraph PRIV["Sous-réseaux privés"]
            S1[10.0.11.0/24 · 1a]
            S2[10.0.12.0/24 · 1b]
        end
    end
    IGW <-->|table publique : 0.0.0.0/0| PUB
    PUB <-->|route locale| PRIV
```

## 🏁 Point de départ

À la racine du dépôt :

```bash
source env.sh
cd lab03
```

> ℹ️ **À noter**
>
> Ce lab enregistre des identifiants dans des variables. Si vous ouvrez un nouveau terminal, relancez `source env.sh` à la racine, puis `source ids.sh` dans `lab03` : les ressources sont retrouvées par leur tag `Name`.
>
> Ne lancez chaque commande de création qu'**une seule fois** : une seconde exécution crée un doublon.

## 👣 Étapes

### 1️⃣ Créer le VPC

```bash
VPC=$(aws ec2 create-vpc --cidr-block 10.0.0.0/16 \
  --tag-specifications "ResourceType=vpc,Tags=[{Key=Name,Value=lab-$PRENOM-vpc}]" \
  --query Vpc.VpcId --output text | tr -d '\r')
echo $VPC
```

### 2️⃣ Créer les quatre sous-réseaux

```bash
SUBNET_PUB_A=$(aws ec2 create-subnet --vpc-id "$VPC" --cidr-block 10.0.1.0/24 --availability-zone us-east-1a \
  --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=lab-$PRENOM-public-1a}]" \
  --query Subnet.SubnetId --output text | tr -d '\r')

SUBNET_PUB_B=$(aws ec2 create-subnet --vpc-id "$VPC" --cidr-block 10.0.2.0/24 --availability-zone us-east-1b \
  --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=lab-$PRENOM-public-1b}]" \
  --query Subnet.SubnetId --output text | tr -d '\r')

SUBNET_PRIV_A=$(aws ec2 create-subnet --vpc-id "$VPC" --cidr-block 10.0.11.0/24 --availability-zone us-east-1a \
  --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=lab-$PRENOM-private-1a}]" \
  --query Subnet.SubnetId --output text | tr -d '\r')

SUBNET_PRIV_B=$(aws ec2 create-subnet --vpc-id "$VPC" --cidr-block 10.0.12.0/24 --availability-zone us-east-1b \
  --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=lab-$PRENOM-private-1b}]" \
  --query Subnet.SubnetId --output text | tr -d '\r')
```

Dans les sous-réseaux publics, les instances reçoivent automatiquement une IP publique :

```bash
aws ec2 modify-subnet-attribute --subnet-id "$SUBNET_PUB_A" --map-public-ip-on-launch
aws ec2 modify-subnet-attribute --subnet-id "$SUBNET_PUB_B" --map-public-ip-on-launch
```

### 3️⃣ Créer l'internet gateway

C'est la porte du VPC vers Internet.

```bash
IGW=$(aws ec2 create-internet-gateway \
  --tag-specifications "ResourceType=internet-gateway,Tags=[{Key=Name,Value=lab-$PRENOM-igw}]" \
  --query InternetGateway.InternetGatewayId --output text | tr -d '\r')

aws ec2 attach-internet-gateway --internet-gateway-id "$IGW" --vpc-id "$VPC"
```

### 4️⃣ Créer les tables de routage

Table **publique** : tout ce qui sort du VPC (`0.0.0.0/0`) passe par l'internet gateway.

```bash
RT_PUBLIC=$(aws ec2 create-route-table --vpc-id "$VPC" \
  --tag-specifications "ResourceType=route-table,Tags=[{Key=Name,Value=lab-$PRENOM-rt-public}]" \
  --query RouteTable.RouteTableId --output text | tr -d '\r')

aws ec2 create-route --route-table-id "$RT_PUBLIC" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW"
aws ec2 associate-route-table --route-table-id "$RT_PUBLIC" --subnet-id "$SUBNET_PUB_A"
aws ec2 associate-route-table --route-table-id "$RT_PUBLIC" --subnet-id "$SUBNET_PUB_B"
```

Table **privée** : aucune route à ajouter, seule la route locale existe.

```bash
RT_PRIVEE=$(aws ec2 create-route-table --vpc-id "$VPC" \
  --tag-specifications "ResourceType=route-table,Tags=[{Key=Name,Value=lab-$PRENOM-rt-private}]" \
  --query RouteTable.RouteTableId --output text | tr -d '\r')

aws ec2 associate-route-table --route-table-id "$RT_PRIVEE" --subnet-id "$SUBNET_PRIV_A"
aws ec2 associate-route-table --route-table-id "$RT_PRIVEE" --subnet-id "$SUBNET_PRIV_B"
```

### 5️⃣ Créer les security groups

Un *security group* est le pare-feu d'une instance. Ce qui n'est pas autorisé est refusé.

`web` : le port 80, depuis **votre** IP seulement (`/32` = une seule adresse).

```bash
MON_IP=$(curl -s https://checkip.amazonaws.com | tr -d '\r')
echo $MON_IP

SG_WEB=$(aws ec2 create-security-group --group-name "lab-$PRENOM-web" --description "TaskBoard web" --vpc-id "$VPC" \
  --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=lab-$PRENOM-web}]" \
  --query GroupId --output text | tr -d '\r')

aws ec2 authorize-security-group-ingress --group-id "$SG_WEB" --protocol tcp --port 80 --cidr "$MON_IP/32"
```

`db` : le port 5432 (PostgreSQL), depuis le security group `web` seulement.

```bash
SG_DB=$(aws ec2 create-security-group --group-name "lab-$PRENOM-db" --description "TaskBoard db" --vpc-id "$VPC" \
  --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=lab-$PRENOM-db}]" \
  --query GroupId --output text | tr -d '\r')

aws ec2 authorize-security-group-ingress --group-id "$SG_DB" --protocol tcp --port 5432 --source-group "$SG_WEB"
```

### 6️⃣ Contrôler dans la console

**VPC > Your VPCs > `lab-<prenom>-vpc` > onglet Resource map** (Région us-east-1). Suivez les traits : quels sous-réseaux mènent à l'internet gateway ?

## 🔍 Vérification

Les routes et les sous-réseaux des deux tables :

```bash
for table in "$RT_PUBLIC" "$RT_PRIVEE"; do
  aws ec2 describe-route-tables --route-table-ids "$table" \
    --query "RouteTables[0].{Table:Tags[?Key=='Name']|[0].Value,Routes:Routes[].[DestinationCidrBlock,GatewayId],SousReseaux:Associations[].SubnetId}" \
    --output json
done
```

**Question :** pourquoi le sous-réseau privé n'est-il pas joignable depuis Internet ?

<details>
<summary>💡 Réponse (réfléchissez d'abord)</summary>

Sa table de routage n'a que la route locale (`10.0.0.0/16`) : aucun chemin ne mène à l'internet gateway, ni en entrée ni en sortie. De plus, ses instances ne reçoivent pas d'IP publique.

</details>

> ✅ **Réussi si :** seuls les sous-réseaux publics ont une route vers l'internet gateway (`igw-...`).

## 🧹 Nettoyage

> ⚠️ **Attention**
>
> **Ne nettoyez pas maintenant** : le VPC sert aux labs suivants. Sans NAT gateway, ce réseau ne coûte rien.

**À la fin de la formation seulement**, après avoir supprimé ce que les labs suivants ont créé dans le VPC :

```bash
bash supprimer.sh
```

Le script affiche ce qu'il va supprimer et demande de taper `oui`.

## 🆘 Si ça bloque

- `InvalidVpcID.NotFound` ou une variable vaut `None` : `source ids.sh`, puis reprenez à l'étape manquante.
- `InvalidSubnet.Conflict` : le sous-réseau existe déjà, faites `source ids.sh`.
- `InvalidGroup.Duplicate` : le security group existe déjà, faites `source ids.sh`.
- `VpcLimitExceeded` ou deux VPC du même nom : un VPC a été créé deux fois. Supprimez le VPC en trop dans la console.
- `DependencyViolation` avec `supprimer.sh` : la base du lab 6 existe encore, lancez d'abord `lab06/supprimer.sh`.
- `InvalidPermission.Duplicate` : la règle existe déjà, continuez.
- `MON_IP` vide : vérifiez la connexion, ou lisez votre IP sur https://checkip.amazonaws.com.
- Autres cas : voir le [README principal](../README.md#si-ça-bloque-tous-les-labs).

---

[⬅️ Lab 2](../lab02/README.md) · [🏠 Accueil](../README.md) · [Lab 4 ➡️](../lab04/README.md)

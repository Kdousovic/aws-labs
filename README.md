# aws-labs

Support des labs de la formation AWS (3 jours). Chaque lab est dans sa propre branche : labs/1, labs/2, etc.

## Démarrage

1. Faites un fork de ce dépôt sur votre compte GitHub. Décochez la case "Copy the main branch only", sinon les branches labs/* seront absentes.
2. Ouvrez AWS CloudShell en région us-east-1, puis clonez votre fork :

```
git clone https://github.com/<votre-compte>/aws-labs.git
cd aws-labs
```

3. Choisissez un lab et suivez le README de la branche :

```
git checkout labs/1
```

4. Pour changer de lab, utilisez la même commande avec un autre numéro. Les branches sont autonomes : aucun lab ne dépend d'un autre.

```
git checkout labs/2
```

## Règles

- Utilisez uniquement le compte de formation jetable.
- Ne saisissez aucune donnée réelle.
- Préfixez vos ressources par votre prénom en minuscules.
- Nettoyez vos ressources à la fin de chaque lab.

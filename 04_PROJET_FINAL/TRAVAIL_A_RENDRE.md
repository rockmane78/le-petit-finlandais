# Projet final - Travail à rendre

## Le sujet

Le projet fourni dans ce dossier (compteur de visites) est un **modèle**. Il montre comment déployer une application à trois composants sur Kubernetes : lisez [PRESENTATION.md](PRESENTATION.md), puis réalisez les étapes du [README.md](README.md) pour le faire tourner.

Votre travail : **concevoir et déployer votre propre application** en suivant la même structure et les mêmes étapes.

Exemples de sujets (un sujet par groupe) :

- gestion de tâches (to-do list, tableau de suivi) ;
- gestion de formations (catalogue, inscriptions) ;
- gestion d'une bibliothèque ;
- gestion d'un inventaire ;
- tout autre sujet valide.

## Exigences

### Fonctionnelles

- L'application gère au moins **une entité** (tâche, formation, livre…) avec les quatre opérations : **créer, lister, modifier, supprimer**.
- Les données sont **enregistrées dans PostgreSQL** et visibles depuis la page web.
- Au-delà de ce minimum, vous êtes libres d'ajouter des fonctionnalités : elles seront valorisées si elles sont décrites dans le rapport.

### Techniques

| Exigence | Comme dans le modèle |
|---|---|
| Trois composants, chacun dans ses propres pods : frontend, backend, base de données | `frontend/`, `backend/`, `k8s/database.yaml` |
| Frontend servi par **Nginx**, qui relaie `/api/` vers le backend | `frontend/nginx.conf` |
| Backend : API HTTP dans le langage de votre choix | `backend/server.js` |
| Base **PostgreSQL** avec un **volume persistant** | `k8s/database.yaml` |
| Identifiants de la base dans un **Secret**, jamais dans le code | `database-secret` |
| Tout dans un namespace dédié au projet | `k8s/namespace.yaml` |
| Communication entre composants par les **Services** (noms DNS) | `backend-service`, `database-service` |
| Base non exposée hors du cluster (**ClusterIP**) | `database-service` |
| Une **readinessProbe** sur le backend | `/health` dans `k8s/backend.yaml` |
| Un script de test qui vérifie le fonctionnement | `scripts/smoke-test.sh` |
| Images construites dans Minikube  | déploiement avec `kubectl apply -f k8s/` |

### Environnement

**Tout doit tourner dans la VM préparée** avec `02_SETUP` (Vagrant + `postinstall.sh`), sur Minikube, avec les commandes du README. L'enseignant doit pouvoir refaire votre déploiement dans cette VM sans rien installer de plus.

## Pour aller plus loin : mise à l'échelle

Ce point n'est **pas dans le modèle** : à vous de le mettre en place sur votre application, en vous aidant de la documentation officielle, puis de l'**expliquer et le prouver** dans le rapport.

Augmenter ou réduire le nombre de pods d'un service en une commande (par exemple 3 pods backend au lieu d'1), puis observer ce que fait Kubernetes :

- le **Deployment** transmet le nouveau nombre de réplicas à son **ReplicaSet** ;
- le **ReplicaSet** crée ou supprime des pods pour atteindre ce nombre, et en recrée un si un pod est supprimé ;
- le **Service** répartit automatiquement les requêtes entre tous les pods prêts.

## Structure attendue

Reprendre la structure du modèle :

```text
<votre-projet>/
├── backend/            # code de l'API + Dockerfile
├── frontend/           # page(s) web + nginx.conf + Dockerfile
├── k8s/
│   ├── namespace.yaml
│   ├── database.yaml   # Secret + PVC + Deployment + Service ClusterIP
│   ├── backend.yaml    # Deployment + Service
│   └── frontend.yaml   # Deployment + Service
├── scripts/
│   └── smoke-test.sh   # tests de votre application
├── README.md           # les étapes pour déployer et tester VOTRE application
└── RAPPORT.md          # (ou RAPPORT.pdf) le rapport décrit ci-dessous
```

## Ce qu'il faut rendre
**Un rapport** contenant :

| Partie | Contenu |
|---|---|
| Objectif | À quoi sert votre application, quelles fonctionnalités |
| Architecture | Schéma des composants et de leurs échanges, rôle de chacun |
| Choix techniques | Langages utilisés, structure de la base de données, etc.. |
| Kubernetes | Ressources utilisées (Deployment, Service, Secret, PVC, probe…) et pourquoi |
| Preuves de fonctionnement | Captures, sorties, test, persistance |


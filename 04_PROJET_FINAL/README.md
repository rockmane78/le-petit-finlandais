# Le Petit Finlandais - déploiement sur Kubernetes (Minikube)

## Objectif

**Le Petit Finlandais** est un guide pour les futurs étudiants de l'ESIEA qui partent en échange en Finlande. Les anciens étudiants y publient leurs **conseils**, triés par catégorie (**logement**, **transport**, **bons plans**, **vocabulaire de survie**, **à visiter & saunas**), avec la ville concernée, un prix facultatif et une position facultative sur la carte.

Fonctionnalités :

- créer, lister, modifier et supprimer un conseil (CRUD complet) ;
- filtrer par catégorie et par ville ;
- **vue carte** (Leaflet + OpenStreetMap) : un point coloré par conseil ; la position se choisit en cliquant sur une mini-carte dans le formulaire ; sans position, le conseil est placé au centre de sa ville ;
- données enregistrées dans PostgreSQL, sur un volume persistant ;
- jeu de **données d'exemple** (`scripts/donnees-exemple.sh`).

L'application est découpée en trois composants, chacun dans ses propres **pods** :

- un **frontend** Nginx : page web + reverse proxy `/api/` vers le backend ;
- un **backend** Node.js : API REST des conseils ;
- une **base de données** PostgreSQL : table `conseils` sur un volume persistant.

Les images Docker sont construites dans Minikube, puis l'application est déployée avec `kubectl` à partir des manifests du dossier `k8s/`. Le sujet et les exigences sont dans [TRAVAIL_A_RENDRE.md](TRAVAIL_A_RENDRE.md).

## Architecture

```mermaid
flowchart LR
    User[Navigateur] -->|NodePort 30081 / port-forward 8081| Frontend[Pods frontend Nginx x2]
    Frontend -->|/api/ vers backend-service:3000| Backend[Pod backend Node.js]
    Backend -->|database-service:5432| DB[(Pod PostgreSQL)]
    DB --- PVC[Volume persistant 1 Gi]
    Secret[Secret database-secret] -.-> Backend
    Secret -.-> DB
```

### API du backend

Nginx relaie `/api/...` vers le backend en retirant le préfixe `/api`.

| Méthode | Route | Rôle |
|---|---|---|
| `GET` | `/health` | sonde de santé : `200` si la base répond, sinon `503` (readinessProbe) |
| `GET` | `/` | nom de l'application, pod qui répond, nombre de conseils |
| `GET` | `/categories` | catégories autorisées |
| `GET` | `/villes` | villes présentes en base (filtre de la page) |
| `GET` | `/conseils?categorie=…&ville=…` | liste des conseils, filtres facultatifs |
| `GET` | `/conseils/:id` | un conseil |
| `POST` | `/conseils` | créer (`201`, ou `400` si les données sont invalides) |
| `PUT` | `/conseils/:id` | modifier |
| `DELETE` | `/conseils/:id` | supprimer (`204`) |

Chaque réponse porte un en-tête `X-Pod` avec le nom du pod backend qui l'a servie (affiché en bas de la page).

### Table `conseils`

| Colonne | Type | Contrainte |
|---|---|---|
| `id` | `SERIAL` | clé primaire |
| `titre` | `VARCHAR(120)` | obligatoire |
| `categorie` | `VARCHAR(20)` | `logement`, `transport`, `bons_plans`, `vocabulaire` ou `a_visiter` |
| `ville` | `VARCHAR(60)` | obligatoire |
| `prix` | `NUMERIC(10,2)` | facultatif, `>= 0` (en euros) |
| `contenu` | `TEXT` | obligatoire |
| `auteur` | `VARCHAR(60)` | facultatif |
| `latitude`, `longitude` | `NUMERIC(8,5)` | facultatives, fournies ensemble |
| `created_at`, `updated_at` | `TIMESTAMPTZ` | remplis automatiquement |

La table est créée par le backend à son démarrage (`CREATE TABLE IF NOT EXISTS`). Une base créée par une version précédente est mise à jour au démarrage (`ALTER TABLE … ADD COLUMN IF NOT EXISTS`, contrainte des catégories recréée).

La carte utilise [Leaflet](https://leafletjs.com/) 1.9.4 (licence BSD-2), copié dans `frontend/vendor/leaflet/` et servi par Nginx, et les fonds de carte OpenStreetMap (chargés par le navigateur, qui doit avoir accès à Internet).

## Préparation de la VM

À faire une seule fois. Le provisioning (`02_SETUP/postinstall.sh`) installe Docker, Minikube v1.39.0 et kubectl v1.37.0 dans la VM `vmihost`.

💻 **Windows**, depuis le dossier du dépôt cloné :

```powershell
cd 02_SETUP
vagrant up
vagrant ssh
```

> Le dossier du dépôt est copié **dans un seul sens** (Windows → VM) dans `/vagrant`. Après une modification sous Windows, lancer `vagrant rsync` depuis `02_SETUP`.

## Réalisation

Toutes les commandes suivantes sont exécutées **dans la VM** avec l'utilisateur `vagrant`.

### Étape 0 : démarrer Kubernetes (Minikube)

```bash
minikube start --driver=docker --container-runtime=docker --cpus=4 --memory=6144 --profile=minikube
minikube status --profile=minikube
kubectl get nodes
```

### Étape 1 : construire les images dans Minikube

```bash
cd /vagrant/04_PROJET_FINAL
eval "$(minikube docker-env --profile=minikube)"
docker build -t petit-finlandais-backend:1.1 ./backend
docker build -t petit-finlandais-frontend:1.2 ./frontend
docker images | grep petit-finlandais
```

Les manifests utilisent `imagePullPolicy: Never` : Kubernetes prend les images construites sur place. La base utilise l'image officielle `postgres:17-alpine`.

> `429 Too Many Requests` / `toomanyrequests` pendant le build : Docker Hub limite les téléchargements anonymes. Récupérer les images de base depuis le miroir public de Google, puis construire avec le builder classique (qui réutilise les images locales) :
>
> ```bash
> for img in node:22-alpine nginx:1.27-alpine; do
>   docker pull mirror.gcr.io/library/$img && docker tag mirror.gcr.io/library/$img $img
> done
> export DOCKER_BUILDKIT=0
> ```
>
> puis relancer les deux `docker build`.

### Étape 2 : déployer

| Fichier | Contenu |
|---|---|
| `k8s/namespace.yaml` | namespace `petit-finlandais` |
| `k8s/database.yaml` | Secret `database-secret` + PVC 1 Gi + Deployment `database` + Service `database-service` (ClusterIP 5432) |
| `k8s/backend.yaml` | Deployment `backend` (lit le Secret, readinessProbe `/health`) + Service NodePort `30080` |
| `k8s/frontend.yaml` | Deployment `frontend` (2 pods) + Service NodePort `30081` |

```bash
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/
kubectl rollout status deployment/database -n petit-finlandais --timeout=600s
kubectl rollout status deployment/backend -n petit-finlandais --timeout=300s
kubectl rollout status deployment/frontend -n petit-finlandais --timeout=300s
kubectl get all,pvc,secret -n petit-finlandais
```

Résultat attendu : 4 pods `Running` (1 `database`, 1 `backend`, 2 `frontend`), le PVC `database-pvc` en `Bound`.

### Étape 3 : tester

#### Données d'exemple

```bash
bash scripts/donnees-exemple.sh
```

Ajoute par l'API les 24 conseils de `scripts/donnees-exemple.jsonl` (un conseil JSON par ligne), dont une partie avec une position GPS. Un titre déjà présent n'est pas ajouté une seconde fois : le script peut être relancé sans créer de doublons.

#### Tests manuels

```bash
IP=$(minikube ip --profile=minikube)
curl http://$IP:30080/health
curl http://$IP:30081/api/
curl -X POST http://$IP:30081/api/conseils \
  -H 'Content-Type: application/json' \
  -d '{"titre":"Prendre la carte de transport étudiante","categorie":"transport","ville":"Helsinki","contenu":"À demander dès l'"'"'arrivée."}'
curl http://$IP:30081/api/conseils
kubectl exec -n petit-finlandais deploy/database -- \
  psql -U finlandais -d finlandais -c "SELECT id, titre, categorie, ville, prix FROM conseils;"
```

#### Test automatique

```bash
bash scripts/smoke-test.sh
cat rapports/tests.txt
```

Le script vérifie les trois composants, puis le CRUD complet sur un conseil de test (créer, lister, lire, modifier avec position GPS, filtrer, supprimer), le refus de données invalides et la présence de Leaflet pour la carte. Le conseil de test est supprimé à la fin. Le rapport est écrit dans `rapports/tests.txt` ; le script sort en erreur si un test échoue.

#### Accès depuis le navigateur Windows

```bash
kubectl port-forward --address 0.0.0.0 -n petit-finlandais svc/frontend-service 8081:80
```

💻 Ouvrir **http://192.168.56.11:8081** dans le navigateur Windows. Le port 8081 est ouvert dans le pare-feu de la VM par `postinstall.sh` (`sudo firewall-cmd --list-ports`). La vue carte s'ouvre directement avec **http://192.168.56.11:8081/#carte**.

> Le port-forward est attaché à **un pod** frontend : il s'arrête (`lost connection to pod`) quand ce pod est remplacé (nouvelle image, redémarrage de la VM…). Il suffit de relancer la commande.

### Étape 4 : persistance des données

```bash
IP=$(minikube ip --profile=minikube)
curl http://$IP:30080/
kubectl delete pod -n petit-finlandais -l app=database
kubectl rollout status deployment/database -n petit-finlandais --timeout=180s
sleep 5
curl http://$IP:30080/
```

Le nombre de conseils (`"conseils":…`) est le même avant et après : les données sont sur le PersistentVolumeClaim, pas dans le conteneur.

### Étape 5 : mise à l'échelle

```bash
kubectl scale deployment/backend -n petit-finlandais --replicas=3
kubectl get pods -n petit-finlandais -l app=backend -w     # Ctrl+C quand les 3 sont 1/1
IP=$(minikube ip --profile=minikube)
for i in $(seq 1 9); do curl -s http://$IP:30080/ ; echo; done
kubectl scale deployment/backend -n petit-finlandais --replicas=1
```

Le Deployment transmet le nouveau nombre de réplicas à son ReplicaSet, qui crée les pods manquants. Le champ `"pod"` des réponses change : le Service répartit les requêtes entre les pods prêts.

> Après une modification du code (`backend/` ou `frontend/`) : `vagrant rsync` sous Windows, puis dans la VM reconstruire l'image (étape 1) et `kubectl rollout restart deployment/backend -n petit-finlandais` (ou `frontend`).

## Structure du projet

```text
04_PROJET_FINAL/
├── backend/            # API Node.js (port 3000) + client PostgreSQL + Dockerfile
├── frontend/           # page web (index.html) + nginx.conf (proxy /api/) + Dockerfile
│   └── vendor/leaflet/ # bibliotheque de carte Leaflet 1.9.4 (licence BSD-2)
├── k8s/
│   ├── namespace.yaml
│   ├── database.yaml   # Secret + PVC + Deployment PostgreSQL + Service ClusterIP 5432
│   ├── backend.yaml    # Deployment + Service NodePort 30080
│   └── frontend.yaml   # Deployment + Service NodePort 30081
├── scripts/
│   ├── smoke-test.sh          # tests HTTP + CRUD + rapport
│   ├── donnees-exemple.sh     # ajoute les conseils d'exemple par l'API
│   └── donnees-exemple.jsonl  # 24 conseils d'exemple (un JSON par ligne)
├── RAPPORT.md          # rapport du projet (objectif, architecture, choix, Kubernetes, preuves)
├── captures/           # captures d'écran utilisées dans le rapport
├── TRAVAIL_A_RENDRE.md # sujet et exigences du projet
├── FICHE_REVISION_K8S.md
└── README.md           # ce fichier
```

## Nettoyage

```bash
kubectl delete namespace petit-finlandais --ignore-not-found
```

La suppression du namespace supprime aussi le PVC, donc les données de la base.

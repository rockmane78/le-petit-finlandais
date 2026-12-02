# Projet final - Application microservices sur Kubernetes (Minikube)

## Objectif

Déployer une application microservices à trois composants dans un cluster Kubernetes (Minikube), chacun dans ses propres **pods** :

- un **frontend** Nginx : page web + reverse proxy `/api/` vers le backend ;
- un **backend** Node.js : API qui enregistre chaque visite dans la base ;
- une **base de données** PostgreSQL : données conservées sur un volume persistant.

Les images Docker sont construites dans Minikube, puis l'application est déployée avec `kubectl` à partir des manifests du dossier `k8s/`.

> Pour comprendre ce que fait le projet et ce qu'il permet d'apprendre, lire d'abord [PRESENTATION.md](PRESENTATION.md). Le travail à rendre est décrit dans [TRAVAIL_A_RENDRE.md](TRAVAIL_A_RENDRE.md).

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

| Étape | Ce que ça fait |
|---|---|
| 0 | Préparer la VM et démarrer Kubernetes (Minikube) |
| 1 | Préparer les images : frontend, backend et base de données |
| 2 | Déployer la base, le backend et le frontend avec `kubectl apply -f k8s/` |
| 3 | Tester l'application (curl, script de test, navigateur) |
| 4 | Vérifier que les données survivent à la suppression du pod de la base |

## Préparation de la VM

À faire une seule fois, avant de réaliser le projet. Le provisioning (`02_SETUP/postinstall.sh`) installe Docker, Minikube et kubectl dans la VM `vmihost`.

Prérequis sur Windows : VirtualBox, Vagrant et Git installés, dépôt cloné (voir `02_SETUP/README.md`).

### Créer ou redémarrer la VM

💻 **Windows**, depuis le dossier du dépôt cloné :

```powershell
cd 02_SETUP
vagrant up
```

`vagrant up` crée la VM la première fois puis lance `postinstall.sh`. Si la VM existe déjà, la mettre à jour avec :

```powershell
vagrant reload --provision
```

> Le dossier est copié **dans un seul sens** (Windows → VM). Après une modification d'un fichier sous Windows, lancer `vagrant rsync` depuis `02_SETUP` pour l'envoyer dans la VM.

### Vérifier dans la VM

```powershell
vagrant ssh
```

🐧 **Dans la VM** :

```bash
ls /vagrant
ls /vagrant/04_PROJET_FINAL
docker --version
minikube version --short
kubectl version --client
```

## Réalisation

Toutes les commandes suivantes sont exécutées **dans la VM** avec l'utilisateur `vagrant`.

### Étape 0 : démarrer Kubernetes (Minikube)

Minikube **est** un cluster Kubernetes (un seul nœud) qui tourne dans un conteneur Docker de la VM.

```bash
minikube start --driver=docker --container-runtime=docker --cpus=4 --memory=6144 --profile=minikube
```

Vérifier le cluster :

```bash
minikube status --profile=minikube
kubectl config current-context
kubectl get nodes
kubectl get pods -A
```

Résultat attendu (versions testées : Minikube v1.39.0, Kubernetes v1.37.0) :

```text
minikube
type: Control Plane
host: Running
kubelet: Running
apiserver: Running
kubeconfig: Configured

minikube
NAME       STATUS   ROLES           AGE   VERSION
minikube   Ready    control-plane   23m   v1.37.0
NAMESPACE     NAME                               READY   STATUS    RESTARTS   AGE
kube-system   coredns-559f6c778d-ks7d9           1/1     Running   0          22m
kube-system   etcd-minikube                      1/1     Running   0          22m
kube-system   kindnet-mqdbm                      1/1     Running   0          22m
kube-system   kube-apiserver-minikube            1/1     Running   0          22m
kube-system   kube-controller-manager-minikube   1/1     Running   0          22m
kube-system   kube-proxy-jwtgw                   1/1     Running   0          22m
kube-system   kube-scheduler-minikube            1/1     Running   0          22m
kube-system   storage-provisioner                1/1     Running   0          22m
```

### Étape 1 : construire les images

Un pod ne fait que lancer un conteneur **à partir d'une image**. Les images `backend` et `frontend` n'existent sur aucun registre : on les construit à partir des `Dockerfile` du projet, **directement dans le Docker de Minikube**, pour que Kubernetes les trouve sur place (`imagePullPolicy: Never` dans les manifests). La base utilise l'image officielle `postgres:17-alpine`, téléchargée par Kubernetes.

```bash
cd /vagrant/04_PROJET_FINAL
eval "$(minikube docker-env --profile=minikube)"
docker build -t backend:latest ./backend
docker build -t frontend:latest ./frontend
docker images | grep -E "^(backend|frontend):"
```

```text
backend:latest      9a2bb97d2dff   171MB   0B
frontend:latest     bbfdbe56e3de   48.2MB  0B
```

Le build du backend exécute `npm install` (bibliothèque `pg`, client PostgreSQL). Le premier build télécharge les images de base `node:22-alpine` et `nginx:1.27-alpine`.

> La commande eval `eval "$(minikube docker-env ...)"` configure Docker dans **le terminal courant** pour qu’il pointe le moteur Docker interne de Minikube.

### Étape 2 : déployer dans Kubernetes

Le dossier `k8s/` contient :

| Fichier | Contenu |
|---|---|
| `namespace.yaml` | le namespace `microservice` (l'espace de travail du projet) |
| `database.yaml` | Secret (identifiants) + PersistentVolumeClaim 1 Gi + Deployment `database` (PostgreSQL) + Service interne `database-service` (ClusterIP 5432) |
| `backend.yaml` | Deployment `backend` (1 pod, lit le Secret) + Service NodePort `30080` |
| `frontend.yaml` | Deployment `frontend` (2 pods) + Service NodePort `30081` |

```bash
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/
kubectl rollout status deployment/database -n microservice --timeout=600s
kubectl rollout status deployment/backend -n microservice --timeout=300s
kubectl rollout status deployment/frontend -n microservice --timeout=300s
kubectl get all,pvc,secret -n microservice
```

Résultat attendu :

- trois `successfully rolled out` (database, backend, frontend) ;
- 4 pods `Running` : 1 `database-…`, 1 `backend-…`, 2 `frontend-…` ;
- services : `database-service` (ClusterIP `5432`), `backend-service` (NodePort `3000:30080`), `frontend-service` (NodePort `80:30081`) ;
- le PVC `database-pvc` est `Bound` et le Secret `database-secret` existe.

```text
NAME                            READY   STATUS    RESTARTS   AGE
pod/backend-7bcb69cd68-5xq9s    1/1     Running   0          3m28s
pod/database-7df8f8b4bd-r5xj4   1/1     Running   0          3m27s
pod/frontend-f8d97998f-l5zhm    1/1     Running   0          3m25s
pod/frontend-f8d97998f-s6g8m    1/1     Running   0          3m25s

NAME                       TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)          AGE
service/backend-service    NodePort    10.100.23.44   <none>        3000:30080/TCP   3m28s
service/database-service   ClusterIP   10.108.25.48   <none>        5432/TCP         3m27s
service/frontend-service   NodePort    10.97.182.91   <none>        80:30081/TCP     3m25s

NAME                       READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/backend    1/1     1            1           3m29s
deployment.apps/database   1/1     1            1           3m27s
deployment.apps/frontend   2/2     2            2           3m25s

NAME                                  DESIRED   CURRENT   READY   AGE
replicaset.apps/backend-7bcb69cd68    1         1         1       3m29s
replicaset.apps/database-7df8f8b4bd   1         1         1       3m27s
replicaset.apps/frontend-f8d97998f    2         2         2       3m25s

NAME                                 STATUS   VOLUME                                     CAPACITY   ACCESS MODES   STORAGECLASS   AGE
persistentvolumeclaim/database-pvc   Bound    pvc-97b1c0fc-fa25-42a3-a0e1-39b10ec4e6dd   1Gi        RWO            standard       3m29s

NAME                     TYPE     DATA   AGE
secret/database-secret   Opaque   3      3m29s
```

> `error: timed out waiting for the condition` sur la base : le téléchargement de l'image est lent. Relancer la même commande `kubectl rollout status` ; suivre l'avancement avec `kubectl get pods -n microservice -w` (`Ctrl+C` pour quitter).

À observer :

- chaque **Deployment** crée un **ReplicaSet**, qui maintient le nombre de **pods** demandé ;
- les **Services** donnent un nom DNS stable devant les pods : le backend joint la base par `database-service`, le frontend joint le backend par `backend-service` ;
- la base est en **ClusterIP** : elle n'est pas joignable hors du cluster ;
- le backend lit les identifiants dans le **Secret** (`envFrom`) : aucun mot de passe dans le code ;
- le backend n'est `READY` que lorsque la base répond (`readinessProbe` sur `/health`).

### Étape 3 : tester l'application

#### Tests manuels

```bash
MINIKUBE_IP=$(minikube ip --profile=minikube)
echo $MINIKUBE_IP
curl http://$MINIKUBE_IP:30080/
echo
curl -s http://$MINIKUBE_IP:30081/ | head -5
curl http://$MINIKUBE_IP:30081/api/
echo
```

```text
192.168.49.2
{"message":"Hello from the backend!","pod":"backend-7bcb69cd68-5xq9s","visits":1,"timestamp":"2026-11-30T23:50:18.858Z"}
<!DOCTYPE html>
<html lang="fr">
<head>
  <meta charset="UTF-8" />
  <title>Microservices sur Kubernetes</title>
{"message":"Hello from the backend!","pod":"backend-7bcb69cd68-5xq9s","visits":2,"timestamp":"2026-11-30T23:50:19.045Z"}
```

| Test | Résultat attendu | Ce que ça prouve |
|---|---|---|
| `:30080/` | `{"message":"Hello from the backend!","pod":"backend-…","visits":1,...}` | le backend répond et écrit dans la base |
| `:30081/` | début de la page HTML (`<!DOCTYPE html>`) | Nginx sert la page du frontend |
| `:30081/api/` | le même JSON, avec `visits` augmenté de 1 | Nginx relaie `/api/` vers `backend-service`, qui écrit dans la base |

Voir les données directement dans PostgreSQL :

```bash
kubectl exec -n microservice deploy/database -- \
  psql -U appuser -d appdb -c "SELECT * FROM visits ORDER BY id DESC LIMIT 5;"
```

Résultat attendu : une ligne par visite enregistrée par le backend.

```text
 id |           pod            |          visited_at
----+--------------------------+-------------------------------
  2 | backend-7bcb69cd68-5xq9s | 2026-11-30 23:50:19.01348+00
  1 | backend-7bcb69cd68-5xq9s | 2026-11-30 23:50:18.802468+00
(2 rows)
```

#### Test automatique

Le script `scripts/smoke-test.sh` rejoue ces tests (10 essais, 3 s d'intervalle), vérifie la présence du compteur `visits` et écrit un rapport.

```bash
bash scripts/smoke-test.sh
cat rapports/tests.txt
```

Résultat attendu : quatre lignes `OK`, puis la liste des pods. Le script affiche le rapport, puis `cat` affiche le même contenu enregistré dans `rapports/tests.txt` (il apparaît donc deux fois). Le script sort en erreur (code ≠ 0) si un test échoue.

```text
Date   : 2026-11-30T23:51:11+00:00
Backend : OK (http://192.168.49.2:30080/)
Frontend : OK (http://192.168.49.2:30081/)
Frontend -> Backend (/api/) : OK (http://192.168.49.2:30081/api/)
Backend -> Base de donnees : OK (http://192.168.49.2:30080/)

NAME                        READY   STATUS    RESTARTS   AGE   IP           NODE       NOMINATED NODE   READINESS GATES
backend-7bcb69cd68-5xq9s    1/1     Running   0          13m   10.244.0.3   minikube   <none>           <none>
database-7df8f8b4bd-r5xj4   1/1     Running   0          13m   10.244.0.4   minikube   <none>           <none>
frontend-f8d97998f-l5zhm    1/1     Running   0          13m   10.244.0.6   minikube   <none>           <none>
frontend-f8d97998f-s6g8m    1/1     Running   0          13m   10.244.0.5   minikube   <none>           <none>
```

#### Accès depuis le navigateur Windows

L'IP de Minikube (`192.168.49.2`) n'existe qu'**à l'intérieur de la VM** : Windows ne peut pas la joindre. `kubectl port-forward` ouvre un passage entre le port 8081 de la VM (`192.168.56.11`) et le Service `frontend-service`.

Le port 8081 est ouvert dans le pare-feu de la VM (`firewalld`) par `postinstall.sh`. Vérification :

```bash
sudo firewall-cmd --list-ports
```

Résultat attendu : `8081/tcp`.

> Si le navigateur affiche `ERR_CONNECTION_TIMED_OUT`, le port est fermé. L'ouvrir à la main :
>
> ```bash
> sudo firewall-cmd --add-port=8081/tcp --permanent
> sudo firewall-cmd --reload
> ```

Lancer le port-forward (la commande reste au premier plan, `Ctrl+C` pour l'arrêter) :

```bash
kubectl port-forward --address 0.0.0.0 -n microservice svc/frontend-service 8081:80
```

Résultat attendu : `Forwarding from 0.0.0.0:8081 -> 80`.

💻 Ouvrir **http://192.168.56.11:8081** dans le navigateur Windows. La page affiche :

```text
Microservices sur Kubernetes

Hello from the backend! (pod: backend-7bcb69cd68-5xq9s) - visites enregistrees en base : 11
```

Chaque rechargement augmente le compteur : navigateur → frontend (Nginx) → backend → PostgreSQL.

### Étape 4 : persistance des données

Supprimer le pod de la base : le Deployment en recrée un, qui remonte le même volume.

```bash
MINIKUBE_IP=$(minikube ip --profile=minikube)
curl http://$MINIKUBE_IP:30080/
echo
kubectl delete pod -n microservice -l app=database
kubectl rollout status deployment/database -n microservice --timeout=180s
sleep 5
kubectl get pods -n microservice
curl http://$MINIKUBE_IP:30080/
echo
kubectl logs -n microservice deploy/backend --tail=5
```

Résultat attendu :

```text
{"message":"Hello from the backend!","pod":"backend-58ffdb8f5d-mnppb","visits":14,"timestamp":"2026-11-30T23:58:34.368Z"}
pod "database-7df8f8b4bd-rvghc" deleted from microservice namespace
Waiting for deployment "database" rollout to finish: 0 of 1 updated replicas are available...
deployment "database" successfully rolled out
NAME                        READY   STATUS    RESTARTS   AGE
backend-58ffdb8f5d-mnppb    1/1     Running   0          52s
database-7df8f8b4bd-k7fdb   1/1     Running   0          23s
frontend-f8d97998f-l5zhm    1/1     Running   0          21m
frontend-f8d97998f-s6g8m    1/1     Running   0          21m
{"message":"Hello from the backend!","pod":"backend-58ffdb8f5d-mnppb","visits":15,"timestamp":"2026-11-30T23:58:59.024Z"}
Base de donnees prete
Backend listening on port 3000
Connexion a la base perdue : terminating connection due to administrator command
```

À observer :

- un **nouveau** pod `database-…` a été créé (autre suffixe, `AGE` de quelques secondes) ;
- le compteur `visits` **continue** (14 → 15, il ne repart pas à 1) : les données sont sur le PersistentVolumeClaim, pas dans le conteneur ;
- le backend reste `1/1` avec `RESTARTS 0` : il a vu la connexion coupée (`Connexion a la base perdue`) et s'est reconnecté tout seul à la nouvelle base.

> Après une modification du code (`backend/` ou `frontend/`) : `vagrant rsync` sous Windows, puis dans la VM reconstruire l'image (étape 1) et `kubectl rollout restart deployment/backend -n microservice` (ou `frontend`) pour que les pods utilisent la nouvelle image.

## Structure du projet

```text
04_PROJET_FINAL/
├── backend/            # API Node.js (port 3000) + client PostgreSQL + Dockerfile
├── frontend/           # page web + nginx.conf (proxy /api/) + Dockerfile
├── k8s/
│   ├── namespace.yaml
│   ├── database.yaml   # Secret + PVC + Deployment PostgreSQL + Service ClusterIP 5432
│   ├── backend.yaml    # Deployment + Service NodePort 30080
│   └── frontend.yaml   # Deployment + Service NodePort 30081
├── scripts/
│   └── smoke-test.sh   # tests HTTP + rapport
├── PRESENTATION.md     # objectif et fonctionnement du projet
├── TRAVAIL_A_RENDRE.md # sujet, exigences et rendu attendu des étudiants
└── README.md           # énoncé : les étapes à réaliser
```

## Nettoyage

```bash
kubectl delete namespace microservice --ignore-not-found
```

La suppression du namespace supprime aussi le PVC, donc les données de la base.

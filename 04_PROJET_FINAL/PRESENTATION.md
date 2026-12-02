# Présentation du projet final

Projet de fin du module **Virtualisation & Conteneurisation** : déployer une application web en **microservices** (frontend, backend et base de données) conteneurisée avec **Docker** et orchestrée par **Kubernetes** (**Minikube**, piloté avec **kubectl**), dans la VM Rocky Linux préparée avec **Vagrant**.

Ce document présente le contexte, l'architecture et les notions mises en œuvre.

## L'objectif

Faire tourner une **petite application web découpée en 3 services indépendants**, chacun dans ses propres conteneurs, et confier leur gestion à **Kubernetes** plutôt que de les lancer à la main.

C'est ainsi que les applications sont déployées en entreprise. Le projet en montre les mécanismes de base, à petite échelle.

## Les 3 microservices

| Service | Technologie | Rôle |
|---|---|---|
| **frontend** | Nginx (2 pods) | Sert la page web et relaie les appels `/api/` vers le backend |
| **backend** | Node.js (1 pod) | API : à chaque appel, enregistre une visite et renvoie le nombre total de visites |
| **database** | PostgreSQL (1 pod) | Stocke les visites sur un volume persistant |

## Ce qui se passe quand on ouvre la page

```mermaid
flowchart TD
    User[Navigateur Windows<br/>192.168.56.11:8081] -->|kubectl port-forward| Frontend[frontend - Nginx<br/>renvoie la page HTML]
    Frontend -->|la page appelle /api/<br/>Nginx relaie vers backend-service:3000| Backend[backend - Node.js<br/>INSERT d'une visite puis COUNT]
    Backend -->|database-service:5432| DB[(PostgreSQL)]
    DB --- PVC[Volume persistant PVC 1 Gi]
```

1. Le navigateur demande la page au **frontend** (Nginx), qui renvoie le HTML.
2. La page appelle `/api/`. Nginx relaie la requête vers le **backend** par le nom `backend-service`.
3. Le backend enregistre une visite dans **PostgreSQL** (par le nom `database-service`), puis compte le total.
4. La page affiche le résultat :

```text
Hello from the backend! (pod: backend-…) - visites enregistrees en base : 15
```

## Ce que fait Kubernetes et ce que l'on apprend

| Notion | Ce qu'elle apporte | Où on le voit |
|---|---|---|
| **Deployment / ReplicaSet** | Kubernetes maintient le nombre de pods demandé ; si un pod meurt, il en recrée un | Étape 4 : le pod de la base supprimé est recréé automatiquement |
| **Service** | Chaque composant a un nom DNS stable (`backend-service`, `database-service`), même si les pods changent d'adresse | Le frontend et le backend ne connaissent que ces noms |
| **NodePort / ClusterIP** | Frontend (30081) et backend (30080) sont joignables depuis l'extérieur du cluster ; la base reste interne, donc protégée | Étape 3 : tests `curl` |
| **Secret** | Le mot de passe de la base n'est pas écrit dans le code : Kubernetes l'injecte dans les pods | `k8s/database.yaml`, `envFrom` dans `k8s/backend.yaml` |
| **PersistentVolumeClaim** | Les données survivent à la destruction du pod de la base | Étape 4 : le compteur continue au lieu de repartir à 1 |
| **readinessProbe** | Le backend ne reçoit du trafic que lorsque la base répond | Étape 2 : le backend reste `0/1` tant que PostgreSQL démarre |

## Le déroulé

1. Préparer la VM (Docker, Minikube et kubectl installés par `02_SETUP/postinstall.sh`).
2. Démarrer un cluster Kubernetes local avec Minikube.
3. Construire les images Docker `backend` et `frontend`.
4. Déployer les 3 services avec `kubectl apply -f k8s/`.
5. Tester avec `curl`, `psql`, le script automatique et le navigateur.
6. Prouver la persistance : supprimer le pod de la base, les données restent.


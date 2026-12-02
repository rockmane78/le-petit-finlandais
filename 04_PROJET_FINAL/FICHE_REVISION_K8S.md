# Kubernetes (K8s) et Minikube - Fiche de révision

## 1. Qu'est-ce que Kubernetes ?

**Kubernetes (K8s)** est un **orchestrateur de conteneurs**. Il permet de déployer, gérer, superviser et maintenir des applications conteneurisées automatiquement.

**Minikube** permet de créer un **cluster Kubernetes local sur une seule machine**, principalement pour le développement, l'apprentissage et les tests.

## 2. Architecture de Kubernetes

Dans Minikube, par défaut, le Control Plane et les applications fonctionnent sur **un même nœud**.

```mermaid
flowchart TB
    User[kubectl] --> API
    subgraph CP[Control Plane]
        API[API Server]
        ETCD[(etcd)]
        SCH[Scheduler]
        CM[Controller Manager]
        API <--> ETCD
        SCH --> API
        CM --> API
    end
    subgraph Node[Node]
        KL[Kubelet]
        KP[Kube-proxy]
        CR[Container Runtime]
        P1[Pod]
        P2[Pod]
        KL --> CR
        CR --> P1
        CR --> P2
    end
    API --> KL
```

### Control Plane : le cerveau du cluster

| Composant | Rôle |
|---|---|
| **API Server** | Point d'entrée des commandes Kubernetes |
| **etcd** | Stocke l'état et la configuration du cluster |
| **Scheduler** | Choisit le nœud sur lequel placer un Pod |
| **Controller Manager** | Maintient l'état souhaité du cluster |

### Node : la machine qui exécute les applications

| Composant | Rôle |
|---|---|
| **Kubelet** | S'assure du bon fonctionnement des Pods |
| **Kube-proxy** | Participe à la gestion du réseau des Services |
| **Container Runtime** | Exécute les conteneurs |
| **Pod** | Héberge un ou plusieurs conteneurs |

## 3. Provider et Driver Minikube

Le **provider** représente généralement l'infrastructure qui héberge le cluster. Dans Minikube, on parle principalement de **driver**.

| Driver | Fonction |
|---|---|
| **Docker** | Exécute le nœud Minikube dans un conteneur |
| **VirtualBox** | Utilise une machine virtuelle |
| **KVM** | Virtualisation sous Linux |
| **Hyper-V** | Virtualisation sous Windows |

Exemple de démarrage avec Docker :

```bash
minikube start --driver=docker
```

> Docker comme **driver** et le **runtime** des conteneurs Kubernetes sont deux notions distinctes.

## 4. Les principaux objets Kubernetes

```mermaid
flowchart LR
    ING[Ingress] --> SVC[Service]
    SVC --> P1[Pod]
    SVC --> P2[Pod]
    DEP[Deployment] --> RS[ReplicaSet]
    RS --> P1
    RS --> P2
    P1 --> C1[Conteneur]
    P2 --> C2[Conteneur]
```

| Objet | Rôle |
|---|---|
| **Pod** | Plus petite unité déployable dans Kubernetes. Contient un ou plusieurs conteneurs |
| **Deployment** | Gère le déploiement, les mises à jour et le nombre de répliques de l'application |
| **ReplicaSet** | Garantit le nombre de Pods souhaité |
| **Service** | Fournit un point d'accès réseau stable vers les Pods |
| **Ingress** | Gère l'accès HTTP/HTTPS aux Services via des règles de routage, avec un contrôleur Ingress |

Autres objets importants :

| Objet | Fonction |
|---|---|
| **ConfigMap** | Variables et configurations non sensibles |
| **Secret** | Mots de passe et informations sensibles |
| **PV** | Volume de stockage persistant |
| **PVC** | Demande de stockage persistant |
| **Namespace** | Séparation logique des ressources |

## 5. Les différents types de Services

| Type | Utilisation |
|---|---|
| **ClusterIP** | Accès interne au cluster |
| **NodePort** | Accès via un port du nœud |
| **LoadBalancer** | Accès via un répartiteur de charge |
| **ExternalName** | Redirection DNS vers un service externe |

Avec Minikube, on utilise souvent **NodePort** pour accéder à une application locale.

## 6. Architecture simple d'un projet

Prenons l'exemple d'une application avec un frontend, un backend et une base de données.

```mermaid
flowchart LR
    User[Utilisateur] -->|NodePort / Ingress| FE[Frontend]
    FE -->|Service| BE[Backend]
    BE -->|Service ClusterIP| DB[(Base de données)]
    DB --- PVC[PVC]
    CFG[ConfigMap] -.-> BE
    SEC[Secret] -.-> BE
    SEC -.-> DB
```

Dans ce type de projet, les ressources utilisées sont généralement :

- **Minikube** : création du cluster local ;
- **Docker** : création des images applicatives ;
- **kubectl** : administration du cluster ;
- **Deployment** : déploiement des applications ;
- **Service** : communication et exposition réseau ;
- **ConfigMap et Secret** : gestion des configurations ;
- **PVC** : persistance des données ;
- **YAML** : description déclarative des ressources.

## 7. Comment fonctionne un déploiement ?

```mermaid
flowchart LR
    A[Image Docker] --> B[Fichier YAML]
    B -->|kubectl apply| C[API Server]
    C --> D[Scheduler]
    D --> E[Kubelet]
    E --> F[Pods]
    F --> G[Service]
```

1. Création de l'image Docker de l'application.
2. Création du fichier YAML du Deployment.
3. Envoi de la configuration à l'**API Server** avec `kubectl`.
4. Le **Scheduler** sélectionne un nœud.
5. Le **Kubelet** fait démarrer les conteneurs dans les Pods.
6. Le **Service** permet d'accéder aux Pods.
7. Kubernetes maintient automatiquement l'état souhaité.

## 8. Les commandes essentielles

| Commande | Fonction |
|---|---|
| `minikube start` | Démarrer le cluster |
| `minikube status` | Vérifier son état |
| `kubectl get nodes` | Lister les nœuds |
| `kubectl get pods` | Lister les Pods |
| `kubectl get svc` | Lister les Services |
| `kubectl get deployments` | Lister les Deployments |
| `kubectl apply -f fichier.yaml` | Appliquer une configuration |
| `kubectl logs nom-pod` | Consulter les logs |
| `kubectl describe pod nom-pod` | Diagnostiquer un Pod |
| `minikube service nom-service` | Accéder à un Service compatible |
| `minikube dashboard` | Interface graphique |
| `minikube stop` | Arrêter le cluster |

## 9. ce qu'il faut retenir

Kubernetes est un orchestrateur de conteneurs composé d'un **Control Plane** et de **nœuds**. Le Control Plane administre le cluster, tandis que les nœuds exécutent les applications dans des **Pods**. Les **Deployments** assurent leur déploiement et leur disponibilité, et les **Services** permettent la communication réseau. **Minikube** permet de reproduire cette architecture dans un environnement local pour développer et tester une application.

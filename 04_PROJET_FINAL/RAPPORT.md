# Le Petit Finlandais - Rapport de projet

**Module :** Virtualisation & Conteneurisation, ESIEA Paris, 2026
**Binôme :** _à compléter_
**Dépôt :** https://github.com/rockmane78/le-petit-finlandais

---

## 1. Pourquoi ce projet

Nous avons passé quatre mois en Finlande pour un échange universitaire. Avant de partir, nous avions plein de questions : où se loger, comment prendre le bus, quels mots apprendre en premier, quel sauna essayer… Les réponses existaient, mais éparpillées entre des groupes de discussion et le bouche-à-oreille.

**Le Petit Finlandais** rassemble ces conseils au même endroit, pour les prochains étudiants de l'ESIEA qui partiront là-bas.

Ce que fait l'application :

- **publier un conseil** : un titre, une catégorie, une ville, un texte, et si on veut un prix et une position sur la carte ;
- le **modifier** ou le **supprimer** ;
- **parcourir les conseils** en liste ou **sur une carte** de la Finlande ;
- **filtrer** par catégorie et par ville.

Les conseils sont rangés en cinq catégories : *Logement*, *Transport*, *Bons plans*, *Vocabulaire de survie* et *À visiter & saunas*. La base contient 24 conseils de départ (logements étudiants, transports, saunas, lieux à voir, mots utiles).

![Vue liste](captures/liste.png)
![Vue carte](captures/carte.png)

---

## 2. Comment c'est construit

L'application est découpée en **trois morceaux indépendants**, chacun dans son propre conteneur, et c'est Kubernetes qui les fait tourner.

```mermaid
flowchart LR
    Nav["🧑‍🎓 Navigateur<br/>192.168.56.11:8081"]

    subgraph K8S["Cluster Kubernetes (Minikube) · namespace petit-finlandais"]
        direction LR
        F["Frontend<br/>Nginx · 2 pods"]
        B["Backend<br/>Node.js · 1 pod"]
        D[("Base<br/>PostgreSQL · 1 pod")]
        V[/"Volume persistant 1 Gi"/]
        S{{"Secret<br/>identifiants"}}
    end

    Nav -- "page web + /api/" --> F
    F -- "/api/ → backend-service:3000" --> B
    B -- "database-service:5432" --> D
    D --- V
    S -.-> B
    S -.-> D
```

| Composant | Son rôle, en une phrase |
|---|---|
| **Frontend** (Nginx) | Il envoie la page web au navigateur et fait suivre toutes les requêtes `/api/` au backend. |
| **Backend** (Node.js) | Il reçoit les demandes (créer, lister, modifier, supprimer), vérifie les données et parle à la base. |
| **Base** (PostgreSQL) | Elle stocke les conseils, sur un volume qui survit aux redémarrages. |

Le navigateur ne parle **qu'au frontend**. Il ne connaît ni l'adresse du backend ni celle de la base, ce qui garde l'ensemble simple et protège la base.

Voici par exemple ce qui se passe quand on ajoute un conseil :

```mermaid
sequenceDiagram
    actor E as Étudiant
    participant N as Nginx (frontend)
    participant A as API (backend)
    participant P as PostgreSQL

    E->>N: POST /api/conseils {titre, catégorie, ville…}
    N->>A: POST /conseils (relais via backend-service)
    A->>A: vérifie les champs (titre, catégorie, position…)
    alt données invalides
        A-->>E: 400 + liste des erreurs
    else données valides
        A->>P: INSERT INTO conseils …
        P-->>A: le conseil enregistré
        A-->>E: 201 + le conseil
    end
```

---

## 3. Nos choix techniques

**Le backend en Node.js, sans framework.** Nous avons gardé le module `http` de Node et une seule dépendance, `pg`, pour parler à PostgreSQL. L'API reste courte et lisible, et l'image Docker légère (~170 Mo). Les requêtes SQL sont **paramétrées** (`$1`, `$2`…), ce qui empêche les injections SQL.

**L'API :**

| Action | Requête |
|---|---|
| Lister (avec filtres) | `GET /conseils?categorie=…&ville=…` |
| Lire un conseil | `GET /conseils/:id` |
| Créer | `POST /conseils` |
| Modifier | `PUT /conseils/:id` |
| Supprimer | `DELETE /conseils/:id` |
| État de santé | `GET /health` |

**La base de données.** Une seule table, `conseils` : `id`, `titre`, `categorie`, `ville`, `prix`, `contenu`, `auteur`, `latitude`, `longitude` et deux dates. Les règles importantes sont vérifiées deux fois : dans le backend, pour renvoyer un message clair, et dans la base elle-même avec des contraintes `CHECK` (catégorie autorisée, prix positif, coordonnées valides). Le backend crée la table au démarrage et met à jour une ancienne version de la table si besoin. C'est ce qui nous a permis d'ajouter la catégorie « À visiter » et la carte sans perdre les données.

**La page web.** Une seule page HTML, sans framework : le JavaScript appelle l'API et construit les fiches. Le style est volontairement nordique et sobre : blanc « neige », bleu nuit, vert aurore boréale, une couleur par catégorie.

**La carte.** Nous utilisons [Leaflet](https://leafletjs.com/), une petite bibliothèque libre, avec les fonds de carte OpenStreetMap. Leaflet est copié dans l'image du frontend : la page ne dépend d'aucun site externe pour fonctionner, seuls les fonds de carte viennent d'Internet. Un conseil sans coordonnées est placé au centre de sa ville (en plus pâle) pour apparaître quand même sur la carte.

---

## 4. Ce que fait Kubernetes pour nous

| Ressource | Pourquoi on l'utilise |
|---|---|
| **Namespace** `petit-finlandais` | Toutes nos ressources sont rangées au même endroit ; une commande suffit pour tout supprimer. |
| **Deployment** (×3) | On décrit l'état voulu (« 2 pods frontend ») et Kubernetes le maintient, même si un pod tombe. |
| **Service** | Donne un nom fixe (`backend-service`, `database-service`) devant des pods qui, eux, changent d'adresse. |
| **NodePort / ClusterIP** | Le frontend (30081) et le backend (30080) sont joignables pour les tests ; la base est en ClusterIP, donc **invisible hors du cluster**. |
| **Secret** | Le nom de la base, l'utilisateur et le mot de passe ne sont écrits nulle part dans le code : Kubernetes les injecte dans les pods. |
| **PersistentVolumeClaim** | Les données sont sur un disque à part, pas dans le conteneur : supprimer le pod de la base ne les efface pas. |
| **readinessProbe** | Kubernetes n'envoie du trafic au backend que lorsque `/health` répond, donc quand la base est joignable. |

```mermaid
flowchart TB
    DEP["Deployment backend<br/>« je veux N pods »"] --> RS["ReplicaSet<br/>crée / supprime des pods"]
    RS --> P1["Pod backend 1"]
    RS --> P2["Pod backend 2"]
    RS --> P3["Pod backend 3"]
    SVC["Service backend-service"] -. "répartit les requêtes<br/>entre les pods prêts" .-> P1
    SVC -.-> P2
    SVC -.-> P3
```

---

## 5. La preuve que ça marche

Tout tourne dans la VM Rocky Linux créée par `02_SETUP` (Vagrant), avec Minikube v1.39.0 et Kubernetes v1.37.0.

**Le déploiement.** Les trois Deployments sont prêts, le volume est attaché (`Bound`) et la base n'est exposée qu'en interne :

```text
deployment.apps/backend    1/1     1            1
deployment.apps/database   1/1     1            1
deployment.apps/frontend   2/2     2            2

service/backend-service    NodePort    3000:30080/TCP
service/database-service   ClusterIP   5432/TCP
service/frontend-service   NodePort    80:30081/TCP

persistentvolumeclaim/database-pvc   Bound   1Gi   RWO
secret/database-secret               Opaque  3
```

**Les tests automatiques.** `scripts/smoke-test.sh` passe par Nginx, comme le navigateur, et teste tout le cycle de vie d'un conseil. Les 12 tests passent :

```text
OK : Backend pret (/health)
OK : Frontend (page HTML)
OK : Frontend -> Backend (/api/)
OK : Creer (POST /conseils -> 201)
OK : Lister / Lire / Modifier (avec position GPS) / Filtrer
OK : Supprimer (DELETE -> 204, puis GET -> 404)
OK : Validation (donnees invalides -> 400)
OK : Validation (position incomplete -> 400)
OK : Frontend (Leaflet pour la carte)
```

**Les données sont bien dans PostgreSQL :**

```text
  categorie  | conseils | avec_gps
-------------+----------+----------
 a_visiter   |        8 |        6
 bons_plans  |        4 |        1
 logement    |        4 |        0
 transport   |        5 |        2
 vocabulaire |        3 |        0
```

**La persistance.** Nous avons supprimé le pod de la base. Kubernetes en a recréé un nouveau, qui a remonté le même volume, et les 24 conseils étaient toujours là :

```text
avant : {"app":"Le Petit Finlandais","conseils":24}
pod "database-6678474b78-9wvdw" deleted
NAME                        READY   STATUS    AGE
database-6678474b78-8jg6m   1/1     Running   17s     ← nouveau pod
après : {"app":"Le Petit Finlandais","conseils":24}
```

**La mise à l'échelle (pour aller plus loin).** Une commande suffit pour passer de 1 à 3 backends :

```bash
kubectl scale deployment/backend -n petit-finlandais --replicas=3
```

Le Deployment transmet le chiffre 3 à son ReplicaSet, qui crée les deux pods manquants. Le backend indique dans chaque réponse quel pod l'a traitée (champ `pod` et en-tête `X-Pod`). Sur 30 requêtes, les trois pods ont répondu :

```text
  11 "pod":"backend-6868c79c9b-76f2m"
   7 "pod":"backend-6868c79c9b-gtgsk"
  12 "pod":"backend-6868c79c9b-wc74q"
```

Un détail observé : juste après le passage à 3, les nouveaux pods ne reçoivent rien pendant quelques secondes. Le Service attend qu'ils soient déclarés « prêts » (readinessProbe) avant de leur envoyer du trafic.

---

## 6. Ce qui nous a posé problème

- **Les scripts qui refusaient de se lancer** (`$'\r': command not found`). Git sous Windows avait converti les fins de ligne en format Windows. Un fichier `.gitattributes` force maintenant le format Linux pour les scripts `.sh`.
- **Docker Hub qui nous bloquait** (`429 Too Many Requests`) : trop de téléchargements anonymes. Nous avons pris les images de base sur le miroir de Google (`mirror.gcr.io`). Pendant ce temps, Kubernetes a **gardé l'ancienne version en ligne** : les nouveaux pods ne démarraient pas, donc les anciens n'ont pas été arrêtés. L'application n'a jamais été coupée.
- **Nginx qui plantait après un redémarrage de la VM** (`host not found in upstream "backend-service"`). Au démarrage, le DNS du cluster n'était pas encore prêt. Kubernetes a relancé Nginx tout seul jusqu'à ce que ça marche, et nous l'avons vu dans la colonne `RESTARTS`.
- **Des sondes trop impatientes.** Par défaut, Kubernetes attend 1 seconde la réponse d'une sonde ; quand la VM ralentissait, des pods passaient à tort « non prêts ». Nous avons mis 3 secondes.
- **Le port-forward qui s'arrête.** Il est attaché à un pod précis : quand ce pod est remplacé (nouvelle version, redémarrage), il faut relancer la commande.

---

## 7. En résumé

Le Petit Finlandais tient ses promesses : on publie, modifie, supprime et retrouve des conseils, en liste ou sur une carte, et les données survivent à la perte d'un pod. Côté Kubernetes, le projet nous a surtout montré que **décrire l'état voulu** plutôt que lancer des conteneurs à la main change tout. Quand un pod tombe, qu'une image manque ou que la VM redémarre, le cluster se répare tout seul ou protège la version qui marche.

Si nous avions plus de temps, nous ajouterions des comptes utilisateurs, pour savoir qui a écrit quoi, et un système de votes, pour faire remonter les meilleurs conseils.

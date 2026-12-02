# Le Petit Finlandais

Projet final du module **Virtualisation & Conteneurisation** (ESIEA Paris, 2026), réalisé en binôme : une application microservices sur Kubernetes (Minikube), sur le thème de la Finlande, en souvenir de nos 4 mois d'échange universitaire là-bas.

Application à trois composants déployée sur Minikube : un frontend Nginx, un backend Node.js et une base PostgreSQL avec volume persistant.

## Contenu

| Dossier | Contenu |
|---|---|
| `02_SETUP/` | VM Rocky Linux 9 (Vagrant + `postinstall.sh`) : Docker, Minikube v1.39.0, kubectl v1.37.0 |
| `04_PROJET_FINAL/` | L'application (backend, frontend, manifests `k8s/`, script de test) et l'énoncé |

## Démarrage rapide

Prérequis sous Windows : VirtualBox, Vagrant et Git.

```powershell
git clone https://github.com/rockmane78/esiea-k8s-projet-final.git
cd esiea-k8s-projet-final\02_SETUP
vagrant up
vagrant ssh
```

Puis suivre [04_PROJET_FINAL/README.md](04_PROJET_FINAL/README.md) dans la VM : `minikube start`, build des images, `kubectl apply -f k8s/`, tests et test de persistance.

L'application est ensuite accessible depuis Windows sur http://192.168.56.11:8081 (via `kubectl port-forward`).

> Le Vagrantfile nomme la VM `ESIEA-Rocky9-Docker-Lab` dans VirtualBox : une seule VM de ce nom peut exister sur une machine.

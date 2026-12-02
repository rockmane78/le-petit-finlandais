# 🛠️ Guide de Configuration de l'Environnement

## 📋 Vue d'ensemble

Ce guide vous accompagne dans la mise en place de l'environnement de travail complet pour les travaux pratiques de **Virtualisation & Conteneurisation ESIEA**.

**💻 Environnement de Travail :**
Nous travaillerons entièrement dans **Visual Studio Code** en utilisant le terminal intégré. Vous devrez créer un projet VS Code pour organiser vos travaux pratiques.

Vous allez configurer :
- ✅ **Visual Studio Code** comme IDE principal
- ✅ **Git** pour cloner et mettre à jour le dépôt du TP
- ✅ **Compte GitLab ESIEA** authentifié (accès au dépôt du cours)
- ✅ **VirtualBox** pour la virtualisation
- ✅ **Vagrant** pour la gestion automatisée de VM
- ✅ **VM Rocky Linux 9 (node1)** avec Docker préinstallé
- ✅ **Environnement de développement optimisé** prêt pour les labs

## 📁 Fichiers de Configuration

Le Setup_Guide contient les fichiers prêts à utiliser :

### 📝 Configuration VM
```bash
# Vagrantfile - Configuration VM Rocky Linux 9 optimisée
# - 1 VM unique (node1) au lieu de 3
# - 4 GB RAM allouée automatiquement
# - IP fixe : 192.168.56.11
# - Docker + ZSH pré-installés
./Vagrantfile
```

### 🐳 Script Installation
```bash
# install_docker.sh - Installation automatique complète
# - Docker CE + Docker Compose v2
# - Node.js 18 + npm pour frontend
# - ZSH optionnel (si ENABLE_ZSH="true")
# - Configuration réseau et utilisateurs
./install_docker.sh
```

## 📦 Installation et Configuration Complète

### 💻 Prérequis Matériels

**Configuration recommandée :**
- **💾 RAM** : 8 GB recommandés (4 GB minimum)
- **💿 Espace disque** : 10 GB libres minimum
- **⚡ Processeur** : CPU avec virtualisation (Intel VT-x ou AMD-V)
- **🌐 Internet** : Connexion stable pour téléchargements (~2 GB)

### 🔽 Étape 1 : Téléchargements Requis

**Visual Studio Code** : https://code.visualstudio.com/download
**Git** : https://git-scm.com/downloads
**VirtualBox 7.0+** : https://www.virtualbox.org/wiki/Downloads  
**Vagrant 2.4+** : https://www.vagrantup.com/downloads

### 🏗️ Étape 2 : Installation

1. **Installer VS Code** - Votre environnement de développement principal
2. **Installer Git** - Nécessaire pour cloner et mettre à jour le dépôt du TP
3. **Installer VirtualBox** - Pour la virtualisation (accepter tous les drivers)
4. **Installer Vagrant** - Pour l'automatisation des VMs (redémarrer après installation)

### 🔐 Étape 3 : Authentification GitLab ESIEA

Le dépôt du TP est hébergé sur le GitLab de l'école (`gitlab.esiea.fr`). Avant de cloner, assurez-vous d'être authentifié :

```bash
# Vérifier que Git est bien installé
git --version   # Doit afficher git version 2.x ou supérieur

# Configurer votre identité (une seule fois par machine)
git config --global user.name "Prenom Nom"
git config --global user.email "prenom.nom@esiea.fr"
```

- Connectez-vous une première fois sur https://gitlab.esiea.fr avec vos identifiants ESIEA pour vérifier votre accès au dépôt.
- Lors du premier `git clone`/`git pull` en HTTPS, Git vous demandera votre identifiant et votre mot de passe (ou un token d'accès personnel si l'authentification par mot de passe est désactivée).

### ⚙️ Étape 4 : Configuration Automatique

**1. Créer et organiser le projet dans VS Code**

- Créez d'abord un dossier vide pour le projet (par ex. `c:\ESIEA-Virtu-Container`)
- Ouvrez **VS Code**, puis **Fichier → Ouvrir le dossier...** et sélectionnez `c:\ESIEA-Virtu-Container`
- Ouvrez un terminal intégré dans VS Code : **Terminal → Nouveau terminal** (ou `` Ctrl+` ``)

**2. Cloner le dépôt du TP depuis le terminal intégré**

```bash
# Cloner le dépôt (demande vos identifiants GitLab si pas déjà authentifié)
git clone https://gitlab.esiea.fr/faical.najar/esiea_virtu_container.git
cd esiea_virtu_container/02_SETUP
```

**3. Lancer l'environnement (installation automatique Docker + dépendances)**

```bash
vagrant up
```

**4. Se connecter à la VM**

```bash
vagrant ssh
```

**🔄 Mettre à jour le dépôt plus tard** (si des changements sont poussés sur GitLab) :
```bash
cd esiea_virtu_container
git pull origin main
```

## 🚨 Dépannage Rapide

### Problème : "Virtualisation non disponible"
```bash
# Solution : Redémarrer → BIOS → Activer Intel VT-x/AMD-V
# Rechercher "Virtualization Technology" ou "VT-x" dans le BIOS
```

### Problème : "Hyper-V conflit" (Windows)
```powershell
# Solution : Désactiver Hyper-V
dism.exe /Online /Disable-Feature:Microsoft-Hyper-V-All
# Puis redémarrer l'ordinateur
```

### Problème : "Permission denied"
```bash
# Solution : Lancer VS Code en tant qu'administrateur
# Clic droit sur VS Code → "Exécuter en tant qu'administrateur"
```

### Problème : "Vagrant command not found"
```bash
# Solution : Redémarrer complètement après installation Vagrant
# Vérifier avec :
vagrant --version
```


## 🚀 Accès à la VM

### Connexion depuis Setup_Guide
```bash
# Connexion rapide (depuis Setup_Guide)
vagrant ssh
```

### Connexion SSH directe
```bash
# Adresse IP de la VM
ssh vagrant@192.168.56.11
# Mot de passe : vagrant
```

---

**⚡ Objectif :** À la fin de ce guide, vous aurez un environnement Docker fonctionnel dans une VM Rocky Linux 9 unique, optimisé et prêt pour tous les labs du cours !
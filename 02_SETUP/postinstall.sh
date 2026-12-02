#!/usr/bin/env bash
# =============================================================================
# ESIEA - Virtualisation & Conteneurisation
# Script d'installation automatique Docker pour Rocky Linux 9
# =============================================================================
#
# Description:
#   Ce script automatise l'installation complete d'un environnement de 
#   developpement Docker + Kubernetes (Minikube) sur Rocky Linux 9 pour les
#   travaux pratiques ESIEA et le projet final (04_PROJET_FINAL).
#
# Fonctionnalites:
#   - Installation Docker CE + Docker Compose v2
#   - Configuration reseau et securite
#   - Installation kubectl + Minikube (driver docker)
#   - Installation Node.js + npm + yarn, OpenJDK + Maven
#   - Configuration SSH avec authentification par mot de passe
#   - Installation optionnelle de Zsh + Oh My Zsh
#   - Outils de developpement et utilitaires
#
# Variables d'environnement:
#   ENABLE_ZSH=true|false    # Installation de Zsh (defaut du script: true;
#                            # le Vagrantfile le definit a false par defaut)
#   NODEJS_MAJOR=24          # Version majeure Node.js (defaut: 24)
#   JAVA_MAJOR=25            # Version majeure Java/OpenJDK + Maven (defaut: 25, LTS)
#
# Utilisation depuis Vagrant:
#   Automatique lors du provisioning de la VM
#
# =============================================================================

# Configuration stricte du script
set -euo pipefail

# Variables globales
readonly SCRIPT_NAME="[ESIEA-Docker-Setup]"
readonly LOG_INFO="[INFO]"
readonly LOG_WARN="[WARN]"
readonly LOG_ERROR="[ERROR]" 
readonly LOG_SUCCESS="[SUCCESS]"

# Variables d'environnement avec valeurs par defaut
readonly ENABLE_ZSH="${ENABLE_ZSH:-true}"
readonly NODEJS_MAJOR="${NODEJS_MAJOR:-24}"
readonly JAVA_MAJOR="${JAVA_MAJOR:-25}"

# =============================================================================
# FONCTIONS UTILITAIRES
# =============================================================================

# Fonction de logging avec couleurs
log_info() {
    echo -e "\033[34m${LOG_INFO}\033[0m $*"
}

log_warn() {
    echo -e "\033[33m${LOG_WARN}\033[0m $*" >&2
}

log_error() {
    echo -e "\033[31m${LOG_ERROR}\033[0m $*" >&2
}

log_success() {
    echo -e "\033[32m${LOG_SUCCESS}\033[0m $*"
}

# Installe uniquement les paquets RPM absents.
# Evite une transaction dnf (et le telechargement des metadonnees) quand
# tout est deja installe : un nouveau 'vagrant provision' est alors rapide.
dnf_install_missing() {
    local missing=()
    local pkg
    for pkg in "$@"; do
        rpm -q "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
    done
    if (( ${#missing[@]} > 0 )); then
        log_info "Installation des paquets : ${missing[*]}"
        dnf -y install --setopt=install_weak_deps=False --quiet "${missing[@]}"
    else
        log_info "Deja installes : $*"
    fi
}

# Verification des prerequis systeme
check_prerequisites() {
    log_info "Verification des prerequis systeme..."
    
    # Verifier que nous sommes sur Rocky Linux 9
    if [[ ! -f /etc/os-release ]]; then
        log_error "Fichier /etc/os-release introuvable"
        exit 1
    fi
    
    . /etc/os-release
    log_info "Systeme detecte: $NAME $VERSION ($ID $VERSION_ID)"
    if [[ "$ID" != "rocky" || "$VERSION_ID" != 9.* ]]; then
        log_error "Ce script necessite Rocky Linux 9 (detecte: $ID $VERSION_ID)"
        exit 1
    fi
    
    # Verifier les privileges root
    if [[ $EUID -ne 0 ]]; then
        log_error "Ce script doit etre execute en tant que root"
        exit 1
    fi
}

# =============================================================================
# DEBUT DU SCRIPT PRINCIPAL
# =============================================================================

main() {
    echo "=============================================="
    echo "${SCRIPT_NAME}"
    echo "   Installation environnement Docker ESIEA"
    echo "=============================================="
    
    check_prerequisites

    # =========================================================================
    # ETAPE 1: MISE A JOUR DU SYSTEME
    # =========================================================================
    
    # Telechargements paralleles + miroir le plus rapide (fait une seule fois).
    # Le cache des metadonnees est rafraichi automatiquement par dnf si besoin.
    log_info "Optimisation de DNF (telechargements paralleles)..."
    grep -q '^max_parallel_downloads' /etc/dnf/dnf.conf || echo 'max_parallel_downloads=10' >> /etc/dnf/dnf.conf
    grep -q '^fastestmirror' /etc/dnf/dnf.conf || echo 'fastestmirror=True' >> /etc/dnf/dnf.conf

    # Mise a jour complete : la box generic/rocky9 est plus ancienne que les depots.
    # Sans cela, installer des paquets met a jour certaines bibliotheques (ex: OpenSSL)
    # sans les programmes qui en dependent (ex: sshd -> "OpenSSL version mismatch").
    log_info "Mise a jour du systeme (peut prendre quelques minutes)..."
    dnf -y upgrade --refresh --quiet

    # =========================================================================  
    # ETAPE 2: INSTALLATION DES DEPENDANCES DE BASE
    # =========================================================================
    
    log_info "Installation des paquets de base requis..."
    dnf_install_missing \
        dnf-plugins-core \
        ca-certificates \
        curl \
        git \
        wget \
        iptables \
        iptables-services \
        openssh-server \
        util-linux-user

    # =========================================================================
    # ETAPE 3: CONFIGURATION SSH
    # =========================================================================
    
    log_info "Activation et configuration du service SSH..."
    systemctl enable --now sshd

    # =========================================================================
    # ETAPE 4: INSTALLATION DE DOCKER CE
    # =========================================================================
    
    if command -v docker >/dev/null 2>&1; then
        # Pas de mise a jour automatique : plus rapide, et la version de Docker
        # reste stable pendant le module (mise a jour manuelle : sudo dnf update docker-ce)
        log_info "Docker deja installe ($(docker --version))"
    else
        log_info "Installation de Docker CE..."
        
        # Ajout du depot officiel Docker CE
        dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo
        rpm --import https://download.docker.com/linux/centos/gpg 2>/dev/null || true
        
        # Installation Docker CE + plugins essentiels
        dnf install -y \
            docker-ce \
            docker-ce-cli \
            containerd.io \
            docker-buildx-plugin \
            docker-compose-plugin \
            --quiet
    fi
    
    # =========================================================================
    # ETAPE 5: CONFIGURATION ET DEMARRAGE DOCKER
    # =========================================================================
    
    log_info "Demarrage et activation des services Docker..."
    systemctl start docker
    systemctl enable docker
    
    # Ajout de l'utilisateur vagrant au groupe docker
    log_info "Ajout de l'utilisateur vagrant au groupe docker..."
    usermod -aG docker vagrant 2>/dev/null || log_warn "Utilisateur vagrant introuvable"

    # =========================================================================
    # ETAPE 6: CONFIGURATION DOCKER COMPOSE V2
    # =========================================================================
    
    log_info "Configuration de Docker Compose v2..."
    
    # Verification que Docker est correctement installe
    if ! command -v docker >/dev/null 2>&1; then
        log_error "Docker n'est pas correctement installe"
        exit 1
    fi
    
    # Creation du wrapper legacy pour la compatibilite 'docker-compose'
    log_info "Creation du wrapper de compatibilite docker-compose..."
    if [[ ! -x /usr/local/bin/docker-compose ]]; then
        tee /usr/local/bin/docker-compose >/dev/null <<'EOF'
#!/usr/bin/env bash
# =============================================================================
# Wrapper de compatibilite Docker Compose
# Redirige les commandes 'docker-compose' vers 'docker compose' (v2)
# =============================================================================
exec docker compose "$@"
EOF
        chmod +x /usr/local/bin/docker-compose
    fi
    
    # Creation du lien symbolique dans /usr/bin pour le PATH root
    if [[ ! -x /usr/bin/docker-compose ]]; then
        ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose
    fi

    # =========================================================================
    # ETAPE 6B: INSTALLATION DE MINIKUBE (DRIVER DOCKER)
    # =========================================================================

    # Versions figees (testees avec le projet final) : la derniere version peut changer
    # le comportement (ex: Minikube v1.39 passe a containerd par defaut).
    KUBECTL_VERSION="v1.37.0"
    MINIKUBE_VERSION="v1.39.0"

    log_info "Installation de kubectl ${KUBECTL_VERSION} et Minikube ${MINIKUBE_VERSION} (driver docker)..."

    # Installation de kubectl (necessaire pour piloter le cluster Minikube)
    if ! command -v kubectl >/dev/null 2>&1; then
        curl -fsSLo /usr/local/bin/kubectl \
            "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl"
        chmod +x /usr/local/bin/kubectl
    fi
    # Lien symbolique dans /usr/bin car /usr/local/bin n'est pas garanti dans le PATH root du provisioning
    if [[ ! -x /usr/bin/kubectl ]]; then
        ln -sf /usr/local/bin/kubectl /usr/bin/kubectl
    fi

    # Installation du binaire Minikube (version figee)
    if ! command -v minikube >/dev/null 2>&1; then
        curl -fsSLo /usr/local/bin/minikube \
            "https://storage.googleapis.com/minikube/releases/${MINIKUBE_VERSION}/minikube-linux-amd64"
        chmod +x /usr/local/bin/minikube
    fi
    if [[ ! -x /usr/bin/minikube ]]; then
        ln -sf /usr/local/bin/minikube /usr/bin/minikube
    fi

    if ! command -v minikube >/dev/null 2>&1; then
        log_error "Minikube n'est pas correctement installe"
        exit 1
    fi
    log_success "Minikube $(minikube version --short 2>/dev/null || echo installe)"

    # Minikube necessite d'appartenir au groupe docker : configuration effectuee pour vagrant, pas pour root.
    if id "vagrant" >/dev/null 2>&1; then
        log_info "Configuration du driver Docker par defaut pour Minikube (utilisateur vagrant)..."
        su - vagrant -c "minikube config set driver docker" 2>/dev/null \
            || log_warn "Impossible de definir le driver Docker par defaut pour Minikube"
        # Runtime Docker : permet de construire les images dans Minikube (minikube docker-env)
        su - vagrant -c "minikube config set container-runtime docker" 2>/dev/null \
            || log_warn "Impossible de definir le runtime Docker par defaut pour Minikube"
    else
        log_warn "Utilisateur vagrant introuvable, driver Minikube non configure"
    fi

    # =========================================================================
    # ETAPE 6D: NETTOYAGE DE L'ANCIEN ANSIBLE CONTENEURISE
    # =========================================================================
    # Les versions precedentes de ce script installaient Ansible dans un
    # conteneur (image ansible:latest + wrappers). Le projet final ne
    # l'utilise plus : on supprime ces elements s'ils sont presents.

    if [[ -e /usr/local/bin/ansible-container || -d /opt/esiea-ansible ]]; then
        log_info "Suppression de l'ancien Ansible conteneurise..."
        rm -f /usr/local/bin/ansible-container /usr/local/bin/ansible
        rm -f /usr/local/bin/ansible-playbook /usr/local/bin/ansible-inventory
        rm -rf /opt/esiea-ansible
        docker image rm ansible:latest >/dev/null 2>&1 || true
        sed -i "/^# Ansible s'execute dans un conteneur ephemere\.\$/,/^}/d" /home/vagrant/.bashrc 2>/dev/null || true
        log_success "Ancien Ansible conteneurise supprime"
    fi

    # =========================================================================
    # ETAPE 7: INSTALLATION NODE.JS ET OUTILS DE DEVELOPPEMENT
    # =========================================================================
    
    # Installation uniquement si Node.js absent ou d'une autre version majeure
    if [[ "$(node -v 2>/dev/null | sed -E 's/^v([0-9]+).*/\1/')" == "${NODEJS_MAJOR}" ]]; then
        log_info "Node.js $(node -v) deja installe"
    else
        log_info "Installation de Node.js ${NODEJS_MAJOR}.x via module AppStream..."

        # Reset et activation du module Node.js
        dnf -y module reset nodejs --quiet 2>/dev/null || true
        if ! dnf -y module enable nodejs:${NODEJS_MAJOR} --quiet 2>/dev/null || ! dnf -y install nodejs npm --quiet 2>/dev/null; then
            # Repli sur le depot NodeSource si le stream AppStream n'est pas disponible
            log_warn "Module AppStream nodejs:${NODEJS_MAJOR} indisponible, repli sur NodeSource..."
            curl -fsSL "https://rpm.nodesource.com/setup_${NODEJS_MAJOR}.x" | bash -
            dnf -y install nodejs --quiet
        fi
    fi
    
    # Verification des installations Node.js et npm
    log_info "Verification des versions installees..."
    if ! node -v >/dev/null 2>&1; then
        log_error "Node.js n'est pas correctement installe"
        exit 1
    fi
    
    if ! npm -v >/dev/null 2>&1; then
        log_error "npm n'est pas correctement installe" 
        exit 1
    fi
    
    log_success "Node.js $(node -v) et npm $(npm -v) installes avec succes"
    
    # Installation des outils de developpement globaux
    log_info "Installation des outils de developpement Node.js..."
    
    # Paquets npm globaux : installes une seule fois (etape la plus lente sinon)
    local npm_missing=()
    command -v yarn >/dev/null 2>&1 || npm_missing+=(yarn)
    npm ls -g --depth=0 docker-compose-viz >/dev/null 2>&1 || npm_missing+=(docker-compose-viz)
    if (( ${#npm_missing[@]} > 0 )); then
        # yarn : gestionnaire de paquets alternatif
        # docker-compose-viz : visualisation des architectures
        npm install -g "${npm_missing[@]}" --silent 2>/dev/null || {
            log_warn "Echec de l'installation de ${npm_missing[*]}, continuons sans..."
        }
    else
        log_info "yarn et docker-compose-viz deja installes"
    fi

    # =========================================================================
    # ETAPE 7B: INSTALLATION JAVA (OPENJDK) + MAVEN
    # =========================================================================

    log_info "Installation d'OpenJDK ${JAVA_MAJOR} et Maven (backend Spring Boot)..."

    dnf_install_missing "java-${JAVA_MAJOR}-openjdk" "java-${JAVA_MAJOR}-openjdk-devel" maven

    if ! java -version >/dev/null 2>&1; then
        log_error "Java n'est pas correctement installe"
        exit 1
    fi

    if ! mvn -version >/dev/null 2>&1; then
        log_error "Maven n'est pas correctement installe"
        exit 1
    fi

    # Bascule vers OpenJDK ${JAVA_MAJOR} si plusieurs versions sont installees
    command -v alternatives >/dev/null 2>&1 && alternatives --set java "$(alternatives --display java 2>/dev/null | grep -o "/usr/lib/jvm/[^ ]*java-${JAVA_MAJOR}[^ ]*/bin/java" | head -n1)" 2>/dev/null || true

    log_success "Java $(java -version 2>&1 | head -n1) / Maven $(mvn -version 2>/dev/null | head -n1)"

    # =========================================================================
    # ETAPE 8: CONFIGURATION RESEAU ET SYSTEME
    # =========================================================================
    
    log_info "Configuration reseau pour Docker..."
    
    # Configuration du noyau pour Docker (bridge et forwarding IP)
    tee /etc/sysctl.d/99-docker.conf >/dev/null <<EOF
# Configuration reseau Docker - ESIEA Lab
net.bridge.bridge-nf-call-iptables = 1
net.ipv4.ip_forward = 1
EOF
    
    # Charger le module au demarrage puis appliquer les parametres reseau.
    echo "br_netfilter" > /etc/modules-load.d/br_netfilter.conf
    modprobe br_netfilter
    sysctl --system >/dev/null
    
    # Pare-feu : ouvrir le port 8081 (kubectl port-forward du projet final,
    # acces depuis Windows sur http://192.168.56.11:8081)
    if systemctl is-active --quiet firewalld; then
        firewall-cmd --quiet --permanent --add-port=8081/tcp
        firewall-cmd --quiet --reload
        log_info "Pare-feu : port 8081/tcp ouvert"
    fi
    
    # =========================================================================
    # ETAPE 9: CONFIGURATION CLAVIER ET LOCALISATION
    # =========================================================================
    
    log_info "Configuration du clavier francais..."
    if command -v loadkeys >/dev/null 2>&1; then
        loadkeys fr 2>/dev/null || log_warn "Impossible de charger la disposition clavier francaise"
        echo "KEYMAP=fr" > /etc/vconsole.conf
        log_success "Clavier configure en francais"
    else
        log_warn "loadkeys non disponible, clavier non configure"
    fi
    
    # =========================================================================
    # ETAPE 10: CONFIGURATION SSH SECURISEE
    # =========================================================================
    
    log_info "Configuration SSH avec authentification par mot de passe..."
    
    # Un drop-in place avant les configurations fournisseur garantit cette valeur.
    mkdir -p /etc/ssh/sshd_config.d
    cat > /etc/ssh/sshd_config.d/00-esiea-lab.conf <<'EOF'
PasswordAuthentication yes
EOF
    
    # Suppression des restrictions d'adresses d'ecoute
    sed -i '/^ListenAddress/d' /etc/ssh/sshd_config
    
    # Configuration du mot de passe pour l'utilisateur vagrant
    echo "vagrant:vagrant" | chpasswd
    
    # Redemarrage du service SSH pour appliquer les changements
    systemctl restart sshd
    log_success "Configuration SSH terminee (utilisateur: vagrant, mot de passe: vagrant)"

    # =========================================================================
    # ETAPE 11: INSTALLATION ZSH ET OH MY ZSH (OPTIONNELLE)
    # =========================================================================
    
    if [[ "$ENABLE_ZSH" == "true" ]]; then
        log_info "Installation de Zsh + Oh My Zsh (mode developpeur)..."
        
        # Installation de Zsh
        dnf_install_missing zsh
        
        # Changement du shell par defaut pour vagrant
        if id "vagrant" >/dev/null 2>&1; then
            chsh -s /bin/zsh vagrant
            log_info "Shell par defaut change vers Zsh pour vagrant"
        else
            log_warn "Utilisateur vagrant introuvable, shell non modifie"
        fi
        
        # Installation de Oh My Zsh pour vagrant
        if [[ -d /home/vagrant/.oh-my-zsh ]]; then
            log_info "Oh My Zsh deja installe, configuration des plugins..."
        else
            log_info "Installation de Oh My Zsh pour l'utilisateur vagrant..."
            su - vagrant -c '
                RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
                sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
            ' 2>/dev/null || log_warn "Installation Oh My Zsh : erreur mineure ignoree"
        fi
        
        # Installation du plugin zsh-syntax-highlighting
        if [[ ! -d "/home/vagrant/.oh-my-zsh/custom/plugins/zsh-syntax-highlighting" ]]; then
            log_info "Installation du plugin zsh-syntax-highlighting..."
            su - vagrant -c "
                git clone https://github.com/zsh-users/zsh-syntax-highlighting.git \
                \${ZSH_CUSTOM:-~/.oh-my-zsh/custom}/plugins/zsh-syntax-highlighting
            " 2>/dev/null || log_warn "Plugin zsh-syntax-highlighting : installation echouee"
        fi
        
        # Configuration des plugins et theme
        # (une seule fois : evite d'ajouter le bloc a chaque provisioning)
        if [[ -f /home/vagrant/.zshrc ]] && ! grep -q '^# Configuration ESIEA - Plugins' /home/vagrant/.zshrc; then
            # Desactivation de l'ancienne configuration plugins
            sed -i 's/^plugins=/#&/' /home/vagrant/.zshrc
            
            # Ajout des plugins optimises pour le developpement Docker
            cat >> /home/vagrant/.zshrc <<EOF

# Configuration ESIEA - Plugins pour developpement Docker
plugins=(
    git
    docker
    docker-compose
    colored-man-pages
    aliases
    copyfile
    copypath
    dotenv
    zsh-syntax-highlighting
    jsontools
)
EOF
            
            # Configuration du theme Agnoster
            sed -i "s/^ZSH_THEME=.*/ZSH_THEME='agnoster'/g" /home/vagrant/.zshrc
            
            # Correction des permissions
            chown vagrant:vagrant /home/vagrant/.zshrc
            
            log_success "Zsh configure avec succes (theme: agnoster, plugins Docker actives)"
        fi
    else
        log_info "Installation Zsh desactivee (ENABLE_ZSH=false)"
    fi

    # =========================================================================
    # ETAPE 12: VERIFICATIONS FINALES ET TESTS
    # =========================================================================
    
    log_info "Execution des tests de validation de l'installation..."
    
    # Test Docker
    if ! docker --version >/dev/null 2>&1; then
        log_error "Docker n'est pas correctement installe ou accessible"
        exit 1
    fi
    log_success "Docker: $(docker --version)"
    
    # Test Docker Compose v2
    if ! docker compose version >/dev/null 2>&1; then
        log_error "Docker Compose v2 n'est pas correctement installe"
        exit 1
    fi
    log_success "Docker Compose: $(docker compose version --short)"
    
    # Test wrapper docker-compose legacy
    if docker-compose version >/dev/null 2>&1; then
        log_success "Wrapper docker-compose legacy fonctionnel"
    else
        log_warn "Wrapper docker-compose legacy non fonctionnel (non critique)"
    fi
    
    if ! minikube version >/dev/null 2>&1; then
        log_error "Minikube n'est pas correctement installe ou accessible"
        exit 1
    fi
    log_success "Minikube: $(minikube version --short 2>/dev/null || minikube version | head -n1)"

    if ! kubectl version --client >/dev/null 2>&1; then
        log_error "kubectl n'est pas correctement installe"
        exit 1
    fi
    log_success "kubectl: $(kubectl version --client 2>/dev/null | head -n1)"
    
    # Test Java / Maven
    if ! java -version >/dev/null 2>&1 || ! mvn -version >/dev/null 2>&1; then
        log_error "Java/Maven ne sont pas correctement installes"
        exit 1
    fi
    log_success "Java/Maven: $(java -version 2>&1 | head -n1)"
    
    # Test services systeme
    if ! systemctl is-active --quiet docker; then
        log_error "Service Docker inactif"
        exit 1
    fi
    log_success "Service Docker actif et en cours d'execution"
    
    if ! systemctl is-active --quiet sshd; then
        log_error "Service SSH inactif"
        exit 1
    fi
    log_success "Service SSH actif et configure"
    
    # =========================================================================
    # RECAPITULATIF DE L'INSTALLATION
    # =========================================================================
    
    # Detection de l'adresse IP privee
    local ip_address
    ip_address=$(ip -4 -o addr show enp0s8 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1)
    ip_address="${ip_address:-192.168.56.11}"
    
    echo ""
    echo "=============================================="
    echo "${LOG_SUCCESS} INSTALLATION TERMINEE"
    echo "=============================================="
    echo ""
    echo "Composants installes:"
    echo "   - Docker CE $(docker --version | cut -d' ' -f3 | tr -d ',')"
    echo "   - Docker Compose v2"
    echo "   - Minikube (driver docker) + kubectl"
    echo "   - Node.js $(node -v) + npm $(npm -v)"
    echo "   - Java $(java -version 2>&1 | head -n1 | grep -o '"[^"]*"') + Maven $(mvn -version 2>/dev/null | head -n1 | awk '{print $3}')"
    echo "   - Git, curl, wget et outils essentiels"
    if [[ "$ENABLE_ZSH" == "true" ]]; then
        echo "   - Zsh + Oh My Zsh (theme agnoster)"
    fi
    echo ""
    echo "Acces reseau:"
    echo "   - Adresse IP: ${ip_address}"
    echo "   - SSH: ssh vagrant@${ip_address} (mot de passe: vagrant)"
    echo ""
    echo "Commandes utiles:"
    echo "   - docker --version"
    echo "   - docker compose --version"
    echo "   - docker ps"
    echo "   - minikube start --driver=docker --container-runtime=docker --cpus=4 --memory=6144 --profile=minikube  # Demarrer le cluster (utilisateur vagrant)"
    echo "   - minikube status  # Etat du cluster"
    echo "   - minikube profile list  # Liste des profils Minikube"
    echo "   - kubectl config current-context  # Contexte kubectl actif"
    echo "   - kubectl cluster-info  # Infos du cluster"
    echo "   - kubectl get nodes -o wide  # Liste detaillee des noeuds"
    echo "   - kubectl get pods -A  # Pods de tous les namespaces"
    echo "   - kubectl get events -A --sort-by=.metadata.creationTimestamp  # Evenements du cluster"
    echo "   - cd /vagrant  # Acces aux fichiers partages"
    echo "   - cd /vagrant/04_PROJET_FINAL  # Projet final (microservices sur Minikube)"
    echo ""

}

# =============================================================================
# EXECUTION DU SCRIPT PRINCIPAL
# =============================================================================

# Appel de la fonction principale
main "$@"
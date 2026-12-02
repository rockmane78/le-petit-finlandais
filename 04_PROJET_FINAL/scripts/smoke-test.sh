#!/usr/bin/env bash
# Tests HTTP de l'application deployee dans Minikube.
# A lancer depuis la VM, dans le dossier du projet :
#   bash scripts/smoke-test.sh
# Ecrit un rapport dans rapports/tests.txt et sort en erreur si un test echoue.

set -euo pipefail

NAMESPACE="${NAMESPACE:-microservice}"
MINIKUBE_PROFILE="${MINIKUBE_PROFILE:-minikube}"
BACKEND_PORT="${BACKEND_PORT:-30080}"
FRONTEND_PORT="${FRONTEND_PORT:-30081}"
EXPECTED_TEXT="${EXPECTED_TEXT:-Hello from the backend}"
REPORT_DIR="${REPORT_DIR:-rapports}"

ip="$(minikube ip --profile="${MINIKUBE_PROFILE}")"
mkdir -p "${REPORT_DIR}"
report="${REPORT_DIR}/tests.txt"
: > "${report}"

log() { echo "$*" | tee -a "${report}"; }

# check <nom> <url> <texte attendu> : 10 essais espaces de 3 s
check() {
    local name="$1" url="$2" expected="$3" body
    for _ in $(seq 1 10); do
        if body="$(curl -fsS --max-time 5 "${url}" 2>/dev/null)" \
            && grep -qi -- "${expected}" <<<"${body}"; then
            log "${name} : OK (${url})"
            return 0
        fi
        sleep 3
    done
    log "${name} : ECHEC (${url}, texte attendu : ${expected})"
    return 1
}

log "Date   : $(date -Iseconds)"

status=0
check "Backend" "http://${ip}:${BACKEND_PORT}/" "${EXPECTED_TEXT}" || status=1
check "Frontend" "http://${ip}:${FRONTEND_PORT}/" "<html" || status=1
check "Frontend -> Backend (/api/)" "http://${ip}:${FRONTEND_PORT}/api/" "${EXPECTED_TEXT}" || status=1
check "Backend -> Base de donnees" "http://${ip}:${BACKEND_PORT}/" "\"visits\":" || status=1

log ""
kubectl get pods -n "${NAMESPACE}" -o wide | tee -a "${report}"

exit "${status}"

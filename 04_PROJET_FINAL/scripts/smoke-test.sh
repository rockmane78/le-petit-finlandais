#!/usr/bin/env bash
# Tests HTTP de Le Petit Finlandais deploye dans Minikube.
# A lancer depuis la VM, dans le dossier du projet :
#   bash scripts/smoke-test.sh
# Verifie les 3 composants puis le CRUD complet sur un conseil de test
# (cree puis supprime : la base reste propre).
# Ecrit un rapport dans rapports/tests.txt et sort en erreur si un test echoue.

set -euo pipefail

NAMESPACE="${NAMESPACE:-petit-finlandais}"
MINIKUBE_PROFILE="${MINIKUBE_PROFILE:-minikube}"
BACKEND_PORT="${BACKEND_PORT:-30080}"
FRONTEND_PORT="${FRONTEND_PORT:-30081}"
REPORT_DIR="${REPORT_DIR:-rapports}"

ip="$(minikube ip --profile="${MINIKUBE_PROFILE}")"
BACKEND="http://${ip}:${BACKEND_PORT}"
API="http://${ip}:${FRONTEND_PORT}/api"   # en passant par Nginx, comme le navigateur

mkdir -p "${REPORT_DIR}"
report="${REPORT_DIR}/tests.txt"
: > "${report}"

log() { echo "$*" | tee -a "${report}"; }

status=0
ok()   { log "OK     : $1"; }
fail() { log "ECHEC  : $1"; status=1; }

# check <nom> <url> <texte attendu> : 10 essais espaces de 3 s (le temps que les pods soient prets)
check() {
    local name="$1" url="$2" expected="$3" body
    for _ in $(seq 1 10); do
        if body="$(curl -fsS --max-time 5 "${url}" 2>/dev/null)" \
            && grep -qi -- "${expected}" <<<"${body}"; then
            ok "${name} (${url})"
            return 0
        fi
        sleep 3
    done
    fail "${name} (${url}, texte attendu : ${expected})"
    return 1
}

# req <methode> <url> [corps json] : affiche "<code HTTP>" puis le corps sur la ligne suivante
req() {
    local method="$1" url="$2" data="${3:-}"
    # "|| true" : une erreur reseau donne un code 000 au lieu d'arreter le script
    if [[ -n "${data}" ]]; then
        curl -sS --max-time 5 -X "${method}" -H 'Content-Type: application/json' \
            -d "${data}" -w '\n%{http_code}' "${url}" || true
    else
        curl -sS --max-time 5 -X "${method}" -w '\n%{http_code}' "${url}" || true
    fi | { body="$(cat)"; echo "${body##*$'\n'}"; echo "${body%$'\n'*}"; }
}

log "Date : $(date -Iseconds)"
log ""
log "== Composants =="
check "Backend pret (/health)" "${BACKEND}/health" '"status":"ok"' || true
check "Frontend (page HTML)" "http://${ip}:${FRONTEND_PORT}/" "Le Petit Finlandais" || true
check "Frontend -> Backend (/api/)" "${API}/" '"app":"Le Petit Finlandais"' || true

log ""
log "== CRUD sur un conseil de test (via Nginx /api/) =="
titre="Conseil de test $(date +%s)"

# CREER
out="$(req POST "${API}/conseils" \
    "{\"titre\":\"${titre}\",\"categorie\":\"transport\",\"ville\":\"Helsinki\",\"prix\":2.95,\"contenu\":\"Cree par smoke-test.sh\"}")"
code="$(head -1 <<<"${out}")"; body="$(tail -n +2 <<<"${out}")"
id="$(grep -o '"id":[0-9]*' <<<"${body}" | head -1 | cut -d: -f2 || true)"
if [[ "${code}" == "201" && -n "${id}" ]]; then ok "Creer (POST /conseils -> 201, id ${id})"; else fail "Creer (code ${code}) ${body}"; fi

if [[ -n "${id}" ]]; then
    # LISTER
    out="$(req GET "${API}/conseils")"
    if [[ "$(head -1 <<<"${out}")" == "200" ]] && grep -q "${titre}" <<<"${out}"; then
        ok "Lister (GET /conseils contient le conseil)"
    else fail "Lister"; fi

    # LIRE
    out="$(req GET "${API}/conseils/${id}")"
    if [[ "$(head -1 <<<"${out}")" == "200" ]] && grep -q '"prix":2.95' <<<"${out}"; then
        ok "Lire (GET /conseils/${id})"
    else fail "Lire ${out}"; fi

    # MODIFIER
    out="$(req PUT "${API}/conseils/${id}" \
        "{\"titre\":\"${titre} (modifie)\",\"categorie\":\"a_visiter\",\"ville\":\"Tampere\",\"prix\":0,\"contenu\":\"Modifie par smoke-test.sh\",\"latitude\":61.4978,\"longitude\":23.761}")"
    if [[ "$(head -1 <<<"${out}")" == "200" ]] && grep -q '"ville":"Tampere"' <<<"${out}" \
        && grep -q '"latitude":61.4978' <<<"${out}"; then
        ok "Modifier (PUT /conseils/${id}, avec position GPS)"
    else fail "Modifier ${out}"; fi

    # FILTRER
    out="$(req GET "${API}/conseils?categorie=a_visiter&ville=tampere")"
    if grep -q "${titre} (modifie)" <<<"${out}"; then
        ok "Filtrer (categorie=a_visiter & ville=tampere)"
    else fail "Filtrer"; fi

    # SUPPRIMER
    out="$(req DELETE "${API}/conseils/${id}")"
    code_get="$(req GET "${API}/conseils/${id}" | head -1)"
    if [[ "$(head -1 <<<"${out}")" == "204" && "${code_get}" == "404" ]]; then
        ok "Supprimer (DELETE -> 204, puis GET -> 404)"
    else fail "Supprimer (DELETE $(head -1 <<<"${out}"), GET ${code_get})"; fi
fi

# VALIDATION : un conseil sans titre ni categorie valide est refuse
out="$(req POST "${API}/conseils" '{"titre":"","categorie":"inconnue","ville":"Oulu","contenu":"x"}')"
if [[ "$(head -1 <<<"${out}")" == "400" ]]; then ok "Validation (donnees invalides -> 400)"; else fail "Validation ${out}"; fi

# VALIDATION : une position incomplete (latitude sans longitude) est refusee
out="$(req POST "${API}/conseils" '{"titre":"t","categorie":"logement","ville":"Oulu","contenu":"x","latitude":65}')"
if [[ "$(head -1 <<<"${out}")" == "400" ]]; then ok "Validation (position incomplete -> 400)"; else fail "Validation position ${out}"; fi

# CARTE : la bibliotheque Leaflet est servie par Nginx
check "Frontend (Leaflet pour la carte)" "http://${ip}:${FRONTEND_PORT}/vendor/leaflet/leaflet.js" "Leaflet" || true

log ""
kubectl get pods -n "${NAMESPACE}" -o wide | tee -a "${report}"

exit "${status}"

#!/usr/bin/env bash
# Ajoute les conseils d'exemple de scripts/donnees-exemple.jsonl (un conseil JSON par ligne)
# en passant par l'API, comme le ferait la page web.
# A lancer depuis la VM, dans le dossier du projet :
#   bash scripts/donnees-exemple.sh
# Un conseil dont le titre existe deja n'est pas ajoute une seconde fois :
# le script peut etre relance sans creer de doublons.

set -euo pipefail

MINIKUBE_PROFILE="${MINIKUBE_PROFILE:-minikube}"
FRONTEND_PORT="${FRONTEND_PORT:-30081}"
FICHIER="${1:-$(dirname "$0")/donnees-exemple.jsonl}"

API="http://$(minikube ip --profile="${MINIKUBE_PROFILE}"):${FRONTEND_PORT}/api"
existants="$(curl -fsS --max-time 10 "${API}/conseils")"

ajoutes=0
ignores=0
while IFS= read -r ligne || [[ -n "${ligne}" ]]; do
    [[ -z "${ligne}" ]] && continue
    titre="$(sed -n 's/.*"titre":"\([^"]*\)".*/\1/p' <<<"${ligne}")"
    if grep -qF "\"titre\":\"${titre}\"" <<<"${existants}"; then
        echo "deja present : ${titre}"
        ignores=$((ignores + 1))
        continue
    fi
    code="$(curl -sS --max-time 10 -o /dev/null -w '%{http_code}' -X POST \
        -H 'Content-Type: application/json' --data-binary "${ligne}" "${API}/conseils")"
    if [[ "${code}" == "201" ]]; then
        echo "ajoute      : ${titre}"
        ajoutes=$((ajoutes + 1))
    else
        echo "ERREUR ${code} : ${titre}" >&2
        exit 1
    fi
done < "${FICHIER}"

echo "${ajoutes} conseil(s) ajoute(s), ${ignores} deja present(s)."

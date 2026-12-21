#!/usr/bin/env bash
#
# setup-redirector.sh
# Crea e avvia il container "redirector": nginx che fa da reverse proxy
# verso https://www.binaryworld.it, in ascolto su <HOST_IP>:9999.
#
# Uso:
#   ./setup-redirector.sh            # avvia (build se serve + run)
#   ./setup-redirector.sh stop       # ferma e rimuove il container
#   ./setup-redirector.sh restart    # stop + start
#   ./setup-redirector.sh logs       # segue i log di nginx
#
set -euo pipefail

# ---- Parametri configurabili -------------------------------------------------
HOST_IP="${HOST_IP:-192.168.0.1}"    # indirizzo dell'host su cui esporre il servizio
HOST_PORT="${HOST_PORT:-9999}"       # porta host
CONTAINER_NAME="redirector"
IMAGE_NAME="redirector:latest"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CERT_DIR="${SCRIPT_DIR}/certs"
# -----------------------------------------------------------------------------

log() { printf '\033[1;32m[redirector]\033[0m %s\n' "$*"; }
err() { printf '\033[1;31m[redirector]\033[0m %s\n' "$*" >&2; }

# Rileva docker vs podman
if command -v docker >/dev/null 2>&1; then
    ENGINE="docker"
elif command -v podman >/dev/null 2>&1; then
    ENGINE="podman"
else
    err "Nessun container engine trovato (docker o podman)."
    exit 1
fi

gen_cert() {
    if [[ -f "${CERT_DIR}/cert.pem" && -f "${CERT_DIR}/key.pem" ]]; then
        log "Certificato già presente in ${CERT_DIR}, lo riuso."
        return
    fi
    log "Genero certificato self-signed per ${HOST_IP}..."
    mkdir -p "${CERT_DIR}"
    openssl req -x509 -newkey rsa:2048 -nodes -days 365 \
        -keyout "${CERT_DIR}/key.pem" \
        -out    "${CERT_DIR}/cert.pem" \
        -subj   "/CN=${HOST_IP}" \
        -addext "subjectAltName=IP:${HOST_IP}" 2>/dev/null
    chmod 600 "${CERT_DIR}/key.pem"
}

build_image() {
    log "Build dell'immagine ${IMAGE_NAME}..."
    "${ENGINE}" build -t "${IMAGE_NAME}" "${SCRIPT_DIR}"
}

stop_container() {
    if "${ENGINE}" ps -a --format '{{.Names}}' | grep -qx "${CONTAINER_NAME}"; then
        log "Fermo e rimuovo il container ${CONTAINER_NAME}..."
        "${ENGINE}" rm -f "${CONTAINER_NAME}" >/dev/null
    else
        log "Nessun container ${CONTAINER_NAME} in esecuzione."
    fi
}

start_container() {
    gen_cert
    build_image
    stop_container
    log "Avvio ${CONTAINER_NAME} su ${HOST_IP}:${HOST_PORT} -> https://www.binaryworld.it"
    "${ENGINE}" run -d \
        --name "${CONTAINER_NAME}" \
        --restart unless-stopped \
        -p "${HOST_IP}:${HOST_PORT}:443" \
        -v "${CERT_DIR}:/etc/nginx/certs:ro" \
        "${IMAGE_NAME}" >/dev/null
    log "Fatto. Prova da un altro host:  https://${HOST_IP}:${HOST_PORT}"
    log "(certificato self-signed: il browser mostrerà un avviso da accettare)"
}

case "${1:-start}" in
    start)   start_container ;;
    stop)    stop_container ;;
    restart) stop_container; start_container ;;
    logs)    "${ENGINE}" logs -f "${CONTAINER_NAME}" ;;
    *)       err "Argomento sconosciuto: $1 (usa: start|stop|restart|logs)"; exit 1 ;;
esac

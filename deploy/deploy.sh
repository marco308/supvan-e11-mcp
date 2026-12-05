#!/bin/bash
# Deploy the label service on the Bluetooth host (run there, from a checkout).
# Settings come from deploy/.env (copy .env.example). IMAGE_TAG defaults to
# the checked-out commit, which CI has built and pushed.
set -euo pipefail
cd "$(dirname "$0")"
if [[ ! -f .env ]]; then
    echo "deploy/.env is missing; copy deploy/.env.example and fill it in" >&2
    exit 1
fi
set -a
. ./.env
set +a
: "${LABEL_HOST:?set LABEL_HOST in deploy/.env}"
export LABEL_NODE="${LABEL_NODE:-$(docker info --format '{{.Name}}')}"
export IMAGE_TAG="${IMAGE_TAG:-$(git rev-parse HEAD)}"
export NGINX_CONF_HASH="$(sha256sum nginx.conf | cut -c1-12)"
if [[ ! -s secrets/clients.json ]]; then
    echo "No client tokens yet; add one with: deploy/tokens.py add <client-name>" >&2
fi
# LABEL_COMPOSE_FILE: a local variant of compose.yml, e.g. one that stays off
# the Swarm overlay network (a Compose container on an overlay can lose its
# attachment when it restarts).
compose_file="${LABEL_COMPOSE_FILE:-compose.yml}"
docker compose -f "$compose_file" pull
docker compose -f "$compose_file" up -d

# The nginx front door is a Swarm stack, and only a manager can deploy one.
# The Bluetooth host may be a worker: then send this step to SWARM_MANAGER if
# it's set, or say how to run it from a machine that can reach a manager.
# Swarm reads stack.yml and nginx.conf here, on the client, so any checkout of
# the same commit will do.
# LABEL_PROXY=none: something else (a Traefik file route, say) already sends
# LABEL_HOST to port 8799, and a second router for the same host would clash.
if [[ "${LABEL_PROXY:-swarm}" == "none" ]]; then
    echo "Proxy stack not deployed (LABEL_PROXY=none)."
elif [[ -n "${SWARM_MANAGER:-}" ]]; then
    docker -H "$SWARM_MANAGER" stack deploy -c stack.yml labels-proxy
elif [[ "$(docker info --format '{{.Swarm.ControlAvailable}}')" == "true" ]]; then
    docker stack deploy -c stack.yml labels-proxy
else
    cat >&2 <<MSG

The service is updated. The proxy stack was skipped: this node isn't a Swarm
manager and SWARM_MANAGER isn't set. It only needs deploying when
deploy/stack.yml or deploy/nginx.conf changed (set LABEL_PROXY=none if
something else routes LABEL_HOST); then run this from a checkout
of $(git rev-parse --short HEAD) on a machine that can reach a manager:

  LABEL_HOST=$LABEL_HOST LABEL_NODE=$LABEL_NODE NGINX_CONF_HASH=$NGINX_CONF_HASH \\
    docker -H ssh://<manager> stack deploy -c deploy/stack.yml labels-proxy
MSG
fi

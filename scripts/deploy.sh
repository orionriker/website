#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source $SCRIPT_DIR/helper.sh

usage() {
  cat <<EOF
Usage: $0 [options]
  -h, --help  Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      echo "Error: invalid option $1" >&2
      exit 1
      ;;
    *)
      echo "Error: unexpected argument $1" >&2
      exit 1
      ;;
  esac
  shift
done

if [[ $# -gt 0 ]]; then
  echo "Error: unexpected argument $1" >&2
  exit 1
fi

# check required tools
command -v ssh >/dev/null || { echo "Error: openssh package is required"; deployment_failed; }
command -v rsync >/dev/null || { echo "Error: rsync package is required"; deployment_failed; }

# Load variables from .env.deploy
if [[ -f .env.deploy ]]; then
  # shellcheck disable=SC2046
  export $(grep -E '^(DOCKER_TAG|USE_KUBERNETES|SSH_KEY|SSH_USER|SSH_HOST|SSH_PORT|REMOTE_PATH)=' .env.deploy | xargs)
else
  echo "Error: .env.deploy not found" >&2
  deployment_failed
fi

[ -z "$PACKAGE_NAME" ] && echo "Error: package name cannot be empty\! Please set in your package.json" && deployment_failed
[ -z "$PACKAGE_VERSION" ] && echo "Error: package version cannot be empty\! Please set in your package.json" && deployment_failed
[ -z "$USE_KUBERNETES" ] && echo "Error: USE_KUBERNETES cannot be empty\! Please set in your .env.deploy" && deployment_failed
[ -z "$SSH_KEY" ] && echo "Error: SSH_KEY cannot be empty\! Please set in your .env.deploy" && deployment_failed
[ -z "$SSH_USER" ] && echo "Error: SSH_USER cannot be empty\! Please set in your .env.deploy" && deployment_failed
[ -z "$SSH_HOST" ] && echo "Error: SSH_HOST cannot be empty\! Please set in your .env.deploy" && deployment_failed
[ -z "$SSH_PORT" ] && echo "Error: SSH_PORT cannot be empty\! Please set in your .env.deploy" && deployment_failed
[ -z "$REMOTE_PATH" ] && echo "Error: REMOTE_PATH cannot be empty\! Please set in your .env.deploy" && deployment_failed

echo ""
echo -e "Package: ${CYAN}$PACKAGE_NAME@$PACKAGE_VERSION${NC}"
echo -e "Deploy host: ${CYAN}$SSH_HOST${NC}"
echo ""

SSH_CONTROL_DIR=$(mktemp -d /tmp/bunapp-ssh.XXXXXX)
SSH_CONTROL_PATH="$SSH_CONTROL_DIR/control"
SSH_OPTS=(
  -p "$SSH_PORT"
  -i "$SSH_KEY"
  -o IdentitiesOnly=yes
  -o ControlMaster=auto
  -o "ControlPath=$SSH_CONTROL_PATH"
  -o ControlPersist=60
)
printf -v SSH_RSYNC '%q ' ssh "${SSH_OPTS[@]}"
SSH_RSYNC=${SSH_RSYNC% }
trap clean_up EXIT

if [[ "$USE_KUBERNETES" == "true" ]]; then
  command -v yq >/dev/null || { echo "Error: yq package is required"; deployment_failed; }

  NAMESPACE=$(yq -r '.metadata.namespace // "default"' k8s/*.yaml | head -n1)
  [[ -z "$NAMESPACE" ]] && NAMESPACE=default

  # Transfer Kubernetes manifests
  run_step "Transferring Kubernetes manifests" \
    rsync -az \
      --exclude='*.example' \
      --rsync-path="mkdir -p '$REMOTE_PATH/$PACKAGE_NAME/k8s' && rsync" \
      -e "$SSH_RSYNC" \
      k8s/ \
      "$SSH_USER@$SSH_HOST:$REMOTE_PATH/$PACKAGE_NAME/k8s" \
    || deployment_failed

  # Deploy using kubectl
  run_step "Deploying to Kubernetes on ${CYAN}$SSH_HOST${NC}" \
    ssh "${SSH_OPTS[@]}" "$SSH_USER@$SSH_HOST" "
      set -e
      cd '$REMOTE_PATH/$PACKAGE_NAME'
      kubectl apply -f k8s/
      kubectl rollout status deployment/bunapp-$PACKAGE_NAME -n \"$NAMESPACE\" --timeout=120s
    " || deployment_failed
else
  # Transfer compose.yaml
  run_step "Transferring compose.yaml" \
    rsync -az \
      --rsync-path="mkdir -p '$REMOTE_PATH/$PACKAGE_NAME' && rsync" \
      -e "$SSH_RSYNC" \
      compose.yaml \
      "$SSH_USER@$SSH_HOST:$REMOTE_PATH/$PACKAGE_NAME" \
    || deployment_failed

  # Deploy on remote host
  run_step "Deploying on ${CYAN}$SSH_HOST${NC}" \
    ssh "${SSH_OPTS[@]}" "$SSH_USER@$SSH_HOST" \
    "cd '$REMOTE_PATH/$PACKAGE_NAME' && sudo docker compose up -d --pull always > /dev/null 2>&1 && sudo docker image prune -f > /dev/null 2>&1" || deployment_failed
fi

clean_up

echo ""
echo -e "${GREEN}${CHECK_MARK} Deployment completed successfully!${NC}"
exit 0
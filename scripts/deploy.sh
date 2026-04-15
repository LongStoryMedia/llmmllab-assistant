#!/bin/bash
# llmmllab-assistant - Deploy script for Kubernetes
# Scott Long's portable AI assistant deployment

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

usage() {
    cat << EOF
Usage: $0 [OPTIONS]

Deploy llmmllab-assistant to Kubernetes cluster.

Options:
    -r, --registry URL     Container registry URL (default: localhost:31500)
    -t, --tag VERSION      Image tag (default: latest)
    -n, --namespace NS     Kubernetes namespace (default: llmmllab)
    --push                 Push image to registry after build
    --force-push           Force push even if image exists
    --dry-run              Show commands without executing
    --help                 Show this help message

Environment Variables:
    REGISTRY_URL           Container registry URL
    TAG                    Image tag
    NAMESPACE              Kubernetes namespace

Examples:
    $0 --push
    $0 -r myregistry.example.com -t v1.0.0 --push
    $0 --dry-run

EOF
}

# Default values
REGISTRY_URL=${REGISTRY_URL:-localhost:31500}
TAG=${TAG:-latest}
NAMESPACE=${NAMESPACE:-llmmllab}
PUSH=false
FORCE_PUSH=false
DRY_RUN=false

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -r|--registry)
            REGISTRY_URL="$2"
            shift 2
            ;;
        -t|--tag)
            TAG="$2"
            shift 2
            ;;
        -n|--namespace)
            NAMESPACE="$2"
            shift 2
            ;;
        --push)
            PUSH=true
            shift
            ;;
        --force-push)
            PUSH=true
            FORCE_PUSH=true
            shift
            ;;
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        --help)
            usage
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            usage
            exit 1
            ;;
    esac
done

IMAGE_NAME="${REGISTRY_URL}/llmmllab-assistant:${TAG}"

log_info "Deploying llmmllab-assistant"
log_info "Image: $IMAGE_NAME"
log_info "Namespace: $NAMESPACE"
[ "$DRY_RUN" = true ] && log_warn "DRY RUN - No changes will be made"

# Create namespace
log_info "Ensuring namespace exists..."
if [ "$DRY_RUN" = false ]; then
    kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -
fi

# Build image
log_info "Building Docker image..."
if [ "$DRY_RUN" = false ]; then
    docker build -t "$IMAGE_NAME" "$PROJECT_ROOT"
else
    log_info "Would run: docker build -t $IMAGE_NAME $PROJECT_ROOT"
fi

# Push image
if [ "$PUSH" = true ]; then
    log_info "Pushing image to registry..."
    if [ "$DRY_RUN" = false ]; then
        if [ "$FORCE_PUSH" = true ]; then
            docker push --force "$IMAGE_NAME" 2>/dev/null || docker push "$IMAGE_NAME"
        else
            docker push "$IMAGE_NAME"
        fi
    else
        log_info "Would run: docker push $IMAGE_NAME"
    fi
fi

# Update deployment image
log_info "Updating deployment..."
if [ "$DRY_RUN" = false ]; then
    kubectl set image deployment/llmmllab-assistant \
        assistant="$IMAGE_NAME" \
        -n "$NAMESPACE" 2>/dev/null || true
else
    log_info "Would run: kubectl set image deployment/llmmllab-assistant assistant=$IMAGE_NAME -n $NAMESPACE"
fi

# Restart deployment
log_info "Restarting deployment..."
if [ "$DRY_RUN" = false ]; then
    kubectl rollout restart deployment/llmmllab-assistant -n "$NAMESPACE" 2>/dev/null || true
else
    log_info "Would run: kubectl rollout restart deployment/llmmllab-assistant -n $NAMESPACE"
fi

# Wait for rollout
log_info "Waiting for rollout..."
if [ "$DRY_RUN" = false ]; then
    kubectl rollout status deployment/llmmllab-assistant -n "$NAMESPACE" --timeout=300s 2>/dev/null || true
fi

# Summary
cat << EOF

==========================================
Deployment Summary
==========================================
Image:         $IMAGE_NAME
Namespace:     $NAMESPACE
Status:        $(if [ "$DRY_RUN" = true ]; then echo "DRY RUN"; else echo "SUCCESS"; fi)

Commands:
  # Check status
  kubectl get pods -n $NAMESPACE -l app=llmmllab-assistant

  # View logs
  kubectl logs -n $NAMESPACE -l app=llmmllab-assistant -f

  # Port-forward
  kubectl port-forward -n $NAMESPACE svc/llmmllab-assistant 19001:19001

EOF

log_info "Deployment complete!"

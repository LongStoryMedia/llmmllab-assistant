#!/bin/bash
# Kubernetes installation script for llmmllab-assistant
# Scott Long - Portable AI Assistant Deployment

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Configuration
NAMESPACE=${NAMESPACE:-llmmllab}
REGISTRY=${REGISTRY:-localhost:31500}
TAG=${TAG:-latest}
IMAGE_PULL_POLICY=${IMAGE_PULL_POLICY:-IfNotPresent}
SERVICE_TYPE=${SERVICE_TYPE:-ClusterIP}
USE_GATEWAY_API=${USE_GATEWAY_API:-false}

usage() {
    cat << EOF
Usage: $0 [OPTIONS]

Install llmmllab-assistant to Kubernetes cluster.

Options:
    -n, --namespace NS     Kubernetes namespace (default: llmmllab)
    -r, --registry URL     Container registry URL (default: localhost:31500)
    -t, --tag VERSION      Image tag (default: latest)
    --use-gateway-api      Use Gateway API instead of Ingress
    --create-namespace     Create namespace if it doesn't exist
    --dry-run              Show manifests without applying
    --help                 Show this help message

Environment Variables:
    NAMESPACE              Kubernetes namespace
    REGISTRY               Container registry URL
    TAG                    Image tag
    IMAGE_PULL_POLICY      Image pull policy (default: IfNotPresent)
    SERVICE_TYPE           Service type (default: ClusterIP)
    USE_GATEWAY_API        Use Gateway API (default: false)

Examples:
    $0 --create-namespace
    $0 -n production --registry myregistry.example.com
    $0 --use-gateway-api
    $0 --dry-run

EOF
}

# Parse arguments
CREATE_NAMESPACE=false
DRY_RUN=false

while [[ $# -gt 0 ]]; do
    case $1 in
        -n|--namespace)
            NAMESPACE="$2"
            shift 2
            ;;
        -r|--registry)
            REGISTRY="$2"
            shift 2
            ;;
        -t|--tag)
            TAG="$2"
            shift 2
            ;;
        --use-gateway-api)
            USE_GATEWAY_API=true
            shift
            ;;
        --create-namespace)
            CREATE_NAMESPACE=true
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

log_info "Installing llmmllab-assistant"
log_info "Namespace: $NAMESPACE"
log_info "Registry: $REGISTRY"
log_info "Tag: $TAG"
log_info "Gateway API: $USE_GATEWAY_API"

# Create namespace if requested
if [ "$CREATE_NAMESPACE" = true ]; then
    log_info "Creating namespace: $NAMESPACE"
    kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -
fi

# Create secrets (user must edit secrets.yaml with real values first)
if [ -f "$PROJECT_ROOT/secrets.yaml" ]; then
    log_info "Applying secrets..."
    if [ "$DRY_RUN" = true ]; then
        kubectl apply -f "$PROJECT_ROOT/secrets.yaml" --dry-run=client -n "$NAMESPACE"
    else
        kubectl apply -f "$PROJECT_ROOT/secrets.yaml" -n "$NAMESPACE"
    fi
else
    log_warn "secrets.yaml not found. Create it with real values first."
fi

# Apply PVC
log_info "Applying PersistentVolumeClaim..."
if [ "$DRY_RUN" = true ]; then
    kubectl apply -f "$PROJECT_ROOT/pvc.yaml" --dry-run=client -n "$NAMESPACE"
else
    kubectl apply -f "$PROJECT_ROOT/pvc.yaml" -n "$NAMESPACE"
fi

# Apply ConfigMap
log_info "Applying ConfigMap..."
if [ "$DRY_RUN" = true ]; then
    kubectl apply -f "$PROJECT_ROOT/configmap.yaml" --dry-run=client -n "$NAMESPACE"
else
    kubectl apply -f "$PROJECT_ROOT/configmap.yaml" -n "$NAMESPACE"
fi

# Apply Deployment with environment variable substitution
log_info "Applying Deployment..."
if [ "$DRY_RUN" = true ]; then
    sed -e "s|\${REGISTRY:-localhost:31500}|${REGISTRY}|g" \
        -e "s|\${TAG:-latest}|${TAG}|g" \
        -e "s|\${IMAGE_PULL_POLICY:-IfNotPresent}|${IMAGE_PULL_POLICY}|g" \
        "$PROJECT_ROOT/deployment.yaml" | kubectl apply --dry-run=client -f - -n "$NAMESPACE"
else
    sed -e "s|\${REGISTRY:-localhost:31500}|${REGISTRY}|g" \
        -e "s|\${TAG:-latest}|${TAG}|g" \
        -e "s|\${IMAGE_PULL_POLICY:-IfNotPresent}|${IMAGE_PULL_POLICY}|g" \
        "$PROJECT_ROOT/deployment.yaml" | kubectl apply -f - -n "$NAMESPACE"
fi

# Apply Service
log_info "Applying Service..."
if [ "$DRY_RUN" = true ]; then
    sed -e "s|\${SERVICE_TYPE:-ClusterIP}|${SERVICE_TYPE}|g" \
        "$PROJECT_ROOT/service.yaml" | kubectl apply --dry-run=client -f - -n "$NAMESPACE"
else
    sed -e "s|\${SERVICE_TYPE:-ClusterIP}|${SERVICE_TYPE}|g" \
        "$PROJECT_ROOT/service.yaml" | kubectl apply -f - -n "$NAMESPACE"
fi

# Apply Gateway API if requested
if [ "$USE_GATEWAY_API" = true ]; then
    log_info "Applying Gateway API resources..."
    if [ "$DRY_RUN" = true ]; then
        kubectl apply -f "$PROJECT_ROOT/gateway.yaml" --dry-run=client
    else
        kubectl apply -f "$PROJECT_ROOT/gateway.yaml"
    fi
fi

# Summary
cat << EOF

==========================================
Installation Summary
==========================================
Namespace:     $NAMESPACE
Registry:      $REGISTRY
Tag:           $TAG
Gateway API:   $USE_GATEWAY_API
Status:        $(if [ "$DRY_RUN" = true ]; then echo "DRY RUN"; else echo "SUCCESS"; fi)

Next steps:
  1. Check deployment status:
     kubectl get pods -n $NAMESPACE -l app=llmmllab-assistant

  2. View logs:
     kubectl logs -n $NAMESPACE -l app=llmmllab-assistant -f

  3. Access the assistant:
     - ClusterIP:  http://llmmllab-assistant.$NAMESPACE.svc:19001
     - NodePort:   http://<node-ip>:<node-port>
     - Gateway:    Depends on Gateway configuration

  4. Port-forward for local access:
     kubectl port-forward -n $NAMESPACE svc/llmmllab-assistant 19001:19001

EOF

log_info "Installation complete!"

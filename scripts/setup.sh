#!/bin/bash
# llmmllab-assistant - Setup script for containerized OpenClaw environment
# Scott Long's portable AI assistant setup

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
HOME_DIR="${HOME}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

echo "=========================================="
echo "llmmllab-assistant Setup Script"
echo "=========================================="
echo ""

# Check for required tools
log_info "Checking prerequisites..."

if ! command -v docker &> /dev/null; then
    log_error "Docker is required but not installed."
    log_error "Please install Docker first: https://docs.docker.com/get-docker/"
    exit 1
fi

log_info "Docker version: $(docker --version)"

if ! command -v kubectl &> /dev/null; then
    log_error "kubectl is required but not installed."
    log_error "Please install kubectl first: https://kubernetes.io/docs/tasks/tools/"
    exit 1
fi

log_info "kubectl version: $(kubectl version --client --short 2>/dev/null || kubectl version --client)"

# Check for kubernetes cluster
log_info "Checking Kubernetes cluster..."
if ! kubectl cluster-info &> /dev/null; then
    log_warn "No Kubernetes cluster found. Make sure k3s/kind/minikube is running."
else
    log_info "Kubernetes cluster: $(kubectl cluster-info | head -1)"
fi

# Create .env file if not exists
if [ ! -f "$PROJECT_ROOT/.env" ]; then
    log_info "Creating .env file..."
    cat > "$PROJECT_ROOT/.env" << 'EOF'
# llmmllab-assistant Configuration
# Copy this to .env.local and customize

# Container Registry (your local registry or remote)
REGISTRY_URL=localhost:31500

# Image tag
TAG=latest

# Kubernetes Namespace
NAMESPACE=llmmllab

# OpenClaw Gateway Token (generate with: openssl rand -hex 32)
OPENCLAW_GATEWAY_TOKEN=CHANGE_ME

# llmmllab Model Configuration
ANTHROPIC_AUTH_TOKEN=CHANGE_ME_FROM_ENV_SH
ANTHROPIC_BASE_URL=http://192.168.0.71:8000

# Node.js version
NODE_VERSION=22

# OpenClaw version
OPENCLAW_VERSION=2026.4.14
EOF
    log_info "Created .env file. Edit it with your configuration."
fi

# Load environment variables
if [ -f "$PROJECT_ROOT/.env" ]; then
    log_info "Loading environment from .env..."
    export $(grep -v '^#' "$PROJECT_ROOT/.env" | xargs)
fi

# Build Docker image
log_info "Building Docker image..."
docker build \
    --build-arg OPENCLAW_VERSION="${OPENCLAW_VERSION:-2026.4.14}" \
    -t "${REGISTRY_URL:-localhost:31500}/llmmllab-assistant:${TAG:-latest}" \
    -f "$PROJECT_ROOT/Dockerfile" \
    "$PROJECT_ROOT"

log_info "Docker image built successfully!"

# Create kubernetes namespace
log_info "Creating Kubernetes namespace..."
kubectl create namespace "${NAMESPACE:-llmmllab}" --dry-run=client -o yaml | kubectl apply -f -

# Create secrets
log_info "Creating Kubernetes secrets..."
if [ -f "$PROJECT_ROOT/kubernetes/secrets.yaml" ]; then
    # Update secrets with environment values
    sed -e "s|CHANGE_ME_GENERATE_TOKEN_WITH_OPENSSL|${OPENCLAW_GATEWAY_TOKEN:-CHANGE_ME}|g" \
        -e "s|CHANGE_ME_FROM_ENV_SH|${ANTHROPIC_AUTH_TOKEN:-CHANGE_ME}|g" \
        "$PROJECT_ROOT/kubernetes/secrets.yaml" > "$PROJECT_ROOT/kubernetes/secrets.local.yaml"

    kubectl apply -f "$PROJECT_ROOT/kubernetes/secrets.local.yaml" -n "${NAMESPACE:-llmmllab}"
fi

# Apply Kubernetes manifests
log_info "Applying Kubernetes manifests..."
"$PROJECT_ROOT/kubernetes/install.sh" --create-namespace

# Summary
cat << EOF

==========================================
Setup Complete!
==========================================

Your llmmllab-assistant is now running in Kubernetes.

Commands:
  # Check pod status
  kubectl get pods -n ${NAMESPACE:-llmmllab} -l app=llmmllab-assistant

  # View logs
  kubectl logs -n ${NAMESPACE:-llmmllab} -l app=llmmllab-assistant -f

  # Port-forward for local access
  kubectl port-forward -n ${NAMESPACE:-llmmllab} svc/llmmllab-assistant 19001:19001

  # Access dashboard
  http://localhost:19001

To rebuild and redeploy:
  docker build -t ${REGISTRY_URL:-localhost:31500}/llmmllab-assistant:${TAG:-latest} .
  kubectl rollout restart deployment/llmmllab-assistant -n ${NAMESPACE:-llmmllab}

EOF

log_info "Setup complete!"

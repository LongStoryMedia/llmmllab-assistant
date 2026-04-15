#!/bin/bash
# llmmllab-assistant - Remote installation script
# Run this on a fresh node to deploy from the container image

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Configuration
NAMESPACE=${NAMESPACE:-llmmllab}
REGISTRY_URL=${REGISTRY_URL:-localhost:31500}
TAG=${TAG:-latest}

echo "=========================================="
echo "llmmllab-assistant Remote Installer"
echo "=========================================="
echo ""

# Check prerequisites
log_info "Checking prerequisites..."

if ! command -v kubectl &> /dev/null; then
    log_error "kubectl is required but not installed."
    exit 1
fi

log_info "kubectl version: $(kubectl version --client --short 2>/dev/null || kubectl version --client)"

# Create namespace
log_info "Creating namespace: $NAMESPACE"
kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -

# Create secrets (user must provide these)
log_info "Creating secrets..."
cat << 'SECRETS_EOF' | kubectl apply -f - -n "$NAMESPACE"
apiVersion: v1
kind: Secret
metadata:
  name: assistant-secrets
type: Opaque
stringData:
  gateway-token: "CHANGE_ME_GENERATE_TOKEN_WITH_OPENSSL"
  anthropic-token: "CHANGE_ME_FROM_ENV_SH"
  anthropic-url: "http://192.168.0.71:8000"
SECRETS_EOF

# Create PVC
log_info "Creating PersistentVolumeClaim..."
cat << 'PVC_EOF' | kubectl apply -f - -n "$NAMESPACE"
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: assistant-home-pvc
  labels:
    app: llmmllab-assistant
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 10Gi
PVC_EOF

# Create ConfigMap
log_info "Creating ConfigMap..."
cat << 'CONFIG_EOF' | kubectl apply -f - -n "$NAMESPACE"
apiVersion: v1
kind: ConfigMap
metadata:
  name: assistant-config
data:
  openclaw.json: |
    {
      "agents": {
        "defaults": {
          "workspace": "/home/assistant/.openclaw/workspace",
          "model": "llmmllab/Qwen3_5_122B_A10B"
        }
      },
      "gateway": {
        "mode": "local",
        "port": 19001,
        "auth": {
          "mode": "token"
        }
      }
    }
CONFIG_EOF

# Create deployment
log_info "Creating Deployment..."
cat << DEPLOY_EOF | sed "s|\${REGISTRY_URL}|${REGISTRY_URL}|g; s|\${TAG}|${TAG}|g" | kubectl apply -f - -n "$NAMESPACE"
apiVersion: apps/v1
kind: Deployment
metadata:
  name: llmmllab-assistant
  labels:
    app: llmmllab-assistant
spec:
  replicas: 1
  selector:
    matchLabels:
      app: llmmllab-assistant
  template:
    metadata:
      labels:
        app: llmmllab-assistant
    spec:
      containers:
        - name: assistant
          image: ${REGISTRY_URL}/llmmllab-assistant:${TAG}
          imagePullPolicy: IfNotPresent
          ports:
            - name: gateway
              containerPort: 19001
            - name: browser
              containerPort: 19003
          env:
            - name: OPENCLAW_GATEWAY_TOKEN
              valueFrom:
                secretKeyRef:
                  name: assistant-secrets
                  key: gateway-token
            - name: ANTHROPIC_AUTH_TOKEN
              valueFrom:
                secretKeyRef:
                  name: assistant-secrets
                  key: anthropic-token
            - name: ANTHROPIC_BASE_URL
              valueFrom:
                secretKeyRef:
                  name: assistant-secrets
                  key: anthropic-url
          volumeMounts:
            - name: assistant-home
              mountPath: /home/assistant
            - name: config-volume
              mountPath: /home/assistant/llmmllab-assistant/config
              readOnly: true
          resources:
            requests:
              memory: "2Gi"
              cpu: "1000m"
            limits:
              memory: "8Gi"
              cpu: "4000m"
      volumes:
        - name: assistant-home
          persistentVolumeClaim:
            claimName: assistant-home-pvc
        - name: config-volume
          configMap:
            name: assistant-config
      imagePullSecrets:
        - name: registry-secret
DEPLOY_EOF

# Create service
log_info "Creating Service..."
cat << 'SERVICE_EOF' | kubectl apply -f - -n "$NAMESPACE"
apiVersion: v1
kind: Service
metadata:
  name: llmmllab-assistant
  labels:
    app: llmmllab-assistant
spec:
  type: ClusterIP
  ports:
    - name: gateway
      port: 19001
      targetPort: 19001
    - name: browser
      port: 19003
      targetPort: 19003
  selector:
    app: llmmllab-assistant
SERVICE_EOF

# Summary
cat << EOF

==========================================
Installation Complete!
==========================================

llmmllab-assistant has been deployed to Kubernetes.

Next steps:
  1. Update secrets with real values:
     kubectl edit secret assistant-secrets -n $NAMESPACE

  2. Check pod status:
     kubectl get pods -n $NAMESPACE -l app=llmmllab-assistant

  3. View logs:
     kubectl logs -n $NAMESPACE -l app=llmmllab-assistant -f

  4. Port-forward for local access:
     kubectl port-forward -n $NAMESPACE svc/llmmllab-assistant 19001:19001

  5. Access dashboard:
     http://localhost:19001

EOF

log_info "Installation complete!"

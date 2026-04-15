# llmmllab-assistant

Personal AI assistant environment containerized with OpenClaw and Claude Code configurations.

## Overview

This repository contains the complete setup for a containerized AI assistant environment that includes:

- **OpenClaw** - Personal AI assistant framework with multi-channel support
- **Claude Code** - Configuration and settings from llmmllab-claude-code
- **llmmllab Model Integration** - Uses local Qwen3.5 models via http://192.168.0.71:8000

## Quick Start

### Local Development

```bash
# Clone the repository
git clone https://github.com/LongStoryMedia/llmmllab-assistant.git
cd llmmllab-assistant

# Configure environment
cp .env.example .env
# Edit .env with your configuration

# Run setup script
./scripts/setup.sh
```

### Kubernetes Deployment

```bash
# Install to Kubernetes cluster
./kubernetes/install.sh --create-namespace

# Or with custom settings
NAMESPACE=my-ns REGISTRY=myregistry.io:5000 TAG=v1.0 ./kubernetes/install.sh --create-namespace
```

## Configuration

### Environment Variables

Create a `.env` file with:

```bash
# Container Registry
REGISTRY_URL=localhost:31500
TAG=latest

# Kubernetes
NAMESPACE=llmmllab

# OpenClaw Configuration
OPENCLAW_GATEWAY_TOKEN=<generate-with-openssl-rand-hex-32>

# llmmllab Model Configuration
ANTHROPIC_AUTH_TOKEN=<from-~/llmmllab-claude-code/secrets/env.sh>
ANTHROPIC_BASE_URL=http://192.168.0.71:8000
```

### Secrets Management

Never commit actual secrets to git. Use one of these methods:

1. **Local secrets file** (not committed):
   ```bash
   kubectl create secret generic assistant-secrets \
     --from-env-file=.env.local \
     -n llmmllab
   ```

2. **External secret management** (Vault, AWS Secrets Manager, etc.)

3. **Sealed Secrets** for GitOps workflows

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                      Kubernetes Cluster                      │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│  ┌──────────────────────────────────────────────────────┐   │
│  │  Namespace: llmmllab                                 │   │
│  │                                                       │   │
│  │  ┌─────────────────────────────────────────────┐    │   │
│  │  │  Deployment: llmmllab-assistant             │    │   │
│  │  │  - Container: OpenClaw + Node 22            │    │   │
│  │  │  - Model: Qwen3_5_122B_A10B (local)        │    │   │
│  │  └─────────────────────────────────────────────┘    │   │
│  │                                                       │   │
│  │  ┌─────────────────┐  ┌───────────────────────┐     │   │
│  │  │  PVC: home      │  │  ConfigMap: config    │     │   │
│  │  │  10Gi storage   │  │  openclaw.json        │     │   │
│  │  └─────────────────┘  └───────────────────────┘     │   │
│  │                                                       │   │
│  │  ┌─────────────────────────────────────────────┐    │   │
│  │  │  Service: llmmllab-assistant                │    │   │
│  │  │  - Port 19001: Gateway WebSocket           │    │   │
│  │  │  - Port 19003: Browser Control             │    │   │
│  │  └─────────────────────────────────────────────┘    │   │
│  └──────────────────────────────────────────────────────┘   │
│                                                              │
│  ┌──────────────────────────────────────────────────────┐   │
│  │  Gateway API (Optional)                              │   │
│  │  - Gateway: lsm-gateway                              │   │
│  │  - HTTPRoute: assistant-route                        │   │
│  └──────────────────────────────────────────────────────┘   │
│                                                              │
└─────────────────────────────────────────────────────────────┘
```

## Components

### OpenClaw

- **Gateway**: WebSocket server on port 19001
- **Browser Control**: Port 19003
- **Model**: Qwen3_5_122B_A10B via llmmllab local endpoint
- **Skills**: Email, GitHub, Notion, Weather, Summarize

### Installed Skills

| Skill | Status | Purpose |
|-------|--------|---------|
| github | Ready | GitHub operations |
| himalaya | Ready | Email via IMAP/SMTP |
| notion | Ready | Notion API |
| weather | Ready | Weather forecasts |
| mh-summarize | Ready | Content summarization |
| email-daily-summary | Ready | Daily email digests |

## Kubernetes Resources

| Resource | Name | Purpose |
|----------|------|---------|
| Deployment | llmmllab-assistant | Main application |
| Service | llmmllab-assistant | Cluster networking |
| PVC | assistant-home-pvc | Persistent storage |
| ConfigMap | assistant-config | Application config |
| Secret | assistant-secrets | Sensitive data |
| Gateway | lsm-gateway | Ingress routing (optional) |
| HTTPRoute | assistant-route | Traffic routing (optional) |

## Scripts

| Script | Purpose |
|--------|---------|
| `scripts/setup.sh` | Local development setup |
| `scripts/deploy.sh` | Build and deploy to K8s |
| `scripts/install-remote.sh` | Remote node installation |
| `kubernetes/install.sh` | Kubernetes installation |

## Access

### Port Forwarding

```bash
kubectl port-forward -n llmmllab svc/llmmllab-assistant 19001:19001
```

Then access: http://localhost:19001

### Gateway API

If using Gateway API, configure routes in `kubernetes/gateway.yaml`.

## Building the Image

```bash
# Local build
docker build -t localhost:31500/llmmllab-assistant:latest .

# Push to registry
docker push localhost:31500/llmmllab-assistant:latest

# With custom registry
REGISTRY_URL=myregistry.io TAG=v1.0 docker buildx build \
  --push \
  -t ${REGISTRY_URL}/llmmllab-assistant:${TAG} .
```

## Troubleshooting

### Pod not starting

```bash
kubectl describe pod -n llmmllab -l app=llmmllab-assistant
kubectl logs -n llmmllab -l app=llmmllab-assistant
```

### Check secrets

```bash
kubectl get secret assistant-secrets -n llmmllab -o yaml
```

### PVC issues

```bash
kubectl get pvc -n llmmllab
kubectl describe pvc assistant-home-pvc -n llmmllab
```

## Security

- All secrets should be managed externally
- Use network policies to restrict access
- Enable Pod Security Standards
- Regular security audits with `openclaw security audit`

## License

MIT License - See LICENSE file

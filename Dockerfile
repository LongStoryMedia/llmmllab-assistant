# llmmllab-assistant - Containerized OpenClaw Environment
# Build: docker build -t ${REGISTRY:-localhost:31500}/llmmllab-assistant:${TAG:-latest} .
# Push:  docker push ${REGISTRY:-localhost:31500}/llmmllab-assistant:${TAG:-latest}

FROM ubuntu:22.04

LABEL maintainer="Scott Long <scott@llmmllab.com>"
LABEL description="Personal AI assistant environment with OpenClaw"
LABEL version="1.0.0"

# Prevent interactive prompts during build
ENV DEBIAN_FRONTEND=noninteractive

# ==========================================
# Configuration Environment Variables
# ==========================================
# These can be overridden at runtime or via .env file
ENV REGISTRY_URL=${REGISTRY_URL:-localhost:31500}
ENV NODE_VERSION=${NODE_VERSION:-22}
ENV PYTHON_VERSION=${PYTHON_VERSION:-3.11}

# ==========================================
# System Dependencies
# ==========================================
RUN apt-get update && apt-get install -y --no-install-recommends \
    # Core utilities
    curl \
    wget \
    git \
    vim \
    nano \
    tree \
    jq \
    unzip \
    zip \
    tar \
    gzip \
    # Network tools
    netcat-openbsd \
    iputils-ping \
    dnsutils \
    # Build tools
    build-essential \
    make \
    cmake \
    g++ \
    # Python
    python3 \
    python3-pip \
    python3-venv \
    python3-dev \
    # Node.js prerequisites
    ca-certificates \
    gnupg \
    locales \
    && rm -rf /var/lib/apt/lists/*

# Set locale
RUN locale-gen en_US.UTF-8
ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8

# ==========================================
# Node.js Installation (via NodeSource)
# ==========================================
RUN curl -fsSL https://deb.nodesource.com/setup_${NODE_VERSION}.x | bash - \
    && apt-get install -y nodejs \
    && rm -rf /var/lib/apt/lists/*

# Verify Node.js installation
RUN node --version && npm --version

# ==========================================
# Global npm Packages
# ==========================================
RUN npm install -g \
    npm@latest \
    corepack \
    pnpm \
    && npm cache clean --force

# Enable corepack for bun
RUN corepack enable && corepack prepare bun@latest --activate

# ==========================================
# Python Packages
# ==========================================
RUN pip3 install --no-cache-dir --upgrade pip setuptools wheel

# Install browser-use in a virtual environment
RUN python3 -m venv /opt/browser-use
ENV VIRTUAL_ENV=/opt/browser-use
ENV PATH="/opt/browser-use/bin:$PATH"

RUN pip install --no-cache-dir browser-use

# ==========================================
# Install OpenClaw CLI
# ==========================================
ARG OPENCLAW_VERSION=2026.4.14
RUN npm install -g openclaw@${OPENCLAW_VERSION} \
    && npm cache clean --force

# Verify OpenClaw installation
RUN openclaw --version

# ==========================================
# Create Non-root User
# ==========================================
RUN useradd -m -s /bin/bash assistant \
    && mkdir -p /home/assistant/.openclaw \
    && mkdir -p /home/assistant/.claude \
    && mkdir -p /home/assistant/.local/bin \
    && mkdir -p /home/assistant/llmmllab-assistant \
    && chown -R assistant:assistant /home/assistant

# ==========================================
# Copy Application Files
# ==========================================
COPY --chown=assistant:assistant ./config /home/assistant/llmmllab-assistant/config
COPY --chown=assistant:assistant ./scripts /home/assistant/llmmllab-assistant/scripts
COPY --chown=assistant:assistant ./kubernetes /home/assistant/llmmllab-assistant/kubernetes
COPY --chown=assistant:assistant ./docs /home/assistant/llmmllab-assistant/docs

# Make scripts executable
RUN chmod +x /home/assistant/llmmllab-assistant/scripts/*.sh

# ==========================================
# Set Working Directory
# ==========================================
WORKDIR /home/assistant

# ==========================================
# Health Check
# ==========================================
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD curl -f http://localhost:19001/health || exit 1

# ==========================================
# Expose Ports
# ==========================================
# 19001 - OpenClaw Gateway WebSocket
# 19003 - Browser Control
EXPOSE 19001 19003

# ==========================================
# Default Command
# ==========================================
# The container starts with a bash shell, but can override to run OpenClaw
CMD ["/bin/bash", "-c", "source /home/assistant/llmmllab-assistant/scripts/setup.sh && exec /bin/bash"]

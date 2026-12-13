# syntax=docker/dockerfile:1
FROM node:24-bookworm-slim

ARG PI_VERSION=1.10.0

LABEL org.opencontainers.image.title="pi" \
      org.opencontainers.image.description="pi coding agent (https://pi.dev) im Container" \
      org.opencontainers.image.version="${PI_VERSION}"

RUN apt-get update \
 && apt-get install -y --no-install-recommends bash ca-certificates git ripgrep tini curl \
 && rm -rf /var/lib/apt/lists/*

RUN npm install -g --ignore-scripts "@earendil-works/pi-coding-agent@${PI_VERSION}" \
 && npm cache clean --force

# Das Basis-Image bringt den User "node" (UID/GID 1000) mit.
ENV HOME=/home/node \
    PI_CODING_AGENT_DIR=/home/node/.pi/agent \
    PI_SKIP_VERSION_CHECK=1

# Skills aus dem Repo, eingebunden über "skills" in settings.json
COPY skills/ /opt/pi/skills/

RUN mkdir -p /workspace "${PI_CODING_AGENT_DIR}" \
 && chown -R node:node /workspace /home/node

USER 1000:1000
WORKDIR /workspace

ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["pi"]

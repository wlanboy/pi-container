# syntax=docker/dockerfile:1
FROM node:24-bookworm-slim

ARG PI_VERSION=1.10.0

LABEL org.opencontainers.image.title="pi" \
      org.opencontainers.image.description="pi coding agent (https://pi.dev) im Container" \
      org.opencontainers.image.version="${PI_VERSION}"

# Werkzeuge für die Shell im Container und für Befehle, die das Modell ausführt.
# Debian benennt bat und fd um (batcat, fdfind), die Links stellen die üblichen Namen her.
# yq ist in bookworm der Python-Wrapper um jq (jq-Syntax) und zieht python3 mit.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bash ca-certificates curl git ripgrep tini \
      bat fd-find fzf jq less nano procps tree \
      diffutils file poppler-utils shellcheck tar unzip yq \
 && rm -rf /var/lib/apt/lists/* \
 && ln -s /usr/bin/batcat /usr/local/bin/bat \
 && ln -s /usr/bin/fdfind /usr/local/bin/fd

RUN npm install -g --ignore-scripts "@earendil-works/pi-coding-agent@${PI_VERSION}" \
 && npm cache clean --force

# Das Basis-Image bringt den User "node" (UID/GID 1000) mit.
# EDITOR öffnet pi für den externen Editor, LESS=-R lässt Farben in less durch.
ENV HOME=/home/node \
    PI_CODING_AGENT_DIR=/home/node/.pi/agent \
    PI_SKIP_VERSION_CHECK=1 \
    LANG=C.UTF-8 \
    EDITOR=nano \
    PAGER=less \
    LESS=-R

# Prompt, Farben und Aliase für interaktive Shells
COPY container/bash.bashrc /tmp/pi-bashrc
RUN cat /tmp/pi-bashrc >> /etc/bash.bashrc && rm /tmp/pi-bashrc

# Skills, Prompt-Vorlagen, Themes und die Default-settings.json sind nicht im Image. docker run
# bindet sie aus dem Repo ein, das Helm-Chart aus einer ConfigMap. Die Verzeichnisse unter /opt/pi
# sind nur die Mount-Ziele.
COPY --chmod=755 container/entrypoint.sh /opt/pi/entrypoint.sh

# /workspace gehört je nach Host oder PVC nicht UID 1000. Ohne safe.directory
# verweigert git dort jeden Befehl mit "dubious ownership".
# Die Skel-.bashrc des Basis-Images würde den Prompt aus /etc/bash.bashrc überschreiben.
RUN rm -f /home/node/.bashrc \
 && git config --system safe.directory /workspace \
 && mkdir -p /opt/pi/skills /opt/pi/prompts /opt/pi/themes /opt/pi/defaults \
 && mkdir -p /workspace /reviews "${PI_CODING_AGENT_DIR}" \
 && chown -R node:node /workspace /reviews /home/node

USER 1000:1000
WORKDIR /workspace

ENTRYPOINT ["/usr/bin/tini", "--", "/opt/pi/entrypoint.sh"]
CMD ["pi"]

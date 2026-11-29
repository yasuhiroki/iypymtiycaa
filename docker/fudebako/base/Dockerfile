# syntax=docker/dockerfile:1

FROM ubuntu:26.04

LABEL org.opencontainers.image.authors="yasuhiroki"

ARG DEBIAN_FRONTEND=noninteractive

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# NOTE: Disable Ubuntu's default docker-clean hook so BuildKit apt cache mounts persist downloaded .deb files.
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    rm -f /etc/apt/apt.conf.d/docker-clean \
    && echo 'Binary::apt::APT::Keep-Downloaded-Packages "true";' > /etc/apt/apt.conf.d/keep-cache \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential \
        ca-certificates \
        curl \
        git \
        gnupg \
        jq \
        less \
        locales \
        man-db \
        openssh-client \
        pkg-config \
        python3-dev \
        ripgrep \
        ruby-dev \
        sqlite3 \
        sudo \
        unzip \
        vim \
        zsh \
    && locale-gen en_US.UTF-8 \
    && update-locale LANG=en_US.UTF-8

ENV LANG=en_US.UTF-8 \
    LANGUAGE=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8 \
    TERM=xterm-256color

RUN chsh -s /usr/bin/zsh ubuntu \
    && echo "ubuntu ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/ubuntu \
    && chmod 0440 /etc/sudoers.d/ubuntu \
    && visudo -cf /etc/sudoers.d/ubuntu

USER ubuntu
WORKDIR /home/ubuntu

# NOTE: Pass -y via ZSHEF_DEBIAN_INSTALL_CMD because zshef's default apt invocation prompts in non-interactive builds.
ARG ZSHEF_DEBIAN_INSTALL_CMD="apt-get -y"
ARG BRANCH=master
RUN curl -fsSLO "https://raw.githubusercontent.com/yasuhiroki/iypymtiycaa/refs/heads/${BRANCH}/init.sh" \
        && zsh init.sh "${BRANCH}"

RUN zsh -c 'cd /home/ubuntu/.iypymtiycaa/init/iypymtiycaa/zshef && source load_local_zshef.sh && zshef install && zshef config' \
        && zsh -c 'source ~/.zshrc'

# NOTE: Run commands through a zsh entrypoint so ~/.zshenv sets PATH before exec.
COPY --chmod=0755 <<'EOF' /usr/local/bin/docker-entrypoint.zsh
#!/usr/bin/env zsh
exec "$@"
EOF

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.zsh"]
CMD ["/usr/bin/zsh"]

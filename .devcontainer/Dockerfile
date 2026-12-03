FROM kalilinux/kali-rolling

ENV DEBIAN_FRONTEND=noninteractive
ENV TERM=xterm-256color

RUN apt-get update && apt-get install -y --no-install-recommends \
    kali-linux-headless \
    git git-lfs curl wget ca-certificates \
    nodejs npm \
    docker.io \
    openssh-client jq nano vim sudo \
    iproute2 iputils-ping net-tools dnsutils \
    python3 python3-pip python3-venv \
    qemu-system-x86 qemu-utils ovmf \
    novnc websockify \
    procps psmisc file socat \
    bash-completion \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /vmdata /opt/lab

WORKDIR /workspaces

CMD ["sleep", "infinity"]

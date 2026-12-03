#!/usr/bin/env bash
set -Eeuo pipefail

echo "Checking Kali Linux..."
cat /etc/os-release

echo "Waiting for Docker DinD..."
until docker info >/dev/null 2>&1; do
    sleep 2
done

echo "Docker is ready!"
docker version

chmod +x .devcontainer/*.sh

echo "Checking VM manager..."
bash .devcontainer/manage.sh status

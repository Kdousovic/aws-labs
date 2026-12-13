#!/bin/bash
# Exécuté en root au premier démarrage de l'instance. Journal : /var/log/cloud-init-output.log
set -euxo pipefail
dnf install -y git
git clone --depth 1 https://github.com/Kdousovic/aws-labs.git /opt/aws-labs
cp /opt/aws-labs/lab04/app/taskboard.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now taskboard

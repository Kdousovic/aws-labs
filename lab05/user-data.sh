#!/bin/bash
# Exécuté en root au premier démarrage. Journal : /var/log/cloud-init-output.log
set -euxo pipefail
dnf install -y git python3-pip
git clone --depth 1 https://github.com/Kdousovic/aws-labs.git /opt/aws-labs
python3 -m venv /opt/venv
/opt/venv/bin/pip install boto3

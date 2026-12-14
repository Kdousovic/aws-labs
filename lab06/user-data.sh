#!/bin/bash
# Modèle : les __VALEURS__ sont remplacées avant le lancement. Aucun mot de passe ici.
# Journal sur l'instance : /var/log/cloud-init-output.log
set -euxo pipefail
dnf install -y git python3-pip
git clone --depth 1 https://github.com/Kdousovic/aws-labs.git /opt/aws-labs

python3 -m venv /opt/taskboard-venv
/opt/taskboard-venv/bin/pip install -r /opt/aws-labs/lab06/app/requirements.txt

# Certificats des autorités RDS, pour vérifier la connexion TLS
curl -sSf https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem -o /etc/rds-ca.pem

cat > /etc/taskboard.env <<CONF
DB_HOST=__DB_HOST__
DB_NAME=taskboard
SECRET_ARN=__SECRET_ARN__
AWS_DEFAULT_REGION=us-east-1
CONF

cp /opt/aws-labs/lab06/app/taskboard.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now taskboard

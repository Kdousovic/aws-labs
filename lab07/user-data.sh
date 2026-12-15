#!/bin/bash
# Modèle : __PRENOM__ est remplacé par preparer.sh. Exécuté en root au premier démarrage.
# Journal sur l'instance : /var/log/cloud-init-output.log
set -euxo pipefail
dnf install -y git amazon-cloudwatch-agent

# TaskBoard, version du lab 4
git clone --depth 1 https://github.com/Kdousovic/aws-labs.git /opt/aws-labs
cp /opt/aws-labs/lab04/app/taskboard.service /etc/systemd/system/

# Les lignes d'accès de l'application vont dans un fichier, que l'agent CloudWatch lira
mkdir -p /etc/systemd/system/taskboard.service.d
cat > /etc/systemd/system/taskboard.service.d/journal.conf <<'CONF'
[Service]
Environment=PYTHONUNBUFFERED=1
LogsDirectory=taskboard
StandardOutput=append:/var/log/taskboard/app.log
StandardError=append:/var/log/taskboard/app.log
CONF

systemctl daemon-reload
systemctl enable --now taskboard

# Agent CloudWatch : un flux par instance dans le groupe lab-<prenom>-taskboard
cat > /opt/aws/amazon-cloudwatch-agent/etc/taskboard.json <<'CONF'
{
  "agent": { "run_as_user": "root" },
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          {
            "file_path": "/var/log/taskboard/app.log",
            "log_group_name": "lab-__PRENOM__-taskboard",
            "log_stream_name": "{instance_id}"
          }
        ]
      }
    }
  }
}
CONF
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config -m ec2 -s -c file:/opt/aws/amazon-cloudwatch-agent/etc/taskboard.json

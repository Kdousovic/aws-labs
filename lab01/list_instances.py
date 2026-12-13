"""Liste les instances EC2 du lab (nom commencant par lab-<prenom>-)."""
import os

import boto3

prenom = os.environ["PRENOM"]  # defini par : source env.sh

# boto3 lit AWS_PROFILE et AWS_REGION dans l'environnement
ec2 = boto3.client("ec2")

pages = ec2.get_paginator("describe_instances").paginate(
    Filters=[{"Name": "tag:Name", "Values": [f"lab-{prenom}-*"]}]
)

for page in pages:
    for reservation in page["Reservations"]:
        for instance in reservation["Instances"]:
            nom = next(t["Value"] for t in instance["Tags"] if t["Key"] == "Name")
            print(instance["InstanceId"], instance["State"]["Name"], instance["InstanceType"], nom)

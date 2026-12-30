# Startskript fuer jede neue Instanz.
# Es muss genau das tun, was du bisher per Session Manager gemacht hast.
locals {
  user_data = <<-EOF
    #!/bin/bash
    set -e

    # 1. Docker installieren und starten
    dnf install -y docker
    systemctl enable --now docker
    sudo yum install postgresql15 -y

    # 2. Bei deinem ECR anmelden
    #    Die Instanz hat dafuer die Rolle grocery-ec2-role - Passwort braucht es keins.
    aws ecr get-login-password --region eu-central-1 | \
      docker login --username AWS --password-stdin 221337514631.dkr.ecr.eu-central-1.amazonaws.com

    # 3. Container starten - mit awslogs-Treiber wie gehabt
    docker run -d --name grocerymate \
      --network host --restart unless-stopped \
      --log-driver=awslogs \
      --log-opt awslogs-region=eu-central-1 \
      --log-opt awslogs-group=/grocerymate/app \
    221337514631.dkr.ecr.eu-central-1.amazonaws.com/grocerymate:${var.app_image_tag}

    # 4. CloudWatch-Agent: liefert RAM- und Plattenwerte, die EC2 von aussen nicht sieht.
    #    Steht bewusst NACH dem Container: Scheitert der Agent (set -e), laeuft die App trotzdem.
    #    Die noetigen Rechte kommen aus CloudWatchAgentServerPolicy an grocery-ec2-role.
    dnf install -y amazon-cloudwatch-agent

    # 'JSON' in Anfuehrungszeichen: bash ersetzt im Block nichts.
    # Doppeltes Dollarzeichen: Terraform schreibt daraus ein einfaches fuer den Agenten.
    cat > /opt/aws/amazon-cloudwatch-agent/etc/grocerymate.json <<'JSON'
    {
      "agent": {
        "metrics_collection_interval": 60
      },
      "metrics": {
        "namespace": "CWAgent",
        "append_dimensions": {
          "InstanceId": "$${aws:InstanceId}",
          "AutoScalingGroupName": "$${aws:AutoScalingGroupName}"
        },
        "aggregation_dimensions": [
          ["AutoScalingGroupName"],
          ["AutoScalingGroupName", "path"]
        ],
        "metrics_collected": {
          "mem": {
            "measurement": ["mem_used_percent"]
          },
          "disk": {
            "measurement": ["used_percent"],
            "resources": ["/"]
          }
        }
      }
    }
    JSON

    # Konfiguration laden und Agent starten (-s). Er startet auch nach einem Reboot wieder.
    /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
      -a fetch-config -m ec2 -s \
      -c file:/opt/aws/amazon-cloudwatch-agent/etc/grocerymate.json
  EOF
}

resource "aws_launch_template" "app" {
  name_prefix   = "grocerymate-"
  image_id      = "ami-06121aa3085b6f918" # AMI-ID deiner bisherigen Instanz
  instance_type = "t2.micro"              # welcher Typ laeuft bisher?
  metadata_options {
    http_tokens   = "required" # nur noch mit Token, also IMDSv2
    http_endpoint = "enabled"  # Dienst bleibt an, die App braucht ihn
  }

  iam_instance_profile {
    name = aws_iam_instance_profile.ec2.name # Instanzprofil zur Rolle grocery-ec2-role (iam_sg.tf)
  }

  vpc_security_group_ids = [aws_security_group.ec2.id] # SG der App-Instanzen (iam_sg.tf)

  user_data = base64encode(local.user_data)
}

# In welchen Subnetzen darf die ASG starten?
# Wir holen alle Subnetze der Default-VPC, damit sie ueber mehrere AZs verteilt ist.
data "aws_vpcs" "default" {
  filter {
    name   = "isDefault"
    values = ["true"]
  }
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [one(data.aws_vpcs.default.ids)]
  }
}

resource "aws_autoscaling_group" "app" {
  name                = "grocerymate-asg"
  vpc_zone_identifier = data.aws_subnets.default.ids # mehrere AZs = Multi-AZ

  # HA-Betrieb: 2 Instanzen (Default der Variable). Zum Sparen in
  # terraform.tfvars auf 0 setzen, ohne den Code zu aendern.
  min_size         = var.asg_capacity
  max_size         = 4
  desired_capacity = var.asg_capacity

  # Die ASG haengt neue Instanzen automatisch in die Zielgruppe ein
  target_group_arns = [aws_lb_target_group.app.arn]

  # Entscheidend: Die ASG fragt den Load Balancer, ob die Instanz gesund ist,
  # nicht nur, ob die VM laeuft. Eine EC2 mit totem Container ist fuer AWS
  # naemlich "healthy" - fuer deine Nutzer nicht.
  health_check_type = "ELB"

  # Wie lange darf eine neue Instanz zum Hochfahren brauchen, bevor der
  # Health Check zaehlt? Dein Startskript muss Docker installieren und
  # das Image ziehen - wie lange dauert das wohl?
  health_check_grace_period = 600

  launch_template {
    id = aws_launch_template.app.id
    # Konkrete Versionsnummer statt "$Latest": Aendert sich user_data (z. B. app_image_tag),
    # entsteht eine neue Template-Version, Terraform sieht eine Aenderung an der ASG
    # und loest dadurch den instance_refresh unten aus. Mit "$Latest" bliebe die ASG
    # fuer Terraform unveraendert und es gaebe keinen Refresh.
    version = aws_launch_template.app.latest_version
  }

  # Laufende Instanzen nach und nach durch neue mit dem aktuellen Template ersetzen.
  # Mindestens 50 % der Instanzen bleiben dabei gesund (bei 2 Instanzen: eine nach der anderen).
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
  }

  tag {
    key                 = "Name"
    value               = "grocerymate-asg"
    propagate_at_launch = true # jede neue Instanz bekommt diesen Namen
  }
}

# Bestehende Datenbank unter Terraform-Verwaltung holen
import {
  to = aws_db_instance.app
  id = "postgresql-grocerymate"
}


# ---------------------------------------------
# Von Hand angelegte Rolle und Security Groups unter Terraform-Verwaltung
# (Import am 28.11.2026). Werte exakt wie in AWS, damit nichts ersetzt wird.
# ---------------------------------------------

# ---------- EC2-Rolle und Instanzprofil ----------

import {
  to = aws_iam_role.ec2
  id = "grocery-ec2-role"
}

resource "aws_iam_role" "ec2" {
  name        = "grocery-ec2-role"
  description = "Allows EC2 instances to call AWS services on your behalf."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

import {
  to = aws_iam_instance_profile.ec2
  id = "grocery-ec2-role"
}

# Das Profil ist die "Huelle", ueber die eine EC2-Instanz die Rolle bekommt
resource "aws_iam_instance_profile" "ec2" {
  name = "grocery-ec2-role"
  role = aws_iam_role.ec2.name
}

import {
  to = aws_iam_role_policy_attachment.ssm_core
  id = "grocery-ec2-role/arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Erlaubt Session Manager und "aws ssm send-command" auf den Instanzen
resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# ---------- Security Group der App-Instanzen ----------
# Keine ingress/egress-Bloecke hier: Die Regeln sind eigene Ressourcen.
# Inline-Bloecke wuerden die separat verwaltete Regel ec2_from_alb (https.tf) entfernen.

import {
  to = aws_security_group.ec2
  id = "sg-027dc954495ee88f1"
}

resource "aws_security_group" "ec2" {
  name        = "launch-wizard-2"
  description = "launch-wizard-2 created 2026-09-28T12:36:30.580Z"
  vpc_id      = local.vpc_id
}

import {
  to = aws_vpc_security_group_ingress_rule.ec2_ssh
  id = "sgr-0f14f6551f4e34a6b"
}

# Achtung: SSH aus dem ganzen Internet. Uebernommen wie vorgefunden,
# Zugriff laeuft eigentlich ueber SSM - Kandidat zum Entfernen.
resource "aws_vpc_security_group_ingress_rule" "ec2_ssh" {
  security_group_id = aws_security_group.ec2.id
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
  cidr_ipv4         = "0.0.0.0/0"
}

import {
  to = aws_vpc_security_group_egress_rule.ec2_all
  id = "sgr-07751887b8876f28c"
}

resource "aws_vpc_security_group_egress_rule" "ec2_all" {
  security_group_id = aws_security_group.ec2.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------- Security Group der Datenbank ----------

import {
  to = aws_security_group.rds
  id = "sg-01a37b7001d736c5a"
}

resource "aws_security_group" "rds" {
  name        = "RDS-Grocerymate-SG"
  description = "Created by RDS management console"
  vpc_id      = local.vpc_id
}

import {
  to = aws_vpc_security_group_ingress_rule.rds_from_ec2
  id = "sgr-0d4ba0b0607badcb9"
}

# PostgreSQL nur von den App-Instanzen
resource "aws_vpc_security_group_ingress_rule" "rds_from_ec2" {
  security_group_id            = aws_security_group.rds.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
  referenced_security_group_id = aws_security_group.ec2.id
}

import {
  to = aws_vpc_security_group_egress_rule.rds_all
  id = "sgr-0467a16161dfa685b"
}

resource "aws_vpc_security_group_egress_rule" "rds_all" {
  security_group_id = aws_security_group.rds.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# __generated__ by Terraform
# Please review these resources and move them into your main configuration files.

# __generated__ by Terraform
resource "aws_db_instance" "app" {
  allocated_storage                     = 20
  allow_major_version_upgrade           = null
  apply_immediately                     = true
  auto_minor_version_upgrade            = true
  availability_zone                     = "eu-central-1b"
  backup_retention_period               = 7
  backup_target                         = "region"
  backup_window                         = "02:00-03:00"
  ca_cert_identifier                    = "rds-ca-rsa2048-g1"
  copy_tags_to_snapshot                 = true
  custom_iam_instance_profile           = null
  customer_owned_ip_enabled             = false
  database_insights_mode                = "standard"
  db_subnet_group_name                  = "default-vpc-08e7fe7065ec34bfe"
  dedicated_log_volume                  = false
  delete_automated_backups              = true
  deletion_protection                   = true
  domain                                = null
  domain_auth_secret_arn                = null
  domain_iam_role_name                  = null
  domain_ou                             = null
  enabled_cloudwatch_logs_exports       = []
  engine                                = "postgres"
  engine_lifecycle_support              = "open-source-rds-extended-support-disabled"
  engine_version                        = "18.3"
  final_snapshot_identifier             = "grocerymate-final-2026-11"
  iam_database_authentication_enabled   = false
  identifier                            = "postgresql-grocerymate"
  instance_class                        = "db.t3.micro"
  iops                                  = 0
  kms_key_id                            = "arn:aws:kms:eu-central-1:221337514631:key/01e527f4-ebcc-48b3-a8e4-7e23b152c452"
  license_model                         = "postgresql-license"
  maintenance_window                    = "thu:03:36-thu:04:06"
  manage_master_user_password           = null
  max_allocated_storage                 = 1000
  monitoring_interval                   = 0
  multi_az                              = false
  multi_tenant                          = false
  network_type                          = "IPV4"
  option_group_name                     = "default:postgres-18"
  parameter_group_name                  = "default.postgres18"
  password                              = var.master_db_password
  password_wo                           = null # sensitive
  password_wo_version                   = null
  performance_insights_enabled          = false
  performance_insights_retention_period = 0
  port                                  = 5432
  publicly_accessible                   = false
  region                                = "eu-central-1"
  replicate_source_db                   = null
  skip_final_snapshot                   = false
  storage_encrypted                     = true
  storage_throughput                    = 0
  storage_type                          = "gp2"
  tags                                  = {}
  tags_all                              = {}
  upgrade_storage_config                = null
  username                              = "postgres"
  vpc_security_group_ids                = [aws_security_group.rds.id] # iam_sg.tf
  warning_event_categories              = null
}

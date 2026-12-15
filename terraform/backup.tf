# ---------------------------------------------
# AWS Backup: taeglicher Snapshot-Zeitplan fuer die RDS
# ---------------------------------------------
# Ergaenzt die automatischen RDS-Backups (7 Tage, Point-in-Time Recovery).
# Die Snapshots hier liegen getrennt im Tresor und bleiben auch dann erhalten,
# wenn die Instanz geloescht wird (delete_automated_backups = true in rds.tf
# wuerde die automatischen Backups in dem Fall mitloeschen).

# 1. Tresor: hier landen die Recovery Points
#    Kein kms_key_arn: AWS Backup nimmt den von AWS verwalteten Key aws/backup.
#    Den kann niemand im Konto zur Loeschung vormerken, er bleibt also ueber
#    die ganze Aufbewahrungszeit verfuegbar. RDS-Snapshots behalten ohnehin den
#    Key der Quelldatenbank (aws/rds, ebenfalls von AWS verwaltet).
resource "aws_backup_vault" "rds" {
  name = "grocerymate-vault"
}

# 2. Rolle, mit der AWS Backup die Snapshots anlegen darf
resource "aws_iam_role" "backup" {
  name = "grocerymate-backup-role"

  # Vertrauensrichtlinie: nur der Dienst AWS Backup darf die Rolle annehmen
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "backup.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "backup" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

# 3. Plan: einmal taeglich um 08:00 UTC
#    RDS-Backup-Fenster 02:00-03:00 und Wartung Do 03:36-04:06 sind dann lange vorbei.
#    08:00 UTC = 09:00 MEZ / 10:00 MESZ. (Regelname stammt noch von 05:00; eine
#    Umbenennung wuerde die Regel in AWS aendern, deshalb bleibt er.)
resource "aws_backup_plan" "rds" {
  name = "grocerymate-daily"

  rule {
    rule_name         = "taeglich-0500-utc"
    target_vault_name = aws_backup_vault.rds.name
    schedule          = "cron(0 8 * * ? *)"

    start_window      = 60  # Minuten: Job muss bis 09:00 UTC starten
    completion_window = 180 # Minuten: und bis 11:00 UTC fertig sein

    lifecycle {
      delete_after = 14 # Tage: doppelt so lang wie die 7 Tage PITR
    }
  }
}

# 4. Zuordnung: welche Ressource sichert der Plan?
resource "aws_backup_selection" "rds" {
  name         = "grocerymate-rds"
  plan_id      = aws_backup_plan.rds.id
  iam_role_arn = aws_iam_role.backup.arn

  resources = [aws_db_instance.app.arn]
}

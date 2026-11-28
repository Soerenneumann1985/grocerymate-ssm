# Log-Gruppe für die Container-Logs
# retention_in_days begrenzt die Aufbewahrung -> ohne das liegen Logs ewig und kosten dauerhaft
resource "aws_cloudwatch_log_group" "app" {
  name              = "/grocerymate/app"
  retention_in_days = 7
}

# Erlaubt der EC2-Rolle, Logs nach CloudWatch zu schreiben
resource "aws_iam_role_policy" "cloudwatch_logs" {
  name = "grocerymate-prod-cloudwatch-logs"
  role = "grocery-ec2-role"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ]
      # ":*" = alle Log-Streams innerhalb dieser einen Gruppe, nicht das ganze Konto
      Resource = "${aws_cloudwatch_log_group.app.arn}:*"
    }]
  })
}

# --- Bestehende Ressourcen nachschlagen (legt nichts an) ---

data "aws_db_instance" "db" {
  db_instance_identifier = "postgresql-grocerymate"   # <-- Name aus RDS -> Datenbanken
}

# --- Dashboard ---

# Bestehenden Load Balancer nachschlagen (legt nichts an)
data "aws_lb" "alb" {
  name = "grocerymate-ALB"
}



resource "aws_cloudwatch_dashboard" "app" {
  dashboard_name = "grocerymate-prod"

  dashboard_body = jsonencode({
    widgets = [

      # ---------- Reihe 1: Zahlen auf einen Blick ----------
      {
        type = "metric", x = 0, y = 0, width = 24, height = 3
        properties = {
          title     = "Überblick"
          region    = "eu-central-1"
          view      = "singleValue"
          sparkline = true
          period    = 300
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", data.aws_lb.alb.arn_suffix,
              { stat = "Sum", label = "Requests" }],
            [".", "HTTPCode_Target_5XX_Count", ".", ".",
              { stat = "Sum", label = "5XX-Fehler" }],
            ["AWS/ApplicationELB", "HealthyHostCount",
              "TargetGroup", data.aws_lb_target_group.app.arn_suffix,
              "LoadBalancer", data.aws_lb.alb.arn_suffix,
              { stat = "Minimum", label = "Gesunde Ziele" }],
            ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName",
              aws_autoscaling_group.app.name,
              { stat = "Average", label = "CPU Ø %" }],
            ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier",
              data.aws_db_instance.db.db_instance_identifier,
              { stat = "Maximum", label = "DB-Verbindungen" }],
          ]
        }
      },

      # ---------- Reihe 2 ----------
      {
        type = "metric", x = 0, y = 3, width = 12, height = 6
        properties = {
          title  = "Last und Fehler"
          region = "eu-central-1"
          view   = "timeSeries"
          period = 60
          yAxis = {
            left  = { label = "Requests", showUnits = false, min = 0 }
            right = { label = "Fehler", showUnits = false, min = 0 }
          }
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", data.aws_lb.alb.arn_suffix,
              { stat = "Sum", label = "Requests", color = "#1f77b4" }],
            [".", "HTTPCode_Target_5XX_Count", ".", ".",
              { stat = "Sum", label = "5XX-Fehler", color = "#d62728", yAxis = "right" }],
            [".", "HTTPCode_Target_4XX_Count", ".", ".",
              { stat = "Sum", label = "4XX-Fehler", color = "#ff9900", yAxis = "right" }],
          ]
        }
      },
      {
        type = "metric", x = 12, y = 3, width = 12, height = 6
        properties = {
          title  = "Antwortzeit"
          region = "eu-central-1"
          view   = "timeSeries"
          period = 60
          yAxis  = { left = { label = "Sekunden", showUnits = false, min = 0 } }
          metrics = [
            ["AWS/ApplicationELB", "TargetResponseTime",
              "TargetGroup", data.aws_lb_target_group.app.arn_suffix,
              "LoadBalancer", data.aws_lb.alb.arn_suffix,
              { stat = "Average", label = "Durchschnitt" }],
            ["...", { stat = "p95", label = "95 % schneller als" }],
          ]
        }
      },

      # ---------- Reihe 3 ----------
      {
        type = "metric", x = 0, y = 9, width = 8, height = 6
        properties = {
          title  = "EC2 Auslastung"
          region = "eu-central-1"
          view   = "timeSeries"
          period = 60
          yAxis  = { left = { label = "Prozent", showUnits = false, min = 0, max = 100 } }
          metrics = [
            ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName",
              aws_autoscaling_group.app.name,
              { stat = "Average", label = "CPU" }],
            ["CWAgent", "mem_used_percent", "AutoScalingGroupName",
              aws_autoscaling_group.app.name,
              { stat = "Average", label = "Arbeitsspeicher" }],
          ]
        }
      },
      {
        type = "metric", x = 8, y = 9, width = 8, height = 6
        properties = {
          title  = "Datenbank"
          region = "eu-central-1"
          view   = "timeSeries"
          period = 60
          yAxis = {
            left  = { label = "Verbindungen", showUnits = false, min = 0 }
            right = { label = "CPU %", showUnits = false, min = 0, max = 100 }
          }
          metrics = [
            ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier",
              data.aws_db_instance.db.db_instance_identifier,
              { stat = "Maximum", label = "Verbindungen" }],
            [".", "CPUUtilization", ".", ".",
              { stat = "Average", label = "CPU", yAxis = "right" }],
          ]
        }
      },
      {
        type = "metric", x = 16, y = 9, width = 8, height = 6
        properties = {
          title  = "Freier Speicher der Datenbank"
          region = "eu-central-1"
          view   = "timeSeries"
          period = 60
          metrics = [
            ["AWS/RDS", "FreeableMemory", "DBInstanceIdentifier",
              data.aws_db_instance.db.db_instance_identifier,
              { stat = "Average", label = "Frei" }],
          ]
        }
      },

      # ---------- Reihe 4: Logs ----------
      {
        type = "log", x = 0, y = 15, width = 12, height = 6
        properties = {
          title  = "Fehler in den Logs"
          region = "eu-central-1"
          view   = "table"
          query  = "SOURCE '/grocerymate/app' | fields @timestamp, @message | filter @message like /ERROR|Exception|Traceback/ | sort @timestamp desc | limit 20"
        }
      },
      {
        type = "log", x = 12, y = 15, width = 12, height = 6
        properties = {
          title  = "Letzte Zugriffe"
          region = "eu-central-1"
          view   = "table"
          query  = "SOURCE '/grocerymate/app' | fields @timestamp, @message | sort @timestamp desc | limit 20"
        }
      },

    ]
  })
}

# Zaehlt Zeilen, die auf einen Anwendungsfehler hindeuten
resource "aws_cloudwatch_log_metric_filter" "app_errors" {
  name           = "grocerymate-app-errors"
  log_group_name = aws_cloudwatch_log_group.app.name

  # Das Muster: Zeile enthaelt ERROR ODER Exception ODER Traceback.
  # ?-Praefix = ODER-Verknuepfung. Ohne ? waere es ein UND.
  # Anfuehrungszeichen = Suche nach genau diesem Text, Gross-/Kleinschreibung zaehlt.
  pattern = "?ERROR ?Exception ?Traceback"

  metric_transformation {
    name      = "AppErrorCount"
    namespace = "GroceryMate/AppMetrics"   # eigener Namespace laut Architekturbild
    value     = "1"                        # jede Treffer-Zeile zaehlt 1
    default_value = "0"                    # ohne Treffer 0 melden statt Luecke
    unit      = "Count"
  }
}

# Zweiter Filter: HTTP-500er aus den Zugriffszeilen des Servers
resource "aws_cloudwatch_log_metric_filter" "http_5xx" {
  name           = "grocerymate-http-5xx"
  log_group_name = aws_cloudwatch_log_group.app.name

  # Flask/Werkzeug schreibt Zeilen wie: "GET / HTTP/1.1" 500 -
  pattern = "\" 500 \""

  metric_transformation {
    name          = "Http5xxCount"
    namespace     = "GroceryMate/AppMetrics"
    value         = "1"
    default_value = "0"
    unit          = "Count"
  }
}

# --- SNS: der Briefkasten, an den Alarme ihre Meldung schicken ---

resource "aws_sns_topic" "alerts" {
  name = "grocerymate-alerts"
}

resource "aws_sns_topic_subscription" "mail" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email   # Wert steht in terraform.tfvars (nicht im Repo)
}
# WICHTIG: Nach dem apply kommt eine Bestaetigungsmail von AWS.
# Erst nach Klick auf "Confirm subscription" bekommst du Alarme.

# --- Alarm 1: Anwendungsfehler in den Logs ---
resource "aws_cloudwatch_metric_alarm" "app_errors" {
  alarm_name          = "grocerymate-app-errors"
  alarm_description   = "Fehlerzeilen in den Anwendungslogs"
  namespace           = "GroceryMate/AppMetrics"
  metric_name         = "AppErrorCount"
  statistic           = "Sum"
  period              = 300                       # Fenster: 5 Minuten
  evaluation_periods  = 1                         # ein Fenster reicht zum Ausloesen
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"            # keine Daten = kein Alarm
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]  # auch Entwarnung melden
}

# --- Alarm 2: 5XX am Load Balancer ---
resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name          = "grocerymate-alb-5xx"
  alarm_description   = "Server-Fehler am Load Balancer"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_Target_5XX_Count"
  dimensions          = { LoadBalancer = aws_lb.app.arn_suffix }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 3                         # Einzelfehler nicht sofort melden
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# --- Alarm 3: Arbeitsspeicher der EC2 (braucht den Agenten aus Schritt B) ---
resource "aws_cloudwatch_metric_alarm" "ec2_memory" {
  alarm_name          = "grocerymate-ec2-memory"
  alarm_description   = "Arbeitsspeicher der Instanz laeuft voll"
  namespace           = "CWAgent"
  metric_name         = "mem_used_percent"
  dimensions          = { AutoScalingGroupName = aws_autoscaling_group.app.name }
  statistic           = "Average"                 # Auslastung mittelt man
  period              = 300
  evaluation_periods  = 2                         # zweimal hintereinander, gegen Ausreisser
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "missing"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# Konto-ID und Region nicht hart reinschreiben, sondern von AWS holen

data "aws_region" "current" {}

# Zugriffsrichtlinie des Themas (resource-based policy):
# haengt am Thema selbst und sagt, WER dort veroeffentlichen darf
resource "aws_sns_topic_policy" "alerts" {
  arn = aws_sns_topic.alerts.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # 1) Standardrechte des Kontoinhabers erhalten.
        #    Diese Policy ersetzt die Vorgabe komplett - ohne diesen Block
        #    koenntest du das Thema spaeter schlechter verwalten.
        Sid       = "AllowOwnerManagement"
        Effect    = "Allow"
        Principal = { AWS = data.aws_caller_identity.current.account_id }
        Action = [
          "sns:GetTopicAttributes",
          "sns:SetTopicAttributes",
          "sns:AddPermission",
          "sns:RemovePermission",
          "sns:DeleteTopic",
          "sns:Subscribe",
          "sns:ListSubscriptionsByTopic",
          "sns:Publish"
        ]
        Resource  = aws_sns_topic.alerts.arn
      },
      {
        # 2) Nur der Dienst CloudWatch, nur Publish, nur Alarme
        #    aus diesem Konto und dieser Region.
        Sid       = "AllowCloudWatchAlarmsToPublish"
        Effect    = "Allow"
        Principal = { Service = "cloudwatch.amazonaws.com" }
        Action    = "sns:Publish"
        Resource  = aws_sns_topic.alerts.arn
        Condition = {
          # Welche Quelle darf ausloesen: nur Alarme, Region + Konto fix
          ArnLike = {
            "aws:SourceArn" = "arn:aws:cloudwatch:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:alarm:*"
          }
          # Zweiter Riegel gegen das "Confused Deputy"-Problem
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
        }
      }
    ]
  })
}

# --- Alarm 4: CPU der EC2 ---
resource "aws_cloudwatch_metric_alarm" "ec2_cpu" {
  alarm_name          = "grocerymate-ec2-cpu-high"
  alarm_description   = "CPU der Instanz dauerhaft hoch"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { AutoScalingGroupName = aws_autoscaling_group.app.name }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2            # zweimal hintereinander, Lastspitzen sind normal
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "missing"    # Instanz gestoppt = kein Alarm, nur "keine Daten"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# --- Alarm 5: Ziel hinter dem Load Balancer nicht erreichbar ---
resource "aws_cloudwatch_metric_alarm" "alb_unhealthy" {
  alarm_name          = "grocerymate-alb-unhealthy-hosts"
  alarm_description   = "Health Check des Targets schlaegt fehl"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "UnHealthyHostCount"
  # Diese Metrik braucht ZWEI Dimensionen: Load Balancer UND Zielgruppe
  dimensions = {
    LoadBalancer = aws_lb.app.arn_suffix
    TargetGroup  = data.aws_lb_target_group.app.arn_suffix
  }
  statistic           = "Maximum"    # ein einziges krankes Ziel reicht
  period              = 60           # schneller takten, das ist ein Ausfall
  evaluation_periods  = 2
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "breaching"  # keine Daten heisst hier: etwas stimmt nicht
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

data "aws_lb_target_group" "app" {
  name = "grocerymate-tg"
}

# Erlaubt dem CloudWatch-Agenten, eigene Metriken zu senden (PutMetricData)
resource "aws_iam_role_policy_attachment" "cw_agent" {
  role       = "grocery-ec2-role"
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}


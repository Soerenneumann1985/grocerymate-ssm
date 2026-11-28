variable "db_password" {
  description = "Passwort des PostgreSQL-Benutzers"
  type        = string
  sensitive   = true
}

variable "jwt_secret_key" {
  description = "Geheimer Schlüssel zum Signieren der JWT-Login-Tokens"
  type        = string
  sensitive   = true
}

variable "db_username" {
  type      = string
  sensitive = true
}

variable "db_host" {
  type = string
}

variable "db_name" {
  type = string
}

variable "alert_email" {
  description = "Mail-Adresse, an die SNS die CloudWatch-Alarme schickt"
  type        = string
  sensitive   = true
}

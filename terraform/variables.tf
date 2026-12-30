variable "db_password" {
  description = "Passwort des PostgreSQL-Benutzers"
  type        = string
  sensitive   = true
}
variable "master_db_password" {
  description = "Passwort des Masterusers"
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

variable "asg_capacity" {
  description = "min_size und desired_capacity der ASG. 2 = HA-Betrieb ueber zwei AZs, 0 = Umgebung zum Sparen heruntergefahren"
  type        = number
  default     = 2
}

variable "alert_email" {
  description = "Mail-Adresse, an die SNS die CloudWatch-Alarme schickt"
  type        = string
  sensitive   = true
}

variable "app_image_tag" {
  description = "Tag des Docker-Images, im Deploy = Commit-SHA"
  type        = string
  default     = "latest" # lokal bleibt alles wie bisher
}

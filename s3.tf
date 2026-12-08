# Bestehenden Avatar-Bucket in Terraform übernehmen
import {
  to = aws_s3_bucket.avatars
  id = "sn-grocerymate-avatars"
}

resource "aws_s3_bucket" "avatars" {
  bucket = "sn-grocerymate-avatars"

  tags = {
    Environment = "Dev"
    Name        = "sn-grocerymate-avatars"
  }
}

# Versionierung: alte Dateiversionen bleiben erhalten,
# z. B. nach versehentlichem Löschen oder Überschreiben
resource "aws_s3_bucket_versioning" "avatars" {
  bucket = aws_s3_bucket.avatars.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Alte Dateiversionen: nach 30 Tagen ins günstige Glacier,
# nach 120 Tagen endgültig löschen
resource "aws_s3_bucket_lifecycle_configuration" "avatars" {
  bucket = aws_s3_bucket.avatars.id

  # Versionierung muss vorher aktiv sein
  depends_on = [aws_s3_bucket_versioning.avatars]

  rule {
    id     = "alte-versionen-archivieren"
    status = "Enabled"

    filter {} # gilt für alle Objekte im Bucket

    noncurrent_version_transition {
      noncurrent_days = 30
      storage_class   = "GLACIER"
    }

    noncurrent_version_expiration {
      noncurrent_days = 120 # nicht 90: Glacier berechnet mind. 90 Tage
    }
  }
}

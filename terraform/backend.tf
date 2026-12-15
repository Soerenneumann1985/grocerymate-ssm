terraform {
  backend "s3" {
    bucket       = "grocerymate-tfstate-soeren"    # dein State-Bucket
    key          = "grocerymate/terraform.tfstate" # Pfad der Datei im Bucket
    region       = "eu-central-1"
    encrypt      = true # State verschlüsselt ablegen
    use_lockfile = true # Sperre, damit nie zwei gleichzeitig ändern
  }
}

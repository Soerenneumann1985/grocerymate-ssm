# grocerymate-ssm

[![terraform CI](https://github.com/Soerenneumann1985/grocerymate-ssm/actions/workflows/ci.yml/badge.svg?event=pull_request)](https://github.com/Soerenneumann1985/grocerymate-ssm/actions/workflows/ci.yml)
[![Deploy](https://github.com/Soerenneumann1985/grocerymate-ssm/actions/workflows/deploy.yml/badge.svg?branch=main)](https://github.com/Soerenneumann1985/grocerymate-ssm/actions/workflows/deploy.yml)
![Terraform 1.16.6](https://img.shields.io/badge/Terraform-1.16.6-844FBA?logo=terraform&logoColor=white)

AWS-Infrastruktur für den Online-Shop **GroceryMate** (Flask + React), komplett in Terraform.
Entstanden im Cloud-Engineering-Track bei Masterschool, Region `eu-central-1`.

Zugehörige Repos: [AWS_grocery](https://github.com/Soerenneumann1985/AWS_grocery) (die App) ·
[grocerymate-stats](https://github.com/Soerenneumann1985/grocerymate-stats) (serverloser `/stats`-Endpunkt)

## Features

- **Hochverfügbare App:** Docker-Container in einer Auto Scaling Group über mehrere Availability Zones
- **HTTPS für Nutzer** über CloudFront, dahinter ein Application Load Balancer
- **Keine Geheimnisse im Code:** SSM Parameter Store und Secrets Manager
- **CI/CD** mit GitHub Actions: Prüfung, Freigabe, Health-Check, Anmeldung per OIDC
- **Backups und Monitoring:** AWS Backup, CloudWatch-Dashboard und Alarme per Mail

## Architektur

<img alt="Architekturdiagramm GroceryMate (korrigiert: 3 AZs, CloudFront-ALB-Strecke per HTTP)" src="docs/architektur/GroceryMate_Architekturdiagramm_FINAL.png" />

Warum PostgreSQL statt DynamoDB: [ADR-0001](docs/adr/0001-wahl-der-primaeren-datenbank.md)

## Genutzte AWS-Services

| Dienst | Wofür | Datei in `terraform/` |
|---|---|---|
| CloudFront | HTTPS, leitet an den ALB weiter (Caching aus) | `https.tf` |
| ALB | Verteilt Anfragen, Health Check auf `/` | `https.tf` |
| EC2 Auto Scaling | Amazon Linux 2023, t2.micro, Instance Refresh bei neuem Image | `ha.tf` |
| ECR | Docker-Image der App, Tag = Commit-SHA | `ha.tf`, `oidc.tf` |
| RDS PostgreSQL | Datenbank, verschlüsselt, Löschschutz, 7 Tage Backups | `rds.tf` |
| AWS Backup | Täglicher RDS-Snapshot, 14 Tage Aufbewahrung | `backup.tf` |
| S3 | Avatar-Bilder (versioniert) und Terraform-State | `s3.tf`, `backend.tf` |
| SSM Parameter Store | JWT-Schlüssel und Einstellungen | `main.tf`, `secrets.tf` |
| Secrets Manager | DB-Zugangsdaten | `secrets.tf` |
| Systems Manager | Zugriff auf Instanzen ohne SSH (Session Manager) | `iam_sg.tf` |
| IAM + OIDC | EC2-Rolle und drei Rollen für GitHub Actions | `iam_sg.tf`, `oidc.tf` |
| CloudWatch + SNS | Logs, Dashboard, Alarme, Mail | `monitoring.tf` |

## Requirements

| Was | Version / Hinweis |
|---|---|
| AWS-Account | mit Rechten zum Anlegen der oben genannten Dienste |
| Terraform | 1.16.6 (so in der Deploy-Pipeline); mindestens 1.10 wegen `use_lockfile` |
| AWS Provider | 6.72.0 (festgelegt in `terraform/.terraform.lock.hcl`) |
| AWS CLI | v2, angemeldet am Ziel-Account |
| Docker | nur, um das App-Image von Hand zu bauen |
| Python | lokal nicht nötig; die App läuft im Container mit Python 3.9 |

## Setup und Deploy

> **Wichtig:** Das Projekt ist an meinen AWS-Account gebunden. Ein frischer Checkout läuft
> nur dort ohne Anpassungen (siehe Schritt 2).

### 1. Repo holen und bei AWS anmelden

```bash
git clone https://github.com/Soerenneumann1985/grocerymate-ssm.git
cd grocerymate-ssm
aws sts get-caller-identity   # richtiger Account?
```

### 2. Voraussetzungen im Account

Diese Dinge müssen schon existieren:

- S3-Bucket für den Terraform-State (Name in `terraform/backend.tf`)
- ECR-Repository `grocerymate` mit einem Image der App
- Default-VPC und die RDS-Instanz `postgresql-grocerymate` (wird per `import` übernommen)
- IAM-Rolle `grocery-ec2-role`

Für einen **anderen Account** müssen außerdem die fest eingetragenen Werte angepasst werden:
Account-ID und AMI (`ha.tf`), KMS-Key und DB-Subnetzgruppe (`rds.tf`), Bucket-Namen
(`backend.tf`, `s3.tf`, `https.tf`, `oidc.tf`), GitHub-Repo in den Trust Policies (`oidc.tf`)
sowie die `import`-Blöcke (`imports.tf`, `iam_sg.tf`, `s3.tf`, `ha.tf`).

### 3. Konfiguration anlegen

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # echte Werte eintragen
```

Vorlage: [`terraform/terraform.tfvars.example`](terraform/terraform.tfvars.example)

### 4. Deployen

```bash
terraform init
terraform plan -out=tfplan   # Änderungen lesen, besonders "destroy" und "replace"
terraform apply tfplan
terraform output cloudfront_url
```

Danach die Bestätigungsmail von SNS annehmen, sonst kommen keine Alarme an.

### 5. Danach: nur noch über die Pipeline

1. In GitHub **Variables** anlegen: `AWS_REGION`, `ECR_REPOSITORY`, `APP_REPO`, `APP_BRANCH`,
   `AWS_PUSH_ROLE_ARN`, `AWS_PLAN_ROLE_ARN`, `AWS_DEPLOY_ROLE_ARN`, `DB_USERNAME`, `DB_HOST`,
   `DB_NAME`, `ALERT_EMAIL`
2. **Secrets** anlegen: `DB_PASSWORD`, `JWT_SECRET_KEY`, `TFPLAN_PASSPHRASE`
3. Environment `production` mit sich selbst als Reviewer anlegen
4. Pull Request öffnen: [`ci.yml`](.github/workflows/ci.yml) prüft `fmt`, `validate` und `plan`
5. Nach dem Merge: [`deploy.yml`](.github/workflows/deploy.yml) baut das Image, erstellt den Plan,
   wartet auf Freigabe, führt `apply` aus und prüft `/health`

> Die Pipeline kennt die lokale `terraform.tfvars` nicht. Sie nutzt für `asg_capacity` den
> Standardwert aus `variables.tf` (derzeit `2`). Zwei Wege zu deployen überschreiben sich
> gegenseitig.

## Konfiguration und Secrets

| Wert | Quelle beim Deploy | Ablage in AWS |
|---|---|---|
| JWT-Schlüssel | lokal `terraform.tfvars`, Pipeline GitHub-Secret | SSM Parameter Store (`SecureString`) |
| DB-Zugangsdaten | lokal `terraform.tfvars`, Pipeline Secrets/Variables | Secrets Manager |
| `app_env`, `log_level` | fest in `secrets.tf` | SSM Parameter Store (`/grocerymate/prod/`) |

Die App liest die Werte beim Start selbst aus AWS. `*.tfvars`, State und Plan-Dateien stehen in
`.gitignore`. Der State liegt verschlüsselt in S3; der Plan enthält Klartextwerte und wird in
der Pipeline nur verschlüsselt zwischengespeichert.

## Sicherheit

- **Netz:** ALB nur von CloudFront erreichbar, EC2 (Port 5000) nur vom ALB, RDS (Port 5432)
  nur von EC2. Kein SSH.
- **GitHub → AWS:** OIDC statt gespeicherter Zugangsschlüssel. Die Deploy-Rolle hat Admin-Rechte,
  ist aber nur aus dem freigabepflichtigen Environment `production` nutzbar.
- **Verschlüsselung:** RDS, EBS und State verschlüsselt; HTTPS zwischen Browser und CloudFront
  (CloudFront → ALB noch HTTP).

## Geschätzte monatliche AWS-Kosten

| Traffic-Stufe | ca. Kosten/Monat | Annahmen |
|---|---|---|
| Low | **~13 €** | Testbetrieb, geringe Last (Entwicklung/Demo) |
| Medium | **~27 €** | ca. 100 Anfragen, früher Live-Betrieb |
| High | **~53 €** | ca. 1.000 Anfragen, Betrieb unter Last |

Die Werte basieren auf AWS Cost Explorer / den eingesetzten Services (EC2, RDS, ALB, CloudFront)
und sind Schätzungen, keine garantierten Fixkosten.

## Bekannte Einschränkungen & nächste Verbesserung

**Wichtigste Einschränkung:** RDS läuft **Single-AZ in einem Public Subnet** der Default-VPC.
Die Datenbank ist nicht öffentlich erreichbar (`publicly_accessible = false`, Zugriff nur von
EC2), aber nicht durch das Netz selbst isoliert, und beim Ausfall der AZ steht der Shop.

**Geplante Verbesserung:** RDS in ein **Private Subnet** verlegen und **Multi-AZ** aktivieren
(`multi_az = true`; getestet, aus Kostengründen derzeit aus).

Weitere Punkte:

- Merge im App-Repo soll den Deploy automatisch starten (derzeit `workflow_dispatch` von Hand)
- `asg_capacity` als GitHub-Variable, um die Umgebung per Pipeline herunterzufahren
- EC2 ebenfalls in private Subnetze (NAT-Gateway oder VPC-Endpunkte)
- Golden AMI, damit Ersatz-Instanzen schneller bereit sind
- HTTPS bis zum ALB mit ACM-Zertifikat

## Was ich gelernt habe

- **Bestehendes übernehmen statt neu bauen:** Mit `import`-Blöcken. Namen und Beschreibungen
  müssen exakt stimmen, sonst plant Terraform ein „forces replacement“.
- **Den Plan lesen, bevor man anwendet:** `destroy` oder `replace` an geschützten Ressourcen
  heißt anhalten.
- **Health Checks brauchen Geduld:** Ohne `health_check_grace_period` beendet die ASG neue
  Instanzen, bevor Docker und Image geladen sind.
- **Die Pipeline sieht nur Repo und GitHub:** Lokal stand `asg_capacity = 0`, die Pipeline nahm
  `2`, und plötzlich liefen zwei Instanzen.
- **Ein Terraform-Plan ist vertraulich:** Er enthält Passwörter im Klartext.
- **Fehlersuche mit CloudTrail:** Dort zeigte sich, dass GitHub den OIDC-`sub`-Claim in einem
  neueren Format schickt.
- **Hinter Proxys auf das Protokoll achten:** HTTPS vorne, HTTP hinten führte zu gemischten
  Inhalten.
- **Backups zählen erst, wenn der Restore getestet ist.**

## Ordnerstruktur

```
grocerymate-ssm/
├── .github/workflows/      # ci.yml (Prüfung), deploy.yml (Auslieferung)
├── docs/adr/               # Architekturentscheidungen
├── terraform/              # gesamter Terraform-Code inkl. terraform.tfvars.example
├── BUSINESS-CONTINUITY.md  # RPO/RTO, Wiederherstellung, Tests, Lücken
└── Ausfalltest.md          # Ausfalltest der Auto Scaling Group
```

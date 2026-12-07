# grocerymate-ssm

Infrastruktur für die GroceryMate-Webapp auf AWS, komplett in Terraform: Die App läuft als
Docker-Container in einer Auto Scaling Group hinter einem Application Load Balancer und
CloudFront, die Daten liegen in RDS PostgreSQL. Konfiguration und Zugangsdaten kommen aus dem
SSM Parameter Store und dem Secrets Manager, gesichert wird mit AWS Backup, überwacht mit
CloudWatch.

Entstanden als Projekt im Cloud-Engineering-Track bei Masterschool (Region `eu-central-1`).

**Zugehörige Repos**

- [AWS_grocery](https://github.com/Soerenneumann1985/AWS_grocery) – die App selbst (Flask + React, Docker-Image in ECR)
- [grocerymate-stats](https://github.com/Soerenneumann1985/grocerymate-stats) – serverloser `/stats`-Endpunkt (API Gateway + Lambda)

## Architektur

```mermaid
flowchart LR
    user(["Browser"])
    cf["CloudFront<br/>HTTPS, kein Caching"]
    alb["Application Load Balancer<br/>grocerymate-ALB, Port 80"]
    tg["Zielgruppe grocerymate-tg<br/>Health Check GET /"]
    ecr[("ECR<br/>grocerymate:latest")]
    rds[("RDS PostgreSQL 18<br/>postgresql-grocerymate")]
    s3[("S3<br/>sn-grocerymate-avatars")]
    vault[("AWS Backup<br/>grocerymate-vault")]
    sns["SNS<br/>grocerymate-alerts"]

    subgraph vpc["Default-VPC, mehrere Availability Zones"]
        subgraph asg["Auto Scaling Group grocerymate-asg (2 bis 4 Instanzen)"]
            ec2a["EC2 t2.micro<br/>Docker-Container :5000"]
            ec2b["EC2 t2.micro<br/>Docker-Container :5000"]
        end
        alb
        rds
    end

    subgraph cfg["Konfiguration"]
        ssm["SSM Parameter Store<br/>/grocerymate/prod/*"]
        sm["Secrets Manager<br/>DB-Zugangsdaten"]
    end

    subgraph mon["CloudWatch"]
        logs["Log-Gruppe /grocerymate/app"]
        alarms["Dashboard, Metrikfilter, 5 Alarme"]
    end

    user --> cf --> alb --> tg --> ec2a & ec2b
    ecr -. Image beim Start .-> ec2a & ec2b
    ec2a & ec2b --> rds
    ec2a & ec2b --> s3
    ec2a & ec2b -. lesen .-> ssm & sm
    ec2a & ec2b -. Logs, Metriken .-> logs
    logs --> alarms --> sns
    rds -. täglicher Snapshot .-> vault
```

## Verwendete AWS-Dienste

| Dienst | Wofür | Datei |
|---|---|---|
| CloudFront | HTTPS für Nutzer, leitet an den ALB weiter (Caching aus) | `https.tf` |
| Elastic Load Balancing (ALB) | Verteilt Anfragen, Health Check auf `/` (200–399) | `https.tf` |
| EC2 Auto Scaling | Launch Template (Amazon Linux 2023, t2.micro), Health Check über den ALB, 600 s Anlaufzeit | `ha.tf` |
| ECR | Docker-Image der App (Repo [AWS_grocery](https://github.com/Soerenneumann1985/AWS_grocery)) | `ha.tf` (User Data) |
| RDS PostgreSQL | Datenbank, verschlüsselt, Löschschutz, 7 Tage automatische Backups | `rds.tf` |
| AWS Backup | Täglicher Snapshot der RDS (08:00 UTC), 14 Tage Aufbewahrung | `backup.tf` |
| S3 | Avatar-Bilder, Versionierung, alte Versionen nach 30 Tagen nach Glacier, nach 120 Tagen gelöscht | `s3.tf` |
| SSM Parameter Store | JWT-Schlüssel (SecureString) und nicht geheime Einstellungen | `main.tf`, `secrets.tf` |
| Secrets Manager | DB-Zugangsdaten als JSON | `secrets.tf` |
| IAM | EC2-Rolle mit eng begrenzten Inline-Policies, Rolle für AWS Backup | `iam_sg.tf`, `main.tf`, `backup.tf` |
| CloudWatch | Logs (7 Tage), Dashboard, Metrikfilter, Alarme | `monitoring.tf` |
| SNS | Mail-Benachrichtigung bei Alarmen | `monitoring.tf` |
| Systems Manager (Session Manager) | Zugriff auf die Instanzen ohne SSH | `iam_sg.tf` |

## Ordnerstruktur

```
grocerymate-ssm/
├── main.tf                   # Provider, JWT-Parameter, Leserechte der EC2-Rolle (SSM, ECR)
├── variables.tf              # Eingabevariablen (Zugangsdaten sensitive, asg_capacity)
├── terraform.tfvars.example  # Vorlage für die eigene terraform.tfvars
├── secrets.tf                # Secrets Manager (DB) und SSM-Parameter
├── ha.tf                     # Launch Template, User Data, Auto Scaling Group
├── https.tf                  # CloudFront, ALB, Listener, Zielgruppe, ALB-Security-Group
├── iam_sg.tf                 # EC2-Rolle, Instanzprofil, Security Groups von EC2 und RDS
├── rds.tf                    # RDS-Instanz (aus der Konsole importiert)
├── backup.tf                 # AWS Backup: Tresor, Plan, Zuordnung
├── s3.tf                     # Avatar-Bucket mit Versionierung und Lifecycle
├── monitoring.tf             # CloudWatch-Logs, Dashboard, Alarme, SNS
├── imports.tf                # Import-Blöcke für von Hand angelegte Ressourcen
├── BUSINESS-CONTINUITY.md    # RPO/RTO, Wiederherstellungswege, Tests, Lücken
└── Ausfalltest.md            # Protokoll des Ausfalltests der Auto Scaling Group
```

## So deploye ich es

Voraussetzungen: Terraform, AWS CLI mit Profil `default`, ein Docker-Image der App in ECR.

```bash
cp terraform.tfvars.example terraform.tfvars   # echte Werte eintragen, Datei bleibt lokal
terraform init
terraform plan                                  # Änderungen prüfen
terraform apply
```

Nach dem Apply steht die Adresse der Seite in der Ausgabe `cloudfront_url`.

Zum Kostensparen setze ich in `terraform.tfvars` `asg_capacity = 0` und halte die RDS an. Im Code
bleibt `2` der Standard, damit dort die echte HA-Konfiguration steht.

> Hinweis: Das Projekt ist an mein Konto gebunden. Einige Ressourcen wurden in der Konsole
> angelegt und per `import` übernommen; AMI-ID, ECR-Adresse und KMS-Schlüssel stehen fest im
> Code. Für ein anderes Konto müssten diese Werte angepasst werden.

## Sicherheit

- **Keine Geheimnisse im Code:** Der JWT-Schlüssel liegt als **SSM SecureString** im Parameter
  Store, die DB-Zugangsdaten im **Secrets Manager**. Die Werte kommen aus `terraform.tfvars`,
  die per `.gitignore` ausgeschlossen ist; die Variablen sind `sensitive`.
- **Security Groups nach dem Prinzip „nur wer muss“:**
  - ALB: Port 80 nur aus der AWS-Liste der CloudFront-Server, nicht aus dem ganzen Internet.
  - EC2: Port 5000 nur vom ALB. **Kein SSH**, Zugriff über Session Manager.
  - RDS: Port 5432 nur von der Security Group der EC2-Instanzen, nicht öffentlich erreichbar.
- **IAM:** Die EC2-Rolle darf nur die Parameter unter `/grocerymate/*`, genau ein Secret, den
  Avatar-Bucket und die eigene Log-Gruppe lesen bzw. beschreiben.
- **Verschlüsselung:** RDS-Speicher und Snapshots mit KMS, EBS-Standardverschlüsselung im Konto
  aktiviert, HTTPS zwischen Browser und CloudFront.
- **State:** `terraform.tfstate` enthält Klartextwerte und ist deshalb nicht im Repo.

## Was ich gelernt habe

- **Bestehendes übernehmen statt neu bauen:** Ressourcen, die ich zuerst in der Konsole angelegt
  hatte, habe ich mit `import`-Blöcken unter Terraform gebracht. Wichtig war, Namen und
  Beschreibungen exakt zu übernehmen, sonst plant Terraform ein „forces replacement“.
- **Den Plan lesen, bevor man anwendet:** Jede Änderung ging erst durch `terraform plan`.
  Ein Plan mit `destroy` oder `replace` an geschützten Ressourcen war für mich ein Haltepunkt.
- **Health Checks brauchen Geduld:** Neue Instanzen installieren beim Start Docker und laden das
  Image. Ohne `health_check_grace_period` würde die ASG sie vorher als „krank“ wieder beenden
  (siehe `Ausfalltest.md`).
- **Code und Betriebszustand trennen:** Die Kapazität der ASG ist eine Variable. Der Code zeigt
  die Zielkonfiguration, die lokale `terraform.tfvars` den aktuellen Zustand.
- **Hinter Proxys auf das Protokoll achten:** CloudFront spricht HTTPS, der ALB intern HTTP.
  Daraus entstanden in der App gemischte Inhalte, bis die Backend-URL protokoll-relativ wurde.
- **Backups sind erst echt, wenn der Restore getestet ist:** Details in `BUSINESS-CONTINUITY.md`.

## Ausblick

- **Multi-AZ für RDS:** eine Zeile in `rds.tf` (`multi_az = true`), aus Kostengründen derzeit aus.
- **Private Subnetze:** EC2 und RDS in private Subnetze, Internetzugang über NAT-Gateway oder
  VPC-Endpunkte; derzeit läuft alles in der Default-VPC.
- **Golden AMI:** Docker und Image vorinstalliert (z. B. mit Packer), damit Ersatz-Instanzen in
  ein bis zwei Minuten bereit sind.
- **HTTPS bis zum ALB** mit eigenem Zertifikat aus ACM.
- **Remote State** in S3 mit Sperre, damit der State nicht nur lokal liegt.

# grocerymate-ssm

Infrastruktur für die GroceryMate-Webapp auf AWS, komplett in Terraform: Die App läuft als
Docker-Container in einer Auto Scaling Group hinter einem Application Load Balancer und
CloudFront, die Daten liegen in RDS PostgreSQL. Konfiguration und Zugangsdaten kommen aus dem
SSM Parameter Store und dem Secrets Manager, gesichert wird mit AWS Backup, überwacht mit
CloudWatch. Änderungen gehen über eine CI/CD-Pipeline mit GitHub Actions live – geprüft,
mit Freigabe und ohne gespeicherte AWS-Schlüssel.

Entstanden als Projekt im Cloud-Engineering-Track bei Masterschool (Region `eu-central-1`).

**Zugehörige Repos**

- [AWS_grocery](https://github.com/Soerenneumann1985/AWS_grocery) – die App selbst (Flask + React, Docker-Image in ECR)
- [grocerymate-stats](https://github.com/Soerenneumann1985/grocerymate-stats) – serverloser `/stats`-Endpunkt (API Gateway + Lambda)

## Architektur
<img width="2724" height="2390" alt="GroceryMate_Architekturdiagramm drawio" src="https://github.com/user-attachments/assets/bdee04ac-53aa-4472-a6c3-b3327cfb019a" />

## Verwendete AWS-Dienste

| Dienst | Wofür | Datei |
|---|---|---|
| CloudFront | HTTPS für Nutzer, leitet an den ALB weiter (Caching aus) | `https.tf` |
| Elastic Load Balancing (ALB) | Verteilt Anfragen, Health Check auf `/` (200–399) | `https.tf` |
| EC2 Auto Scaling | Launch Template (Amazon Linux 2023, t2.micro), Health Check über den ALB, 600 s Anlaufzeit, Instance Refresh bei neuem Image | `ha.tf` |
| ECR | Docker-Image der App (Repo [AWS_grocery](https://github.com/Soerenneumann1985/AWS_grocery)), Tag = Commit-SHA der App | `ha.tf` (User Data) |
| RDS PostgreSQL | Datenbank, verschlüsselt, Löschschutz, 7 Tage automatische Backups | `rds.tf` |
| AWS Backup | Täglicher Snapshot der RDS (08:00 UTC), 14 Tage Aufbewahrung | `backup.tf` |
| S3 | Avatar-Bilder, Versionierung, alte Versionen nach 30 Tagen nach Glacier, nach 120 Tagen gelöscht | `s3.tf` |
| S3 (Terraform-State) | Gemeinsamer, verschlüsselter State mit Sperre – für meinen Rechner und die Pipeline | `backend.tf` |
| SSM Parameter Store | JWT-Schlüssel (SecureString) und nicht geheime Einstellungen | `main.tf`, `secrets.tf` |
| Secrets Manager | DB-Zugangsdaten als JSON | `secrets.tf` |
| IAM | EC2-Rolle mit eng begrenzten Inline-Policies, Rolle für AWS Backup | `iam_sg.tf`, `main.tf`, `backup.tf` |
| IAM + OIDC | Drei Rollen für GitHub Actions (Image pushen, Plan lesen, Deploy) – Anmeldung per OIDC statt Zugangsschlüssel | `oidc.tf` |
| CloudWatch | Logs (7 Tage), Dashboard, Metrikfilter, Alarme | `monitoring.tf` |
| SNS | Mail-Benachrichtigung bei Alarmen | `monitoring.tf` |
| Systems Manager (Session Manager) | Zugriff auf die Instanzen ohne SSH | `iam_sg.tf` |

## So kommt eine Änderung live (CI/CD)

Man kann sich das wie ein Fließband mit Qualitätsprüfung vorstellen: Keine Änderung geht live,
ohne vorher geprüft zu werden – und am Ende wird kontrolliert, ob die App wirklich läuft.

**1. Prüfen beim Pull Request** (`.github/workflows/ci.yml`)

Jede Änderung kommt über einen Pull Request. GitHub Actions prüft dann automatisch:

- `terraform fmt -check` – ist der Code sauber formatiert?
- `terraform validate` – ist der Code gültig?
- `terraform plan` – was würde sich in AWS ändern? (mit einer Rolle, die nur lesen darf)

Erst wenn alles grün ist, kann gemergt werden. Im App-Repo
[AWS_grocery](https://github.com/Soerenneumann1985/AWS_grocery) prüft eine eigene Pipeline
den App-Code (Linter, Tests, Docker-Build).

**2. Ausliefern nach dem Merge** (`.github/workflows/deploy.yml`)

1. **build** – baut das Docker-Image der App und lädt es nach ECR hoch. Als Etikett (Tag) bekommt
   es die Commit-SHA der App, so ist jede ausgelieferte Version eindeutig.
2. **plan** – Terraform rechnet aus, was sich ändert. Der Plan wird verschlüsselt
   zwischengespeichert, weil er Passwörter im Klartext enthält.
3. **Freigabe** – der Lauf hält an und wartet, bis ich ihn im Environment `production` freigebe.
4. **apply** – genau der geprüfte Plan wird angewendet. Die Auto Scaling Group tauscht die
   Instanzen nach und nach gegen welche mit dem neuen Image aus (Instance Refresh).
5. **Health-Check** – die Pipeline ruft die App über CloudFront unter `/health` auf. Erst wenn
   sie mit „200 OK“ antwortet, ist der Lauf grün.

**Warum so?** Nichts geht ungeprüft live, jeder Schritt ist im Actions-Log nachvollziehbar, und
die Pipeline beweist am Ende selbst, dass die neue Version läuft.

## Ordnerstruktur

```
grocerymate-ssm/
├── .github/workflows/
│   ├── ci.yml                # Prüfung bei jedem Pull Request (fmt, validate, plan)
│   └── deploy.yml            # Auslieferung nach dem Merge (build, plan, Freigabe, apply, Health-Check)
├── Docs/                     # Architekturdiagramm
├── backend.tf                # Terraform-State im S3-Bucket (verschlüsselt, mit Sperre)
├── main.tf                   # Provider, JWT-Parameter, Leserechte der EC2-Rolle (SSM, ECR)
├── variables.tf              # Eingabevariablen (Zugangsdaten sensitive, asg_capacity, app_image_tag)
├── terraform.tfvars.example  # Vorlage für die eigene terraform.tfvars
├── secrets.tf                # Secrets Manager (DB) und SSM-Parameter
├── ha.tf                     # Launch Template, User Data, Auto Scaling Group, Instance Refresh
├── https.tf                  # CloudFront, ALB, Listener, Zielgruppe, ALB-Security-Group
├── iam_sg.tf                 # EC2-Rolle, Instanzprofil, Security Groups von EC2 und RDS
├── oidc.tf                   # OIDC-Anbindung von GitHub Actions, Rollen für Push, Plan und Deploy
├── rds.tf                    # RDS-Instanz (aus der Konsole importiert)
├── backup.tf                 # AWS Backup: Tresor, Plan, Zuordnung
├── s3.tf                     # Avatar-Bucket mit Versionierung und Lifecycle
├── monitoring.tf             # CloudWatch-Logs, Dashboard, Alarme, SNS
├── imports.tf                # Import-Blöcke für von Hand angelegte Ressourcen
├── BUSINESS-CONTINUITY.md    # RPO/RTO, Wiederherstellungswege, Tests, Lücken
└── Ausfalltest.md            # Protokoll des Ausfalltests der Auto Scaling Group
```

## So deploye ich es

**Normalfall: über die Pipeline.** Änderung auf einem eigenen Branch machen, Pull Request öffnen,
Prüfungen abwarten, mergen, den Deploy-Lauf unter *Actions* freigeben. Die Adresse der Seite steht
in der Terraform-Ausgabe `cloudfront_url`.

Die Pipeline holt sich ihre Einstellungen aus GitHub: nicht geheime Werte (Region, Repo-Namen,
Rollen) aus **Repository-Variablen**, Passwörter und Schlüssel aus **GitHub-Secrets**.

**Erstes Aufsetzen von Hand** (Voraussetzungen: Terraform, AWS CLI, ein Docker-Image der App in ECR):

```bash
cp terraform.tfvars.example terraform.tfvars   # echte Werte eintragen, Datei bleibt lokal
terraform init                                  # verbindet sich mit dem State in S3
terraform plan                                  # Änderungen prüfen
terraform apply
```

> **Wichtig:** Die Pipeline kennt meine lokale `terraform.tfvars` nicht. Sie nimmt die
> Standardwerte aus `variables.tf` – zum Beispiel `asg_capacity = 2`. Wer lokal mit anderen
> Werten ein `apply` macht, überschreibt also den Stand der Pipeline. Deshalb deploye ich nur
> noch über die Pipeline.

> Hinweis: Das Projekt ist an mein Konto gebunden. Einige Ressourcen wurden in der Konsole
> angelegt und per `import` übernommen; AMI-ID, ECR-Adresse (mit Kontonummer) und KMS-Schlüssel
> stehen fest im Code. Für ein anderes Konto müssten diese Werte angepasst werden.

## Sicherheit

- **Keine Geheimnisse im Code:** Der JWT-Schlüssel liegt als **SSM SecureString** im Parameter
  Store, die DB-Zugangsdaten im **Secrets Manager**. Lokal kommen die Werte aus
  `terraform.tfvars` (per `.gitignore` ausgeschlossen), in der Pipeline aus **GitHub-Secrets**.
  Die Variablen sind `sensitive`.
- **Keine AWS-Zugangsschlüssel in GitHub:** GitHub Actions meldet sich per **OIDC** an und bekommt
  nur kurzlebige Zugangsdaten. Es gibt drei getrennte Rollen:
  - Push-Rolle: darf nur Images in das eine ECR-Repo hochladen.
  - Plan-Rolle: darf nur lesen (plus State-Sperre), nur für Pull Requests und `main`.
  - Deploy-Rolle: darf ändern, aber nur aus dem Environment `production` – und das wartet
    immer auf meine manuelle Freigabe. Sie hat Admin-Rechte, weil Terraform viele Dienste anlegt
    und ändert; abgesichert wird sie deshalb über den Zugang, nicht über die Rechte
    (Begründung als Kommentar in `oidc.tf`).
- **Security Groups nach dem Prinzip „nur wer muss“:**
  - ALB: Port 80 nur aus der AWS-Liste der CloudFront-Server, nicht aus dem ganzen Internet.
  - EC2: Port 5000 nur vom ALB. **Kein SSH**, Zugriff über Session Manager.
  - RDS: Port 5432 nur von der Security Group der EC2-Instanzen, nicht öffentlich erreichbar.
- **IAM:** Die EC2-Rolle darf nur die Parameter unter `/grocerymate/*`, genau ein Secret, den
  Avatar-Bucket und die eigene Log-Gruppe lesen bzw. beschreiben.
- **Verschlüsselung:** RDS-Speicher und Snapshots mit KMS, EBS-Standardverschlüsselung im Konto
  aktiviert, HTTPS zwischen Browser und CloudFront.
- **State und Plan:** `terraform.tfstate` liegt verschlüsselt im S3-Backend und nicht im Repo.
  Plan-Dateien enthalten Klartextwerte – sie sind per `.gitignore` ausgeschlossen und werden in
  der Pipeline nur verschlüsselt zwischengespeichert.

## Was ich gelernt habe

- **Bestehendes übernehmen statt neu bauen:** Ressourcen, die ich zuerst in der Konsole angelegt
  hatte, habe ich mit `import`-Blöcken unter Terraform gebracht. Wichtig war, Namen und
  Beschreibungen exakt zu übernehmen, sonst plant Terraform ein „forces replacement“.
- **Den Plan lesen, bevor man anwendet:** Jede Änderung ging erst durch `terraform plan`.
  Ein Plan mit `destroy` oder `replace` an geschützten Ressourcen war für mich ein Haltepunkt.
- **Health Checks brauchen Geduld:** Neue Instanzen installieren beim Start Docker und laden das
  Image. Ohne `health_check_grace_period` würde die ASG sie vorher als „krank“ wieder beenden
  (siehe `Ausfalltest.md`). Aus demselben Grund versucht es der Health-Check in der Pipeline
  bis zu zehn Minuten lang.
- **Die Pipeline sieht nur, was im Repo und in GitHub steht:** Meine lokale `terraform.tfvars`
  hatte `asg_capacity = 0`, die Pipeline nahm den Standardwert `2` – nach dem ersten Deploy liefen
  plötzlich zwei Instanzen. Seitdem gibt es für mich nur noch einen Weg zum Deployen.
- **Ein Terraform-Plan ist vertraulich:** Er enthält alle Variablen im Klartext, auch Passwörter.
  In einem öffentlichen Repo darf er nie landen – deshalb `.gitignore` und Verschlüsselung in der Pipeline.
- **Fehlersuche mit CloudTrail:** Die OIDC-Anmeldung schlug zuerst fehl. In CloudTrail sah ich,
  dass GitHub den `sub`-Claim in einem neueren Format mit Konto- und Repo-ID schickt – danach
  passte die Trust Policy.
- **Hinter Proxys auf das Protokoll achten:** CloudFront spricht HTTPS, der ALB intern HTTP.
  Daraus entstanden in der App gemischte Inhalte, bis die Backend-URL protokoll-relativ wurde.
- **Backups sind erst echt, wenn der Restore getestet ist:** Details in `BUSINESS-CONTINUITY.md`.

## Ausblick

- **Durchgehende Kette:** Ein Merge im App-Repo soll den Deploy hier automatisch starten
  (derzeit starte ich ihn danach von Hand über `workflow_dispatch`).
- **Kosten-Schalter in der Pipeline:** `asg_capacity` als GitHub-Variable, damit sich die Umgebung
  per Pipeline herunterfahren lässt statt lokal.
- **Multi-AZ für RDS:** eine Zeile in `rds.tf` (`multi_az = true`), aus Kostengründen derzeit aus.
- **Private Subnetze:** EC2 und RDS in private Subnetze, Internetzugang über NAT-Gateway oder
  VPC-Endpunkte; derzeit läuft alles in der Default-VPC.
- **Golden AMI:** Docker und Image vorinstalliert (z. B. mit Packer), damit Ersatz-Instanzen in
  ein bis zwei Minuten bereit sind.
- **HTTPS bis zum ALB** mit eigenem Zertifikat aus ACM.

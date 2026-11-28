# Business-Continuity-Statement – GroceryMate

Stand: 28.11.2026 · Region eu-central-1 · Trainingsprojekt

## Architektur und Hochverfügbarkeit

- **Anwendung:** CloudFront (HTTPS) → Application Load Balancer → Auto Scaling
  Group `grocerymate-asg` (max. 4 Instanzen) über alle Subnetze der Default-VPC,
  also mehrere Availability Zones (`ha.tf`).
- **Health Checks:** Die Zielgruppe prüft Pfad `/`, gesund bei HTTP 200–399
  (`https.tf`). Die ASG nutzt `health_check_type = "ELB"` mit 600 s Anlaufzeit
  (`ha.tf`): Instanzen mit ausgefallenem Container werden ersetzt, nicht nur
  ausgefallene VMs. Intervall und Schwellwerte sind AWS-Standardwerte
  (30 s, 3 × gesund / 3 × ungesund).
- **Datenbank:** RDS PostgreSQL `postgresql-grocerymate`, db.t3.micro,
  Single-AZ (eu-central-1b), verschlüsselt mit dem AWS-verwalteten KMS-Key
  `aws/rds`, `deletion_protection` aktiv, Final Snapshot beim Löschen (`rds.tf`).
- **Dateien:** S3-Bucket `sn-grocerymate-avatars` mit Versionierung; alte
  Versionen nach 30 Tagen nach Glacier, nach 120 Tagen gelöscht (`s3.tf`).

## Datensicherung

| Mechanismus | Zeitplan (UTC) | Aufbewahrung |
|---|---|---|
| Automatische RDS-Backups inkl. Transaktionslogs | Backup-Fenster 02:00–03:00 | 7 Tage |
| AWS Backup, Plan `grocerymate-daily`, Tresor `grocerymate-vault` | täglich 05:00 | 14 Tage |

Das Wartungsfenster (Do 03:36–04:06 UTC) überschneidet sich mit keinem der
beiden Zeitpläne. Die Schlüssel (`aws/rds`, `aws/backup`) werden von AWS
verwaltet und können im Konto nicht gelöscht werden; sie bleiben über die
gesamte Aufbewahrungszeit verfügbar. AWS Backup wurde am 28.11.2026
eingerichtet; eine Wiederherstellung aus diesem Tresor ist noch nicht getestet.

## Wiederherstellungswege und RPO

1. **Point-in-Time Recovery** aus den automatischen Backups: jeder Zeitpunkt
   innerhalb der letzten 7 Tage, auf etwa fünf Minuten genau.
   **RPO ≈ 5 Minuten.**
2. **Restore aus einem Tages-Snapshot** (automatischer RDS-Snapshot oder
   AWS-Backup-Recovery-Point): Stand des letzten Snapshots.
   **RPO bis zu 24 Stunden.**

Beide Wege erzeugen eine neue DB-Instanz mit neuem Endpunkt.

## Durchgeführte Tests

- **Ausfalltest Anwendung, 25.11.2026:** Eine Instanz der ASG wurde beendet.
  Die Seite blieb über die zweite Instanz erreichbar; die ASG startete selbst
  Ersatz („an instance was launched in response to an unhealthy instance
  needed to be replaced“).
- **Restore-Test Datenbank, 26.11.2026 (Weg 2):** Testdatenbank aus einem
  automatischen Snapshot wiederhergestellt. Start 14:46 Uhr, verfügbar nach
  rund 15 Minuten. Geprüft per psql von einer EC2-Instanz: 318 Produkte,
  4 Nutzer, 1235 Bewertungen. Anschließend wurde nur die Testdatenbank gelöscht.
- **Multi-AZ:** Bei RDS aktiviert, getestet und aus Kostengründen wieder
  abgeschaltet.

## RTO

**Ziel für die gesamte Anwendung: 60 Minuten** nach einem Datenbankverlust.
Das Ziel ist eine Planungsgröße, keine Garantie; nur der erste Schritt ist gemessen.

| Schritt | Dauer | Grundlage |
|---|---|---|
| Datenbank aus Snapshot wiederherstellen | ca. 15 min | **gemessen** am 26.11.2026 |
| Anwendung auf neuen Endpunkt umstellen (Host im Secret `grocerymate/prod/db-credentials` ändern) | ca. 15 min | **geschätzt, nicht getestet** |
| Instanzen austauschen, damit sie das geänderte Secret beim Start lesen (Anlaufzeit laut `ha.tf` bis 600 s) | ca. 15 min | **geschätzt, nicht getestet** |
| Puffer für Prüfung und Unvorhergesehenes | ca. 15 min | Annahme |

Bei einem Ausfall einzelner App-Instanzen ist keine Wiederherstellung nötig:
Die ASG ersetzt sie selbst (siehe Ausfalltest 25.11.2026); die Dauer dieses
Austauschs wurde nicht gemessen.

## Zielkonfiguration Multi-AZ (dokumentiert, derzeit nicht aktiv)

Für eine produktive Umgebung ist folgende Konfiguration vorgesehen:

- Dieselbe Instanz `postgresql-grocerymate` (db.t3.micro, PostgreSQL 18.3,
  20 GB gp2, eu-central-1) mit `multi_az = true`.
- AWS betreibt dann eine synchron replizierte Standby-Instanz in einer zweiten
  Availability Zone. Fällt die primäre Instanz oder ihre AZ aus, schaltet RDS
  automatisch um – typischerweise in ein bis zwei Minuten und ohne Datenverlust,
  da die Replikation synchron ist.
- Nötige Änderung: eine Zeile in `rds.tf` (`multi_az = false` → `true`).
- Mehrkosten laut AWS Pricing Calculator: 14,60 USD → 29,20 USD pro Monat für
  die Instanz, zusätzlich doppelter Speicher.

## Annahmen, Lücken und Kostengrenzen

- **Kein Multi-AZ bei RDS:** Fällt eu-central-1b aus, ist die Datenbank bis
  zum Restore nicht erreichbar. Zielkonfiguration und Kosten: siehe oben.
- **Keine zweite Region:** Backups und Snapshots liegen nur in eu-central-1.
- **Begrenztes Trainingsbudget:** Außerhalb der Lernzeiten wird die Umgebung
  angehalten – RDS gestoppt, ASG über `terraform.tfvars` auf 0 Instanzen
  (im Code ist 2 der Standard, `asg_capacity` in `variables.tf`). Geplante
  AWS-Backup-Läufe fallen in dieser Zeit aus. Das ist eine bewusste
  Kostenentscheidung, kein Fehler; in einer echten Produktion liefe die
  Datenbank durchgehend und jeder Backup-Lauf würde überwacht.
- **Ungetestete Anwendungsumstellung:** siehe RTO.

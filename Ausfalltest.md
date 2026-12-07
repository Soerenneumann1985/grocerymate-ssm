# Ausfalltest Auto Scaling Group – 30.11.2026

## Ausgangslage
- 07:54 Uhr: 2 Targets in der Zielgruppe grocerymate-tg, beide "healthy"
- Auto Scaling Group: grocerymate-asg, Desired Capacity 2
- Health-Check-Typ: ELB, Grace Period 600 s

## Durchführung
- 07:54 Uhr: eine Anwendungs-Instance über die EC2-Konsole **gestoppt**
  (die Aufgabe nennt "beenden"; ich habe gestoppt – siehe Abweichungen)
- Desired Capacity wurde nicht verändert
- Zielgruppe zeigte kurz darauf: 1x healthy, 1x draining (die gestoppte),
  1x initial – die ASG hatte den Ersatz also selbstständig gestartet
- Die Ersatz-Instance stand mehrere Minuten auf "unhealthy"
- 08:00 Uhr: 2 Targets wieder "healthy"

- **Gemessene Wiederherstellungszeit: 6 Minuten**

## Erreichbarkeit
- Prüfung durch manuelles Neuladen der Seite (https://d38ax3xjbumdct.cloudfront.net)
  während des gesamten Tests
- Ergebnis: durchgehend erreichbar  

## Beobachtungen und unerwartetes Verhalten
- Die Ersatz-Instance wurde vom Load Balancer zunächst als "unhealthy"
  gemeldet. Ursache: Der Health Check prüft schon, während im User-Data-Skript
  noch Docker installiert und das Container-Image aus ECR geladen wird. Die
  Grace Period von 600 s verhindert, dass die ASG die Instance in dieser Phase
  wieder abschießt. Nach Abschluss des Startvorgangs wechselte der Status auf
  "healthy".
- Da die Instance nur gestoppt und nicht beendet wurde, erkennt die ASG den
  Ausfall über den fehlgeschlagenen Health Check statt über das
  Terminierungs-Ereignis. Das kann die Erkennung verzögern; der Austausch
  selbst lief trotzdem automatisch.

## Verbesserung
Der größte Zeitanteil der 6 Minuten entfällt nicht auf das Starten der
EC2-Instance, sondern auf die Installation von Docker und das Laden des
Images beim Booten. Abhilfe: ein vorgefertigtes AMI (Golden Image) mit
vorinstalliertem Docker und bereits gezogenem Image, erzeugt z. B. mit Packer.
Der Ersatz müsste dann nur noch den Container starten – geschätzt 1–2 Minuten
statt 6. Erst danach wäre es sinnvoll, die Grace Period von 600 s auf etwa
180 s zu senken, damit echte Fehler schneller erkannt werden.

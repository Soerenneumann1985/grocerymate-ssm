# ADR-0001: Wahl der primären Datenbank für den Online-Shop

**Status:** Angenommen
**Datum:** 2026-12-16

## Context

Wir bauen einen Online-Shop, in dem wir vor allem relationale Daten speichern: Kunden, Bestellungen und Produkte. Diese Daten hängen logisch zusammen (ein Kunde hat viele Bestellungen, eine Bestellung hat viele Positionen). Wir benötigen korrekte, vollständige Bestellungen und wollen die Daten später gut mit SQL auswerten können (Reports, Statistiken, Analysen).

## Decision

Wir verwenden PostgreSQL als primäre Datenbank für unseren Online-Shop.

## Drivers

- Wir haben viele Daten in Form von Tabellen mit klaren Beziehungen.
- Wir wollen flexible Auswertungen und Berichte mit SQL durchführen.
- Datenkorrektheit ist wichtig, daher benötigen wir Transaktionen (Bestellungen sollen ganz oder gar nicht gespeichert werden).

## Alternatives Considered

* Amazon DynamoDB
  DynamoDB bietet sehr hohe Skalierbarkeit und sehr niedrige Latenz für einfache Key-Value-Zugriffe. Wir verwerfen DynamoDB in diesem Projekt, weil unsere Daten stark relational sind, wir viele Beziehungen abbilden müssen und flexible SQL-Abfragen sowie Transaktionen für Bestellungen wichtig sind.

## Consequences (Pros & Cons)

* Pros:
  * PostgreSQL passt gut zu unseren vielen Tabellen und Beziehungen (relationale Datenmodelle, Fremdschlüssel, Joins).
  * Mit SQL können wir die Daten flexibel analysieren und Berichte über mehrere Tabellen erstellen.
  * Durch Transaktionen stellen wir sicher, dass Bestellungen korrekt und vollständig gespeichert werden.
* Cons:
  * Bei extrem hoher Last skaliert PostgreSQL nicht so einfach horizontal wie DynamoDB.
  * Bei stark wachsendem Traffic benötigen wir zusätzlichen Betriebsaufwand für Betrieb, Tuning und Skalierung der Datenbank.

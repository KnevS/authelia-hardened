# authelia-hardened

Inoffizieller Neubau von [Authelia](https://github.com/authelia/authelia). Kein Projekt des Authelia-Teams.

## Warum

Zwischen zwei Authelia-Releases sammeln sich behebbare Lücken in der Go-Standardbibliothek und in Go-Modulen.
Dieser Build nimmt **denselben Quellstand** wie das offizielle Release und ersetzt nur:

- Go durch die aktuelle Version,
- `golang.org/x/*` und `klauspost/compress` durch die Stände, die Authelia im Zweig `master` schon verwendet.

Oberfläche und Laufzeit-Image kommen unverändert vom Hersteller. Konfiguration und Datenbank bleiben kompatibel,
der Wechsel zurück zum Original ist jederzeit möglich (wird in der CI getestet).

## Image

```
ghcr.io/knevs/authelia-hardened:stable
```

## Ablauf

- **Automatische Rückkehr:** Täglich wird zuerst das offizielle Image geprüft. Ist es sauber, wird es unverändert als
  `:stable` veröffentlicht. Nur sonst kommt der Neubau zum Einsatz.
- CI läuft bei jedem Push, jedem PR und täglich.
- Der Funktionstest prüft Anmeldung, Zugriffsschutz und Oberfläche im Vergleich zum Original.
- **Trivy-Gate:** Mit behebbaren HIGH- oder CRITICAL-Lücken wird nichts veröffentlicht.
- Dependabot meldet neue Basis-Images. Bei einer neuen Authelia-Version alle vier Angaben im `Dockerfile` anpassen,
  sonst bricht der Build ab.

## Lizenz

Authelia steht unter der Apache License 2.0. Dieses Repository enthält nur die Build-Beschreibung.

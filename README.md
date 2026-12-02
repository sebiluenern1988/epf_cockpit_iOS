# EPF Cockpit für iOS (v0.5, dunkles Design, Navigation)

SwiftUI-App (iOS 16+), die die Kernfunktionen der Android-App
[DoM1niC/epf_cockpit_android](https://github.com/DoM1niC/epf_cockpit_android) auf dem iPhone bereitstellt.

## Wichtig vorab

- **Neuimplementierung, keine Quellcode-Übersetzung.** Das Android-Repo nennt auf der GitHub-Seite keine
  Lizenz. Deshalb basiert dieser Code ausschließlich auf der dokumentierten Funktionsbeschreibung und
  `docs/PROTOCOL.md` bzw. `docs/REVERSE_ENGINEERING.md`, nicht auf dem Kotlin-Quelltext. Wenn du das Projekt
  veröffentlichen willst, frag beim Autor nach oder prüfe, ob im Repo eine LICENSE-Datei liegt.
- **Nicht kompiliert und nicht am Gerät getestet.** Beim Schreiben stand keine Swift-Toolchain zur Verfügung.
  Die dokumentierten Frames (Steuer-Frames inkl. CRC) wurden per Skript gegen die CRC-Implementierung geprüft,
  die Unit-Tests bilden sie ab.
- **Verifiziert ist das Protokoll laut Vorlage nur auf dem EPF Pulse Plus.** Ob dein EPF-2 Pro identisch
  funkt, ist offen. Das Debug-Log (Terminal-Symbol) zeigt dann, wo es abweicht.
- Bluetooth funktioniert nicht im Simulator, nur auf einem echten iPhone.

## Design und Navigation (v0.2)

- Durchgehend dunkel (`UIUserInterfaceStyle: Dark`), Farben zentral in `Components/Theme.swift`.
- **Kombinierte Kreisanzeige** (`Components/CockpitGauge.swift`): drei konzentrische 270°-Ringe. Außen Tempo
  (0–25 km/h), Mitte Leistung ±600 W ab 12 Uhr (orange = Antrieb, grün nach links = Rekuperation), innen Akku.
- **Tab-Navigation:** Cockpit, Daten (Leistungsverlauf der letzten 60 s, Spitze/Rekuperation/Mittel),
  Steuerung (Parken, Modus, Blinkerton), System (Geräteinfo, Einstellungen, Debug-Log, Trennen).
- **Cockpit-Zusatz (v0.3):** Schalter für Parkbremse, Licht und Zero-Start (= Stand-Stop-Modus), Restreichweite
  in km (Startwert Akku % × Reichweite voll, einstellbar; nach 0,5 km und 2 % Verbrauch aus deinem Fahrverbrauch).
  Das Licht ist deaktiviert, weil im Pulse-Plus-Protokoll kein Licht-Befehl dokumentiert ist.
- **Hintergrundbild:** Eigenes Foto als `ScooterBackground` in `Assets.xcassets/ScooterBackground.imageset`
  ablegen (Datei hineinziehen). Ohne Bild erscheint eine Linienzeichnung des Scooters.
- **Zero-Start** sendet den Modus sofort beim Umlegen (ungeprüft: kann die Parkbremse lösen). Der Licht-Schalter
  wurde entfernt.
- Die Fahrstufe wird angezeigt; ein Tempolimit pro Stufe liest das Protokoll nicht aus.
- Browser-Vorschau des Designs mit simulierten Daten: siehe Artifact-Link im Chat.

## Navigation (Apple Karten / MapKit)

Neuer Tab **Navigation**: Ziel suchen (Apple-Ortssuche), Route berechnen (Strecke, Dauer, Ankunft, Warnung bei knapper
Reichweite), dann Routenführung im Tab mit Abbiegebanner, Restdistanz, automatischer Neuberechnung und deutschen
Sprachansagen. Im **Cockpit-Hintergrund** läuft die dunkle Apple-Karte mit deiner Position und der Route.

- Kein Konto, kein Token, keine Zusatzkosten, keine Fremd-Pakete.
- Die Apple-Karten-App selbst lässt sich nicht einbetten; eingebaut ist die MapKit-Karte mit eigener Führung.
  MapKit hat keine fertige Navigationsoberfläche, Banner, Fortschritt und Ansagen stammen aus `Navigation/`.
- Radprofil für die Route gibt es nur auf neuem iOS (Prüfung auf iOS 26); ältere Versionen routen als Fußgänger.
- Nicht kompiliert und nicht auf der Straße getestet. Im Xcode-Simulator lässt sich eine Fahrt über
  *Features > Location* simulieren.

## Projekt erzeugen

```sh
brew install xcodegen
cd EPFCockpit
xcodegen generate
open EPFCockpit.xcodeproj
```

In Xcode unter *Signing & Capabilities* dein Team wählen und auf dem iPhone starten. Ohne XcodeGen: neues
SwiftUI-iOS-Projekt anlegen, den Inhalt von `EPFCockpit/` hineinziehen, `NSBluetoothAlwaysUsageDescription`
in den Info-Einstellungen setzen und unter *Signing & Capabilities* den Hintergrundmodus
*Uses Bluetooth LE accessories* aktivieren.

## Umgesetzt

| Android-Funktion | iOS |
|---|---|
| BLE-Scan mit Namensfilter `HW_`, `ePF`, `EPF`, `ZYD` | ja (optional alle Geräte anzeigen) |
| 6-stellige PIN (`AT+PWD[...]`), Standard-PIN 888888 | ja, in den Einstellungen änderbar |
| Init-Burst und Heartbeat `A5 02 FD 5A` alle 600 ms | ja; zusätzlich an eingehende Daten gekoppelt, damit es im Hintergrund hält |
| Dashboard: Tempo, Akku, Leistung, Spannung, Strom, Controller-/Motortemperatur, Trip, Gesamt | ja (ein Layout) |
| Parken, Kick Start / Stand Stop | ja |
| Blinkerton an/aus (`AT+TLVOICEOFF`) | ja |
| Zweistufiges Wiederverbinden (direkt, dann Scan nach Name) | ja |
| Modellabfrage (`AT+DEVICE?`) | ja, Anzeige am Dashboard-Ende |

## Bewusst nicht enthalten (mögliche nächste Schritte)

- **Fahrtenaufzeichnung mit GPS, Live-Streaming, vier Dashboard-Layouts:** machbar (SwiftData,
  CoreLocation), für den ersten Aufschlag zurückgestellt.
- **Widget, Quick-Settings-Kachel:** iOS hat keine Entsprechung der Kachel. Ein Widget oder eine
  Lock-Screen-Steuerung wäre möglich, aber iOS erlaubt Widgets keine laufende BLE-Verbindung.
- **NFC-Diagnose und Klonen von Tags:** nicht übernommen. iOS kann Tag-UIDs nicht frei schreiben oder
  klonen, und ein Nachbau von Zugangs-Tags ist ohnehin heikel.
- **Höchstgeschwindigkeit-Regler:** Die Doku beschreibt dafür keine Frames, deshalb fehlt er. Zudem kann
  eine höhere Begrenzung die Straßenzulassung kosten.
- **PIN ändern (`AT+PWDM`) und Firmware-Update:** weggelassen. Der TI-OAD-Dienst (`F000FFC1/FFC2`) wird
  bewusst nicht angesprochen.

## Annahmen

1. **Blinkerton:** Die Doku sagt, bei diesem Modell bedeute die Abfrage `:1` "Ton an". Gesendet wird
   `AT+TLVOICEOFF[1]` für an und `[0]` für aus. Falls es umgekehrt wirkt, in `ScooterCommand.voiceCommand` tauschen.
2. **Modus beim Entparken:** Kick Start nutzt das Frame für "Parken aus" (`0x82`), Stand Stop `0xA2`. Ob `0xA2`
   allein entparkt oder dauerhaft wiederholt werden muss, geht aus der Doku nicht hervor. Die App sendet beim
   Umschalten einmalig.
3. **Parken-Schalter:** Wie in der Vorlage wird er nur einmal aus der ersten Telemetrie übernommen und
   danach nur durch Antippen geändert, weil Kick-Start-Frames das Park-Bit sonst kippen.
4. **Hintergrundbetrieb:** Mit aktivem Hintergrundmodus hält der Heartbeat über eingehende Notifications.
   Ob iOS die App lange genug wach hält, muss sich bei einer echten Fahrt zeigen.

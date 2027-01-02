# DanceWithMe iOS

iPhone-App zu DanceWithMe (Android: Repo `DanceWithMe`, Backend: `DanceWithMeReST`, derselbe Server).
Aufbau: Kotlin Multiplatform für die Logik, SwiftUI für die Oberfläche.

- `shared/`: KMP-Modul (Paket `at.dancewithme.shared`): Server-Aufrufe (`DanceWithMeApi`, Ktor), Login und Token-Erneuerung, Modelle, reine Logik (Wochenraster, Einladungscodes, Kursfarben, Nachrichten, Tempo, Formularprüfung). Für iOS als Framework `Shared`, für Tests auf der JVM.
- `iosApp/`: SwiftUI-App. Das Xcode-Projekt wird aus `iosApp/project.yml` mit XcodeGen erzeugt (`cd iosApp && xcodegen generate`) und ist nicht im Git.
- `iosApp/Config/*.xcconfig`: Server-Adresse, Google-Client-IDs; Geheimes in `Config/Secrets.xcconfig` (nicht im Git, Vorlage `Secrets.example.xcconfig`).

## Prüfen

Vor jedem Commit:

    ./gradlew :shared:jvmTest

Swift lässt sich nur auf einem Mac bauen; das erledigt die CI (`.github/workflows/ci.yml`, macOS-Runner). Auf einem Mac:

    cd iosApp && xcodegen generate && open DanceWithMe.xcodeproj

## Aufbau der App

- `DanceWithMeApp.swift`: Einstieg; `RootView` wählt nach `AuthState` zwischen Laden, Login und Tabs (Schedule, Training, Profile)
- `AppModel.swift`: hält `DanceWithMeApi`, Login-Zustand, offenen Tab, Einladungscode aus Links (`dancewithme://join/<Code>`), Hinweise (Toast)
- `Support/KeychainStore.swift`: Login im Schlüsselbund (`SessionStore` aus `shared`)
- `Schedule/`, `Training/`, `Profile/`, `Teacher/`: die Bildschirme wie in der Android-App
- Konto löschen: `Profile/DeleteAccountView.swift`, `DanceWithMeApi.deleteAccount` (`DELETE /api/auth/me`; mit Passwort, außer bei reinen Google-Konten).
- Melden und Blockieren: `Common/PersonMenu.swift` (drei Punkte bei Nachrichten, im Kurs und bei Schülern), `Profile/BlockedPeopleView.swift`, Logik in `shared` (`Moderation.kt`). Meldungen prüft ein Admin auf der Admin-Seite des Servers.
- Nutzungsregeln: `Login/TermsView.swift` nach dem Login, bis der Server `termsAccepted` meldet; Text in `docs/terms.html`. Ändert er sich wesentlich, `Terms.VERSION` am Server erhöhen.
- Songs der Playlists kommen vom Server (`GET /api/training/playlists/{id}/songs`); die App hat keinen YouTube-Schlüssel, weil ihr Build öffentlich ist.
- Tanzstile (Name, Beschreibung, Reihenfolge) kommen vom Server (`Training.stylesOf`), `defaultStyles` nur bis zur Antwort.
- `Schedule/InviteScannerView.swift`: Kamera liest QR-Code oder geschriebenen Einladungscode (VisionKit, nur auf echten iPhones, nicht im Simulator).
- Die App heißt für Benutzer „2 Tiempo“; `DanceWithMe` bleibt der Projektname.
- Fotos lädt `Common/PersonAvatar.swift` (`PhotoLoader`) selbst mit Token; Foto-Upload in `ProfileView` (Multipart). Alle anderen Server-Aufrufe laufen über `DanceWithMeApi`.

## Regeln

- Neue Server-Aufrufe in `DanceWithMeApi` (shared), keine weiteren HTTP-Clients oder Backend-Adressen.
- Neue Logik in `shared/` mit Tests in `shared/src/commonTest`; Tests rufen nie das echte Backend, YouTube oder Google auf (Ktor `MockEngine`).
- Kotlin-Namen, die Swift stören, vermeiden: keine Eigenschaft `description`, nichts, das mit `new`/`init`/`copy` beginnt.
- UI-Texte und Code-Kommentare sind Englisch, gleiche Texte wie in der Android-App.
- Versionen nur in `gradle/libs.versions.toml` bzw. `iosApp/project.yml`; `MARKETING_VERSION` setzt release-please.
- Keine Secrets committen (`Secrets.xcconfig`, `.p8`, Zertifikate).
- Nicht direkt auf `main` arbeiten: ein Branch und ein Pull Request pro Aufgabe; PR-Titel nach Conventional Commits.

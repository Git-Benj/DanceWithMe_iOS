# DanceWithMe for iPhone

The iOS version of DanceWithMe: course schedule, event calendar, training (YouTube songs with the
dancer's count, TikTok videos, metronome) and profile with teacher mode. It talks to the same
DanceWithMeReST server as the Android app.

| Part | What |
| --- | --- |
| `shared/` | Kotlin Multiplatform: server calls (Ktor), login, models and logic, with tests |
| `iosApp/` | SwiftUI app; Xcode project generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen) |
| `fastlane/` | TestFlight upload, used by the release workflow |

## Build

Tests of the shared module run anywhere (also Windows/Linux):

    ./gradlew :shared:jvmTest

The app needs a Mac with Xcode 16 or newer and JDK 21:

    brew install xcodegen
    cp iosApp/Config/Secrets.example.xcconfig iosApp/Config/Secrets.xcconfig   # optional: Google login, team id
    cd iosApp && xcodegen generate && open DanceWithMe.xcodeproj

Xcode builds the Kotlin framework itself (build phase "Build shared Kotlin framework").
Without a Mac, the CI builds the app on GitHub's macOS runners for every pull request and starts it in
an iPhone simulator. The run's artifact `DanceWithMe-simulator` holds a screenshot and
`DanceWithMe-simulator.zip`, which runs in the browser on [Appetize](https://appetize.io/upload).

## Releases

Same as the Android app: Conventional Commit titles, release-please opens the release PR, merging it
tags the version and uploads the build to TestFlight. See [RELEASING.md](RELEASING.md).

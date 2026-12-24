# Releasing

1. Merge pull requests with Conventional Commit titles (`feat: …`, `fix: …`).
2. release-please keeps a PR "chore(main): release X.Y.Z" open (version.txt, `MARKETING_VERSION` in
   `iosApp/project.yml`, CHANGELOG.md).
3. Merging it tags `vX.Y.Z`, creates the GitHub Release, builds the app on a macOS runner and uploads
   it to TestFlight (`fastlane beta`). The build number is the workflow run number.

To upload a tag again: Actions › Release › Run workflow, enter the tag.

## One-time setup

You need an Apple Developer account (99 €/year) and the app in App Store Connect with bundle id
`at.dancewithme`.

GitHub › Settings › Environments › `release`:

| Kind | Name | Value |
| --- | --- | --- |
| Secret | `ASC_KEY_ID` | App Store Connect › Users and Access › Integrations › API key id (role Admin, for cloud signing) |
| Secret | `ASC_ISSUER_ID` | Issuer id on the same page |
| Secret | `ASC_KEY_P8` | The downloaded `.p8` file, base64: `base64 -i AuthKey_XXXX.p8` (PowerShell: `[Convert]::ToBase64String([IO.File]::ReadAllBytes("AuthKey_XXXX.p8"))`) |
| Secret | `YOUTUBE_API_KEY` | Same key as the Android app |
| Variable | `APPLE_TEAM_ID` | Membership › Team ID |
| Variable | `API_BASE_URL` | Optional, default is the ngrok address of the Pi |
| Variable | `GOOGLE_IOS_CLIENT_ID` | Optional: OAuth client of type iOS (Google Cloud console) |
| Variable | `GOOGLE_REVERSED_CLIENT_ID` | Its reversed form, `com.googleusercontent.apps.…` |
| Variable | `GOOGLE_WEB_CLIENT_ID` | The Web client id the server checks (same as Android) |

Without `ASC_KEY_ID` the release still happens, only the TestFlight upload is skipped with a warning.

For Google sign-in the server must accept the iOS client id too: add it to
`dancewithme.google.client-ids` (comma-separated) in DanceWithMeReST.

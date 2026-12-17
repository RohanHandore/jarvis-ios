# Jarvis (iOS)

Native shell for the Jarvis web app at `https://jarvis.rohanhandore.com/app/`.

A single `WKWebView`, no chrome, persistent cookie store, microphone permission
granted to the frame, pull to refresh, external links pushed out to Safari.
The server owns every pixel; this repo only exists because iOS will not let a web
app hold the icon, the keyboard and the mic the way a native one does.

## Build

There is no Mac here, so the build runs on a GitHub Actions macOS runner and
produces an **unsigned** `.ipa`. Signing is done on the phone by SideStore or
SideInstaller with a free Apple ID.

- `xcodegen generate`
- `xcodebuild -project Jarvis.xcodeproj -scheme Jarvis -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO build`
- zip `Payload/Jarvis.app` into `Jarvis.ipa`

Push a `v*` tag and the workflow attaches the ipa to a release.

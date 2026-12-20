# Jarvis (iOS)

Native shell for the Jarvis web app at `https://jarvis.rohanhandore.com/app/`.

A single `WKWebView`, no chrome, persistent cookie store, microphone permission
granted to the frame, pull to refresh, external links pushed out to Safari.
The server owns every pixel; this repo only exists because iOS will not let a web
app hold the icon, the keyboard and the mic the way a native one does.

## The glasses lane

`Sources/Friday.swift` + `FridayView.swift`: hold a conversation with Jarvis through the
Ray-Ban Meta mic and speakers, the way Stark talks to FRIDAY. Full-screen HUD, turns end on
1.3 s of silence, hands-free follow-up re-arms the mic after each reply, "Hey Siri, Jarvis"
opens straight into it via an App Intent. Audio still posts to the voice bridge but in transcript-only mode
(`?transcriptOnly=1`), so it supplies the words and nothing else; the question then goes to the
glasses shim, the same `/v1/ask` and `/v1/look` door Visor answers on for Android, and that
reply is spoken. A look question ("what am I looking at", "read this") takes a still from the
phone camera and posts it to `/v1/look`.

- The phone must have the glasses paired and connected as a Bluetooth headset; without them
  the session runs on the phone's own mic and speaker.
- `UIBackgroundModes: audio` keeps the lane alive with the screen locked.
- Deployment target is iOS 17 for the symbol effects.

## Build

There is no Mac here, so the build runs on a GitHub Actions macOS runner and
produces an **unsigned** `.ipa`. Signing is done on the phone by SideStore or
SideInstaller with a free Apple ID.

- `xcodegen generate`
- `xcodebuild -project Jarvis.xcodeproj -scheme Jarvis -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO build`
- zip `Payload/Jarvis.app` into `Jarvis.ipa`

Push a `v*` tag and the workflow attaches the ipa to a release.
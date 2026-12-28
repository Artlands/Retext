# Developing Retext

Use Swift 6.2 or later on macOS 13 or later. From the repository root,
run `swift build` to compile or `swift run` to build and launch Retext.
The [setup instructions](../README.md#get-started) cover Accessibility
permission and model configuration.

## How a writing request works

1. [AppDelegate](../Sources/Retext/App/AppDelegate.swift) sets up the menu
   bar, global shortcuts, Preferences, and macOS Services. A command from
   the menu or a shortcut goes to [AppState](../Sources/Retext/App/AppState.swift).
2. [SelectionMonitor](../Sources/Retext/Services/SelectionMonitor.swift)
   captures the selection through Accessibility or the clipboard. Retext
   keeps the source element and range when available for later replacement.
3. [WritingTool](../Sources/Retext/Models/WritingTool.swift) supplies the
   instruction. [OpenAIService](../Sources/Retext/Services/OpenAIService.swift)
   sends it and the selection to the configured chat completions endpoint.
   [SettingsStore](../Sources/Retext/Services/SettingsStore.swift) manages
   preferences and stores provider keys in Keychain.
4. [SuggestionBubbleView](../Sources/Retext/UI/SuggestionBubbleView.swift)
   shows the editable result. On **Replace**, Retext checks the selection
   before writing through Accessibility or pasting into the editor.

[TextServiceProvider](../Sources/Retext/Services/TextServiceProvider.swift)
handles the two macOS Services. The grammar service returns text directly
to the calling app. The explanation service opens a read-only popup.

## Tests and visual review

Run `swift test` for offline regression coverage of request cancellation,
duplicate requests, model discovery, provider errors, selection ranges,
and login registration.

To render the Writing Tools panel at 460 and 560 points using sample text,
run the visual test with an output directory. The README uses the wider
[panel screenshot](writing-tools.png).

```sh
RETEXT_SNAPSHOT_DIR=/tmp swift test --filter VisualReviewTests
```

For a manual check, configure a provider and try Writing Tools and Explain
in TextEdit and a browser. Cancel a slow request, change the selection before
clicking **Replace**, and check the clipboard fallback in Outlook or VS Code.
Copy something immediately after replacement to check that it survives.
Check panel placement on a second display and permission recovery after a
rebuild.

## Build a disk image

Run `./scripts/build_dmg.sh` for an ad-hoc signed Apple silicon build.
The script stages `dist/Retext.app` and creates `dist/Retext.dmg`.
Set `BUILD_ARCHS="--arch arm64 --arch x86_64"` for a universal build.

To sign with Developer ID and notarize the app, substitute your certificate
name and saved notarytool profile. Omit `NOTARY_PROFILE` to skip notarization.

```sh
CODESIGN_ID="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="your-notarytool-profile" \
./scripts/build_dmg.sh
```

## Icons

The README uses the [app icon](../Assets/RetextIcon.svg) directly. After
editing it or the [menu bar template](../Assets/RetextStatusIcon.svg),
regenerate the corresponding `AppIcon.icns` or `RetextStatusIcon.pdf` in
[Resources](../Sources/Retext/Resources).

## Roadmap

Ideas for future work include streaming suggestions, AppleScript and
Shortcuts actions, and dedicated adapters for additional model providers.

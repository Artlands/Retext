<p align="center">
  <img src="Assets/RetextIcon.svg" width="96" alt="Retext icon">
</p>
<h1 align="center">Retext</h1>
<p align="center">Writing tools for the Mac apps you already use.</p>
<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-35383d?logo=apple&amp;logoColor=white" alt="macOS 13 or later">
  <img src="https://img.shields.io/badge/Swift-6.2%2B-e85535?logo=swift&amp;logoColor=white" alt="Swift 6.2 or later">
  <a href="https://github.com/Artlands/Retext/releases/latest"><img src="https://img.shields.io/github/v/release/Artlands/Retext?color=35383d&amp;logo=github&amp;logoColor=white" alt="Latest release"></a>
  <a href="https://github.com/Artlands/Retext/releases"><img src="https://img.shields.io/github/downloads/Artlands/Retext/total?label=asset%20downloads&amp;color=087C60" alt="Total GitHub release asset downloads" title="Downloads of all release files, including checksums"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-087C60" alt="MIT License"></a>
</p>
<p align="center">
  <a href="https://github.com/sponsors/Artlands"><img src="https://img.shields.io/badge/Sponsor-Artlands-bf3978?logo=githubsponsors&amp;logoColor=white" alt="Sponsor Artlands"></a>
  <a href="https://paypal.me/lijie0416"><img src="https://img.shields.io/badge/PayPal-paypal.me%2Flijie0416-00457C?logo=paypal&amp;logoColor=white" alt="Donate via PayPal"></a>
</p>

<p align="center">
  <img src="docs/writing-tools.png" width="560" alt="Retext’s Writing Tools panel corrects “Thanks for meet with me” to “Thanks for meeting with me” and offers Copy, Retry, Dismiss, and Replace.">
</p>

Select a draft in Mail or Notes and press **⌥⇧R** (Option–Shift–R).
Retext opens a floating panel with a proofread version above your original.
Edit the suggestion, try a different tone, or press **⌘Return** to replace
the selection.

Reading a PDF or webpage? Select a passage and press **⌥⇧X** (Option–Shift–X)
for a plain-language explanation in a read-only popup.

## Get started

Retext runs on Apple silicon and Intel Macs with **macOS 13 Ventura or later**.

1. [Download Retext v0.1.0](https://github.com/Artlands/Retext/releases/download/v0.1.0/Retext-0.1.0.dmg)
   and open the disk image. If you’re upgrading, quit the running copy first.
2. Drag **Retext.app** to Applications and open it from there.

The [release notes](https://github.com/Artlands/Retext/releases/tag/v0.1.0)
include the SHA-256 checksum.

### Set up Retext

Retext opens **Preferences** when you launch it. Use the menu bar icon to
reopen Preferences or enable **Start at login**.

1. Click **Open Accessibility Settings** and enable **Retext** under
   **Privacy & Security → Accessibility**. Retext uses this permission to
   read and replace selected text in other apps.
2. Under **Provider & Model**, choose a provider from the table below.
   If it requires an API key, enter it under **API Key** and click **Save**.
3. Pick a chat model or type its exact name. Try selecting a sentence in
   TextEdit and pressing **⌥⇧R**.

| Provider | Setup |
| --- | --- |
| **OpenAI** | Enter your OpenAI API key. The default model is `gpt-5-nano`. |
| **Local (Ollama/LM Studio)** | Start your local server and check its base URL. Retext defaults to `http://localhost:11434/v1`. |
| **Custom endpoint** | Enter an OpenAI-compatible base URL. Retext appends `/chat/completions` when requesting a suggestion. |

Local and custom providers only need a key if the server requires one.
Retext stores each provider’s key separately in macOS Keychain.

### What gets sent to the model?

Retext sends the selected text and the tool’s instructions to your configured
provider without redacting the text. **⌥⇧R** sends the first proofreading
request immediately. Choosing another tool or clicking **Retry** sends the
original selection again.

## Using Retext

### Writing Tools

Press **⌥⇧R** or choose **Writing Tools…** from the menu bar to start
with **Proofread**. Once the suggestion appears, you can try another tool.

- **Rewrite** improves clarity and flow. Choose **Friendly**, **Professional**,
  or **Concise** to change the tone or length.
- **Translate** works in both directions between the languages you set in
  **Preferences → Translation**. The default pair is English and Chinese.
- Open **More** for **Summary**, **Key Points**, **List**, or **Custom**.
  Save your own instruction under **Preferences → Custom writing tool**.

Edit the result directly in the panel. Choose **Copy** to use it elsewhere,
**Retry** for a fresh suggestion, or **Replace** (⌘Return) to apply your edits.
Press **Esc** to dismiss the panel or **Cancel** to stop a request in progress.

Keep the original text selected until you replace it. In Outlook and VS Code,
Retext checks the selection before pasting through the clipboard. If Retext
can’t verify the selection, the panel stays open so you can copy the result.

### Explain and macOS Services

Press **⌥⇧X** or choose **Explain Selection…** from the menu bar to read
an explanation without changing the source text.

In apps that support macOS Services, right-click selected text and open
**Services**. **Explain with Retext** opens the same popup. **Fix Grammar
with Retext** replaces the selection directly, skipping the review panel.

## Support

[Get help](.github/SUPPORT.md) · [Report a bug or suggest a feature](https://github.com/Artlands/Retext/issues/new)

If Retext helps you write, you can support development through
[GitHub Sponsors](https://github.com/sponsors/Artlands) or
[PayPal](https://paypal.me/lijie0416).

## Development

<details>
<summary>Build from source with Swift 6.2 or later</summary>

Install Xcode or the Xcode Command Line Tools, then run these commands in
Terminal.

```sh
git clone https://github.com/Artlands/Retext.git
cd Retext
swift test
swift run
```

The first launch with `swift run` installs `~/Applications/Retext.app` and opens it.

</details>

See the [developer guide](docs/DEVELOPMENT.md) for the app architecture,
regression tests, panel screenshots, and DMG packaging.

## License

[MIT License](LICENSE) · Copyright © 2026 Artlands

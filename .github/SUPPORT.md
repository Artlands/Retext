# Retext support

## Common questions

**Why does Retext still ask for Accessibility permission?**

Open **System Settings → Privacy & Security → Accessibility**. If you rebuilt
Retext or moved the app, remove the old entry and add the copy you’re running.
For `swift run`, that’s `~/Applications/Retext.app`.

**What if a shortcut does nothing?**

Select a sentence in TextEdit and choose **Writing Tools…** or **Explain
Selection…** from Retext’s menu bar icon. If the menu works, check whether
another app uses the same shortcut. If only one app has trouble, try its
**Services** menu with the text selected.

**Why didn’t Replace change my text?**

Retext checks the original selection before replacing it. Keep the text
selected and let the editor regain focus. If the selection changed, click
**Copy** to keep the suggestion and paste it yourself. For read-only text
such as a PDF passage, use **Explain Selection…**.

**Why is my model missing?**

Check the provider and base URL in **Preferences**. Save any API key changes
with **Save** or Return, then click the refresh button next to **Model**.
Model lists depend on the endpoint and key. If the server doesn’t list
models, type the exact model name in the field below the menu.

**How do I start Retext quietly?**

Choose **Start at login** from the menu bar. Opening Retext manually shows
Preferences, even when the app is already running.

**Do I need to set up Retext again after the rename from InplaceAI?**

Retext migrates your settings, API keys, and login item automatically as
it uses them. You may need to grant Accessibility permission to the new app.

## Report a bug or request a feature

[Search existing issues](https://github.com/Artlands/Retext/issues) or
[open a new issue](https://github.com/Artlands/Retext/issues/new).
For a bug, include your macOS version, the app you selected text in, the
Retext command you used, and what happened. A short example with made-up
text helps others reproduce the problem.

Issues are public. Remove API keys, private text, and sensitive server
addresses from reports and screenshots.

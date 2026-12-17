# Stream Deck: Ignore Next Sleep key

One key that shows whether Ignore Next Sleep is on, and toggles it when pressed. It uses the
free [Stateful Executor](https://github.com/pandomic/stream-deck-stateful-executor) plugin,
whose Matcher action runs one Shortcut on a press and another on a timer, and picks the key's
icon from the Shortcut's output.

## Files

- `AOD Toggle Ignore.shortcut`: runs Toggle Ignore Next Sleep and outputs `On` or `Off`.
- `AOD Get Ignore.shortcut`: runs Get Ignore Next Sleep and outputs `On` or `Off`.
- `IgnoreSleep-On.png` / `IgnoreSleep-Off.png`: 144×144 key icons. Keep them here; the plugin
  loads icons from their path each time.

## Setup

1. Run the current AutoOfficeDaemon build (one with the App Intents), so Shortcuts knows its actions.
2. Double-click each `.shortcut` file and choose Add Shortcut. Keep the names; the key refers to them.
3. Check it from Terminal; it should print `On` or `Off`:

   ```bash
   shortcuts run "AOD Get Ignore" --output-path /tmp/aod-state.txt && cat /tmp/aod-state.txt
   ```

4. Install Stateful Executor, and drag its **Matcher** action onto a key. The Marketplace search
   may not find it; use the direct
   [Marketplace page](https://marketplace.elgato.com/product/stateful-executor-e9612a4f-b8d7-44f8-a5ed-9ad9f9ae3064),
   or download the `.streamDeckPlugin` file from the
   [GitHub releases](https://github.com/pandomic/stream-deck-stateful-executor/releases)
   and double-click it. Version 0.2.0.0 is the one this was set up with.
5. Icons: use the key's own two states (the dots under the key in the Stream Deck app).
   The plugin shows the first state when a matcher matches and the second when none does.
   - First state: `IgnoreSleep-On.png`. Second state: `IgnoreSleep-Off.png`.
   - Leave the Title empty, **Enable custom icons** off and the custom titles blank.
6. In the key's settings:
   - **Enable success indicator**: off, or it flashes a checkmark after every poll.
   - **Enable polling action**: Shortcut, `AOD Get Ignore`, interval 3–5 seconds. Each poll
     starts the `shortcuts` tool, so the default of 1 second is more than needed.
   - **Enable click action**: Shortcut, `AOD Toggle Ignore`.
   - **Add Matcher**: Field empty, operator **string equals** (or string includes), value `On`,
     its own title and icon blank. The output is exactly `On` or `Off`, with no trailing newline.
     Don't use the plain **equals**: that one compares numbers, so `On` never matches and the
     key stays on its second state.

The key updates straight after a press (the toggle returns the new state), and otherwise on
the next poll. It only polls while the key is on screen.

## Troubleshooting

- **Caution triangle on the key**: the Shortcut failed or isn't set. Check that the click and
  polling actions each have a Shortcut chosen; with none, the menu shows the placeholder
  "Shortcut".
- **The setting flips on its own every few seconds**: polling is running `AOD Toggle Ignore`.
  Polling must be `AOD Get Ignore`; only the click action toggles.
- **The press works but the key doesn't change**: the matcher's operator is the plain **equals**
  (stored as `"="`), which compares numbers. Use **string equals**.
- **Checking what the plugin does**: its log is
  `~/Library/Application Support/com.elgato.StreamDeck/Plugins/com.vlad-gramuzov.stream-deck-stateful-executor.sdPlugin/logs/`.
  "Error deleting temp files" there is harmless: it tries to delete an input file it never
  created. The key's saved settings (Shortcut names, matcher operator, current state) are in
  the Stream Deck profile's `manifest.json` under `ProfilesV3`.
- **Text on the key instead of icons** (not tried): put `{{= it }}` in the Custom Titles'
  matched and unmatched titles to show the raw `On`/`Off`.

## Rebuilding the Shortcuts

The `.shortcut` files were generated from a plist and signed with
`shortcuts sign --mode anyone`. They imported and ran correctly on 2026-12-17. If an action
shows as missing after a future import, build the two
Shortcuts by hand instead: each is the AutoOfficeDaemon action, then a Text action holding its
result, then Stop and Output with that Text.

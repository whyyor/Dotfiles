---
name: simtap
description: "See and drive the user's iOS simulator from the shell with simtap: snapshot the screen's elements, tap, swipe, type, press Home, take screenshots, open URLs and launch apps. Use when the user asks you to check, test, click through or reproduce something in their iOS app or simulator, verify a UI change, or 'look at the simulator'. The user may be watching the same simulator live in a terminal pane. Requires the simtap CLI."
---

# simtap

simtap runs the user's iOS simulator slim and headless (no Simulator window) and streams it into a terminal pane the
user can watch and click. You drive **the same device** from the shell. Everything you do happens on screen in front
of the user, so act deliberately and say what you're doing.

The installed binary is the authority for syntax: `simtap help`.

## Workflow: look → act → verify

```bash
simtap status          # which device, booted?, slim?, is the user's viewer running?
simtap ui              # compact snapshot of what's on screen
```

`simtap ui` prints JSON with `data.capture.rows`, one element per row: `ref|actions|role|label|value`, e.g.
`e117|tap|button|Settings|`. Refs are valid for about 60 seconds and only for that screen: take a new snapshot after
anything changes the screen (a tap that navigates, a scroll, typing, a reload).

```bash
simtap tap e117                     # tap by ref from your latest `simtap ui` (preferred; simtap remembers its snapshot id)
simtap tap --label "Sign in"        # or by accessibility label / --id identifier
simtap tap 201 640                  # or by point (x y in points, origin top-left; screen size is data.capture.screen)
simtap tap e12 --hold 1             # long press;  --count 2 = double tap
simtap type "hello@example.com"     # types into the focused field (tap the field first)
simtap scroll down                  # or: simtap swipe X1 Y1 X2 Y2 [seconds]
simtap button home                  # home | lock | siri
simtap screenshot                   # prints a PNG path; read it to see the screen
simtap open "myapp://deeplink"      # URLs and deep links
simtap launch com.example.app       # also: terminate BUNDLE_ID, apps
```

After every action, verify with `simtap ui` (cheap, text) or `simtap screenshot` (when layout, colours or images
matter). Don't assume a tap worked.

## Rules

- **Device:** act only on the device `simtap status` reports. Don't boot, erase or shut down simulators, change
  settings, or reset apps unless the user asks. If nothing is booted, run `simtap boot` (it boots the slim profile).
- **The user is watching:** keep actions purposeful; don't flood taps. If the user is clearly interacting with the
  viewer at the same time, pause and ask.
- **Prefer refs/labels over coordinates.** Use points only when the element has no accessible label (games, canvases,
  custom-drawn widgets), and take a screenshot first to aim.
- **Flutter apps:** only widgets with semantics appear in `simtap ui`. If an element is missing, fall back to a
  screenshot + point tap, and suggest adding `Semantics`/`Tooltip` to icon-only buttons. Run, hot reload and logs are
  separate (use the project's Flutter workflow, e.g. `flutter run` / the `flutter-dev` skill).
- **Private data:** screenshots can contain the user's personal data. Use them only for the task.
- **Errors:** AXe errors are JSON with `error.code` and `nextSteps`; follow them (usually: take a fresh `simtap ui`).

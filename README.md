<p align="center">
  <img src="screenshot-app/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="128" height="128" alt="Glance app icon">
</p>

# Glance

**Beautiful screenshots in two keystrokes.** Glance is a native macOS menu bar app that captures any area, window or screen, frames it on a polished background, lets you mark it up, and puts the result on your clipboard — ready to paste into Slack, docs or a tweet.

> Native Swift · ScreenCaptureKit · Retina-sharp output · 100% offline

---

## Highlights

- ⚡️ **Instant capture** — area, window or full screen from a global shortcut
- 🖼️ **Any image, not just captures** — open a file, paste from the clipboard or drop an image on the menu bar icon
- 🧊 **Frozen screen** — menus, tooltips and hover states stay put while you select
- 🔍 **Pixel-perfect selection** — magnifier loupe, crosshair and snapping to window edges
- 🎨 **Presentation-ready in one step** — gradient, custom-colour or image backgrounds, aspect ratio presets for social posts, macOS window frames, padding, rounded corners and a soft shadow
- ✏️ **Markup tools** — arrows, lines, boxes, circles, a freehand pen, a highlighter, text, numbered steps, pixelation or blur for sensitive data, and a spotlight to dim everything else
- 🛡️ **Hide sensitive data in one click** — emails, phone numbers, card numbers and API keys found on your Mac and pixelated
- 🔤 **Copy text from anywhere** — select any area and its text lands on the clipboard, recognized on your Mac
- 📌 **Pin on top** — keep a finished screenshot floating above every window while you work
- 📋 **Copy or save** — Retina-resolution PNG to the clipboard or a folder you choose
- 🕘 **Recent captures** — reopen any of your last 10 screenshots, annotations included
- 🔒 **Private by design** — no accounts, no cloud, no network access

---

## Features

### Capture anything

**Area, window, full screen or just the text — one shortcut each.**

- **Area capture (⇧⌘1)** — drag to select any region, on any of your displays.
- **Window capture (⇧⌘1, then click)** — hover a window to highlight it, click to capture it. The window is captured *on its own*: even parts hidden behind other windows are included, corners stay transparent, and there's no desktop clutter behind it.
- **Full-screen capture (⇧⌘2)** — the whole display under your pointer, in one keystroke.
- **Capture Text (⇧⌘8)** — select an area (or click a window) exactly like an area capture, and the text in it is copied to the clipboard as plain text. Works on text you can't select: error dialogs, videos, images, slides. Line breaks follow the layout, the language is detected automatically, and a small message by the pointer confirms "Copied 3 lines" or "No text found" (VoiceOver reads it too). No editor opens and nothing is added to Recent Captures. Recognition runs entirely on your Mac.
- **Multiple displays** — every display is frozen and selectable at once; the editor opens on the display you captured.
- **Works from anywhere** — it lives in the menu bar, with no Dock icon and no windows in your way.

### Bring any image

**Beautify screenshots you already have — an old capture, a design export, something a colleague sent.**

- **Open Image… (⌘O in the menu)** — pick one or more PNG, JPEG, HEIC, TIFF, GIF (first frame) or WebP files.
- **Open from Clipboard** — opens the image you copied in any app, or an image file copied in Finder. Enabled only when there's an image to paste.
- **Drag & drop** — drop image files onto the menu bar icon.
- **Same size as on screen** — Retina images (144 DPI), including the ones Glance exports, open at their real on-screen size; photos are shown the right way up.
- **Just like a capture** — the same editor, your remembered style, and a place in Recent Captures.

### Selection that respects your pixels

**Frame exactly what you mean.**

- **Frozen screen** — the moment you press the shortcut, every screen is frozen. Open menus, tooltips and hover effects stay exactly as they were while you select, and end up in the capture.
- **Magnifier loupe** — a zoomed-in view of the pixels under your pointer (21×21 px at 6×), with the exact pixel outlined and its coordinates shown.
- **Crosshair guides** — full-screen guide lines through the pointer help you line things up.
- **Smart snapping** — selection edges snap to window and screen edges. Hold **⌥ Option** for free-hand precision.
- **Live size readout** — see the selection's dimensions as you drag.

### Make it presentation-ready

**From raw grab to polished image — automatically.**

- **Background presets** — 6 hand-picked gradients (Violet, Sky, Mint, Peach, Rose, Midnight), plain white, or transparent.
- **Custom backgrounds** — your own solid colour or two-colour gradient (↘ ↓ → ↗), picked with the standard macOS colour panel and shown live on the canvas. Your colours are kept when you switch to a preset and back.
- **Image backgrounds** — use a wallpaper, photo or brand image (PNG, JPEG, HEIC): click **Choose Image…** or drop an image file onto the background swatches. It fills the canvas at any aspect ratio, cropped at the edges and never stretched, with an optional **Blur** (0–40) so busy photos don't compete with the screenshot. Your last 6 images stay as swatches; right-click one to remove it.
- **Aspect ratio presets** — Auto, 16:9 (X, LinkedIn, YouTube), 1:1, 4:5 (portrait posts) or 9:16 (stories), so feeds never crop your image. The screenshot stays centred and the background fills the extra space.
- **Adjustable padding** (0–160 pt) and **rounded corners** (0–32 pt).
- **Window frame** — wrap any capture in a light or dark macOS window, with traffic lights and an optional title (e.g. a file name). The title bar sits above the screenshot, so nothing is covered.
- **Soft drop shadow** that makes the screenshot float above the background.
- **Remembers your style** — your background, aspect ratio, padding, corners, frame and colour carry over to the next screenshot (the frame title stays with its image). One click resets to defaults.
- **What you see is what you export** — the editor and the exported image are rendered by the same view, pixel for pixel.

### Mark it up

**Say what you mean, right on the screenshot.**

| Tool | Key | What it's for |
|---|---|---|
| ↗ Arrow | **A** | Point at things. Smooth, tapered arrows; hold **Shift** to snap to 45°. |
| ／ Line | **L** | Underline or connect things without an arrowhead. Hold **Shift** to snap to 45°. |
| ▭ Rectangle | **R** | Box an area. Hold **Shift** for a square. |
| ◯ Ellipse | **O** | Circle the thing that matters. Hold **Shift** for a circle. |
| ✍️ Pen | **D** | Draw freehand: a squiggle under a word, a rough circle, a check mark. Strokes are smoothed into clean curves, and a click draws a dot. |
| 🖍 Highlighter | **H** | Mark a line of text or a value like a marker on paper: the text stays crisp. Hold **Shift** to keep the height and sweep along a line. |
| **T** Text | **T** | Add a label. Click, type, press Enter. Double-click a label to edit it. |
| ① Counter | **N** | Number the steps in a flow — each click adds the next number. |
| ▦ Pixelate | **P** | Hide emails, names, tokens and other sensitive data. Switch between **Pixelate** and a smooth **Blur** in the toolbar; your choice is remembered, and picking a style while an area is selected changes that area. |
| ◎ Spotlight | **S** | Dim everything except the area that matters. Draw several to keep more areas bright. |

- **6 colours** — red, orange, yellow, green, blue, white.
- **Edit after drawing** — click any annotation to select it, drag to move (**Shift** locks the axis), **⌫** to delete, or pick a colour to recolour it.
- **Resize handles** — drag the ends of an arrow or line, the corners and edges of a box, ellipse or pen stroke, or the corner of a label or number badge to scale it. **Shift** keeps 45° angles, squares, circles, a pen stroke's proportions and a highlight's height.
- **Click the stroke** — lines, ellipses and pen strokes are picked by what's drawn, not the box around them, so with a tool you can draw inside an ellipse or a loop without grabbing it.
- **Double-click to edit text** — fix a typo in place; clear the text to remove the label.
- **Full undo/redo** (⌘Z / ⇧⌘Z) for every change: adding, moving, resizing, editing, recolouring, deleting.
- **Real pixelation** — each block is the *average* of the pixels beneath it, so text becomes genuinely unreadable instead of flickering through.
- **Or a smooth blur** — nicer for faces and backgrounds on a clean UI, with no dark edges. For passwords and keys, Pixelate is the safer choice.
- **Hide Sensitive Data (⇧⌘H)** — the shield button finds email addresses, phone numbers, payment card numbers (valid checksum only) and API keys or tokens (`sk-…`, `ghp_…`, `github_pat_…`, `xox…`, `AKIA…`, `AIza…`, JWTs and long random-looking strings) and covers each one with a tight Pixelate area. Text is recognized on your Mac, nothing leaves it. A message tells you how many items were hidden; the areas are regular pixelate areas you can move, resize or delete, one **⌘Z** removes them all, and running it again skips what's already hidden. Turn on **Settings → General → Hide sensitive data in new captures** to run it whenever a new capture opens. *Detection helps but isn't a guarantee — always check before you post.*

### Zoom in on the details

- **Pinch to zoom**, two-finger scroll to pan — native trackpad gestures.
- **⌘+ / ⌘−** to zoom, **⌘0** to fit, **⌘1** for actual size (10%–800%).
- Large captures open fitted to the window; small ones at 100%. Changing the aspect ratio fits the canvas again the same way.

### Share it

**Paste it anywhere in a second.**

- **Copy (⌘C)** — puts the finished image on the clipboard (PNG + TIFF, so it pastes into every app).
- **Copy Text (⌥⌘C)** — the button next to Copy; copies the text in the image as plain text, as you see it: text you pixelated or blurred stays hidden. The editor stays open.
- **Save (⌘S)** — writes a PNG to the folder you choose (Glance asks on the first save; change it in Settings), named like macOS does (`Screenshot 2026-11-07 at 15.04.32.png`). Existing files are never overwritten.
- **Retina-sharp** — exports at the full resolution of your display, with correct DPI so images open at their on-screen size.
- **Transparent PNGs** — choose the "None" background to keep transparency, shadow included.

### Pin it on top

**Keep a reference in sight: a design to match, an error to fix, numbers to copy into a form.**

- **Pin (⇧⌘P)** — opens the finished image, exactly as it would be exported, in a window that floats above all others, in every Space and next to full-screen apps. The editor stays open.
- **Move and resize** — drag anywhere on the pin to move it; pinch, scroll or drag its edges to resize it, always in proportion. It opens at its real size, or smaller to take up no more than 60% of the screen.
- **Stays out of the way** — using a pin doesn't switch you away from the app you're working in.
- **Right-click** for Copy, Save…, Open in Editor, Opacity (100%, 75%, 50%) and Close.
- **As many as you need** — close each with the button that appears when you point at it, or click it and press **Esc** or **⌘W**. Pins are gone when you quit Glance.

### Pick up where you left off

- **Recent Captures** — the menu bar keeps your last 10 screenshots with thumbnails. Pick one to reopen it with its annotations and style, exactly as you left it.
- **Nothing lost by closing** — closing an editor keeps your edits in Recent Captures; only *Discard* throws them away.
- **Memory only** — history is compressed in the background, never written to disk, and gone when you quit. **Clear History** empties it at any time.

### Fits into your Mac

- **Menu bar app** — out of sight until you need it.
- **Custom shortcuts** — record your own global shortcuts for each capture mode in Settings, or clear the ones you don't need.
- **Open at login** — one toggle.
- **Hide sensitive data automatically** — optional, off by default: new captures open with emails, card numbers and keys already pixelated.
- **Floating editor** — stays above other windows; open several at once.
- **Forgiving** — Esc only deselects; closing an editor with annotations asks before discarding your work.

### Private and fast

- **No network access at all** — no accounts, no uploads, no analytics.
- **Native Swift** — built with ScreenCaptureKit, Vision, SwiftUI and AppKit. No Electron, no web views.
- **Light on resources** — no background processes besides the menu bar icon.

---

## Keyboard shortcuts

### Global

| Shortcut | Action |
|---|---|
| ⇧⌘1 | Capture area (click instead of dragging to capture a window) |
| ⇧⌘2 | Capture full screen |
| ⇧⌘8 | Capture text: copy the text in an area (click to use a window) |

All of them can be changed or cleared in **Settings → Shortcuts**.

### In the menu bar menu

| Shortcut | Action |
|---|---|
| ⌘O | Open Image… |
| ⌘, | Settings… |
| ⌘Q | Quit Glance |

### While selecting

| Key | Action |
|---|---|
| Drag | Select an area |
| Click | Capture the highlighted window |
| ⌥ Option (hold) | Disable edge snapping |
| Esc | Cancel |

### In the editor

| Shortcut | Action |
|---|---|
| A · L · R · O · D · H · T · N · P · S | Arrow · Line · Rectangle · Ellipse · Pen · Highlighter · Text · Counter · Pixelate · Spotlight |
| Shift (while drawing or resizing) | 45° arrows and lines · squares · circles · proportional pen strokes · fixed-height highlights · axis-locked moves |
| Double-click text | Edit the label |
| ⌫ | Delete selected annotation |
| ⌘Z / ⇧⌘Z | Undo / Redo |
| ⌘C | Copy to clipboard and close |
| ⌥⌘C | Copy the text in the image |
| ⇧⌘H | Hide sensitive data |
| ⇧⌘P | Pin on top of all windows |
| ⌘S | Save PNG and close |
| ⌘+ / ⌘− / ⌘0 / ⌘1 | Zoom in / out / fit / actual size |
| Esc | Deselect |
| ⌘W | Close editor |

### On a pinned screenshot

| Shortcut | Action |
|---|---|
| Drag | Move |
| Pinch, scroll or drag an edge | Resize |
| Right-click | Copy, Save…, Open in Editor, Opacity, Close |
| Esc or ⌘W | Close (click the pin first) |

---

## Requirements

- macOS 27.2 or later
- **Screen Recording** permission (asked for on first capture)
- Glance asks where to save screenshots the first time you save; change the folder in **Settings → Export**

## Installation

### Build from source

1. Open `screenshot-app.xcodeproj` in Xcode 27 or later.
2. Select your development team under *Signing & Capabilities*.
3. **Product → Archive**, then **Distribute App → Custom → Copy App**.
4. Move the exported **Glance.app** to **/Applications** and open it.

> Run it from /Applications rather than straight from Xcode for daily use: macOS ties the Screen Recording permission and the "Open at login" item to the app's location and signature.
>
> Debug builds (**⌘R** in Xcode) are a separate app, **Glance Dev** (`com.eugenekwasny.glance.debug`), with their own Screen Recording permission and settings, so they work next to an installed Glance. macOS may ask for access without adding it to the list: click **+** under **Screen & System Audio Recording** and pick the built app (**Product → Show Build Folder in Finder**, then `Products/Debug/Glance.app`); it shows as a second **Glance**. This is needed once, not after every build. If both run at once, give them different capture shortcuts. The suffixes are set in `Config/Debug.xcconfig`.

### First launch

1. Press **⇧⌘1**. macOS asks for Screen Recording access — allow **Glance** in **System Settings → Privacy & Security → Screen & System Audio Recording**.
2. Reopen Glance if macOS asks you to.
3. Optional: enable **Open at login** in Settings (Glance menu bar icon → Settings…).

## Privacy

Glance works entirely offline. Screenshots exist only in memory (including Recent Captures, which is cleared when you quit), on your clipboard, or in the folder you save them to. Images you choose as backgrounds are copied (downscaled) into Glance's own folder inside its sandbox container, so they keep working if the original moves; removing one from the list deletes its copy. Nothing is collected, uploaded or shared. It runs in the macOS App Sandbox: the only access it has is Screen Recording (to capture), the save folder you pick yourself, and the images you choose to open.

---

## For developers

**Stack:** Swift 6 (strict concurrency), SwiftUI + AppKit, ScreenCaptureKit, Vision (on-device text recognition), Core Graphics, Carbon hot keys, `SMAppService`.

```
screenshot-app/
├── App/         Entry point, AppDelegate, shared @Observable state
├── MenuBar/     NSStatusItem and menu
├── Capture/     Capture modes and the coordinator that drives a capture
├── Selection/   Frozen-screen overlay: selection, window picking, loupe, snapping
├── Editor/      Editor window, canvas (zoom/pan), composition, annotations
├── Pin/         Floating windows for pinned screenshots
├── Services/    Capture, render, export, permissions, hot keys, launch at login
└── Settings/    Settings window and shortcut recorder

GlanceTests/     XCTest unit tests (⌘U)
```

**Tests:** press **⌘U** in Xcode or run `xcodebuild test -scheme screenshot-app -destination 'platform=macOS'`. They cover annotation editing and resizing, undo, text editing, selection snapping and cropping, canvas layout per aspect ratio, rendering, ellipses, lines and pen strokes (smoothing, simplification, hit testing, resizing), highlights, pixelation, blur and spotlights, the toolbar fitting the smallest window, opening images (DPI, orientation, clipboard), text recognition (coordinates, line order, on-device OCR), pins (size, resizing, lifecycle), hot keys, preferences and capture history. Tests run inside the app as their host, which skips the menu bar item and global hot keys, and use throwaway defaults suites, so they never touch your settings.

Design notes:

- **One view for screen and export** — `CompositionView` is shown in the editor and rendered by `ImageRenderer` for export, so output always matches the editor.
- **Annotations live in screenshot coordinates**, so they stay attached to content when padding or the aspect ratio changes. Convert with `EditorModel.screenshotOrigin` (computed by `CanvasLayout`), never with `padding`: with an aspect ratio the screenshot sits further in than the padding.
- **Layers, bottom to top:** screenshot → pixelation → blur → spotlight dimming → highlights → other annotations. Clicks select in the same order (`Annotation.drawingLayer`), so whatever is drawn on top is what you click, whatever order things were added in. Highlights are separate views with `.multiply` blending (`HighlightLayer`), since blend modes inside the annotations' `Canvas` don't mix with the image below.
- **Canvas input is handled in AppKit** (`CanvasInputView`), because SwiftUI gestures report wrong locations inside a magnified `NSScrollView`.
- **Global hot keys use Carbon `RegisterEventHotKey`**: no Accessibility permission needed, and the key press isn't leaked to the frontmost app.
- **Text recognition** (`TextRecognitionService`) returns each line with its box in screenshot points, for features beyond copying (auto-redaction, code from a screenshot). Vision's boxes are normalized with a bottom-left origin; convert them only through `TextRecognitionService.screenshotRect(fromNormalized:in:)`. The editor's Copy Text reads the rendered composition, not the original, so pixelated text stays hidden.
- **Hide Sensitive Data** splits into a pure `SensitiveDataDetector` (string → match ranges; regexes, `NSDataDetector`, Luhn and an entropy check, no Vision, fully unit-tested) and `SensitiveDataHider`, which maps each match to a box through `RecognizedLine.bounds(of:)` (Vision's per-substring box, so only the match is hidden) and adds the areas with `EditorModel.hideAreas(_:)` as one undo step. It reads the original screenshot with language correction off, so keys and addresses aren't "corrected".
- **Pins** are non-activating `NSPanel`s owned by `PinRegistry`, showing the bitmap from `RenderService`. `PinWindowController` keeps the scale itself, because AppKit rounds window sizes to whole points and small pinch steps would be lost.

### Releasing a DMG

`scripts/release-dmg.sh` archives the app, exports it signed with Developer ID, notarizes and staples both the app and the DMG, and checks the result with Gatekeeper. It prints the DMG path, SHA-256 and size for the download page.

It writes two identical files, `Glance-<version>.dmg` and `Glance.dmg`; attach both to the GitHub release. The unversioned one gives the landing page a download link that never changes: `https://github.com/glanceapphq/glanceapp/releases/latest/download/Glance.dmg`.

One-time setup: a **Developer ID Application** certificate in your keychain, and a stored notarization profile:

```sh
xcrun notarytool store-credentials glance-notary --apple-id <Apple ID> --team-id 59MJ8J2KF3
```

Bump **Version** / **Build** in the target settings before each release. `--skip-notarize` makes a quick local DMG that other Macs won't open.

### Releasing to the App Store

`scripts/upload-app-store.sh` archives the app and uploads it to App Store Connect, signed for the Mac App Store. `--export` makes a signed `.pkg` locally instead. The same sandboxed build serves both channels: **Check for Updates…** appears only in Developer ID builds, because Apple re-signs App Store and TestFlight copies.

Store texts, review notes and the privacy answers are in [`app-store/metadata.md`](app-store/metadata.md); the privacy policy is at https://glancemac.com/privacy.

## Roadmap

See [ROADMAP.md](ROADMAP.md) for what's in progress and what's next. Ideas and votes are welcome in [Discussions](https://github.com/glanceapphq/glanceapp/discussions).

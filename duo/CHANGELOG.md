# Changelog of the no-Mac fork

> Verified: 2026-11-25 · Source: `b7b8dd8` · Device: one iPhone Duo, iOS 27.2.1

This lists only what this fork adds or changes. Upstream's own changes are in
[CHANGELOG.md](../CHANGELOG.md); they come in through an upstream sync. Each published build is
a [release](https://github.com/TecN01R/wolkaraforever/releases) named `duo-<date>-<commit>`.

Unofficial and unsupported: only tested on one iPhone Duo, with no claims about effectiveness or
correctness.

## 2026-12-29

### Changed

- **The round Jump button is back** (this branch only), with its **Jump button size** slider. It was
  taken out on 2026-12-27. It shows while **Hide right stick** is on, with fixed and with floating
  sticks; **Edit layout** moves it, and **Reset Positions** there puts it back.
- **The jump in the bottom right corner is gone** (this branch only) while that button shows, and
  WolkaraRoue no longer draws its jump icon there. With **Hide right stick** off, floating sticks keep
  the corner as their jump, without an icon. Not yet tried on the device.
- **`duo/build_local.sh` also builds the app's own program** (this branch only), so nearly every
  change can be built on Linux. Icons, `Info.plist`, project settings and the JIT helper still come
  from the last Mac build. Not yet tried on the device.

### Fixed

- **"The ZIP archive has too many entries"** (this branch only). An add-on ZIP with more than 20,000
  files was refused, which stopped the update of a large voice pack. There is no fixed number any
  more: the files must fit in the free space, with 1 GB kept free, and each counts as at least one
  4 KB block. **Backup Add-ons** keeps its own limit of 20,000 files for the whole add-on folder. Not
  yet tried on the device.

## 2026-12-27

### Changed

- **Hide right stick** (this branch only): the **Jump instead of camera stick** switch, removed on
  2026-12-26, is back under this name. With it on there is no camera stick, and the bottom right corner jumps,
  where WolkaraRoue draws its jump icon, with fixed and with floating sticks. Not yet tried on the device.

### Fixed

- **WolkaraRoue's chat, "Tap to type...", did nothing** (this branch only). The add-on asks the app for
  the keyboard with a short signal, and the app never answered it. It now opens the keyboard. Not yet
  tried on the device.
- **Floating sticks covered the game's own buttons** (this branch only, patch 0908). Every touch in
  the stick's half was the stick's, so a quest's **Accept** or a bag under it could not be tapped. The
  stick now appears and steers only once the thumb moves. A tap goes to the game as a click, and a
  press of about half a second is a right click when it lifts (use an item). A drag there is still the
  stick: a window's text cannot be scrolled in that half. Not yet tried on the device.
- **WolkaraRoue: action buttons turned gray in combat** (this branch only). The game hides cooldown
  times from add-ons in combat, and the wheel took a move that was ready for one on cooldown. The
  buttons now show what the game's own do: never gray for a cooldown, blue without enough rage or
  mana, dark when unusable, a red flash while the auto attack or a repeating shot is on, a lit edge on
  a queued move, and a range dot that turns red. Confirmed in combat on the Duo: the icons keep their
  color and the auto attack flashes.

## 2026-12-26

### Fixed

- **Add-On Manager, Bundled tab: tapping the WolkaraRoue row closed the app.** Only the small
  **Install** button at the right worked; a tap beside it crashed. The rest of the row now does
  nothing. Not yet tried on the device.

## 2026-12-25

### Upstream sync

- **248 upstream commits merged** (to `aca291e`, 2026-12-22, upstream's XMAS 1.3): Tolkara
  `edc3628` with reworked touch and mouse input, a shorter Play check when the launcher has just
  checked for updates, add-on update fixes, a closing page that fits a phone, the **Stay signed in**
  switch inside the Battle.net login sheet, and Steam left out of the product.
- **Patch 0903 refitted** (the game is told about the screen the app is on): upstream moved the code
  it changes. Same behavior.
- Upstream no longer attaches an `.ipa` to its releases and its `check_layers.sh` now refuses any
  workflow that does. This fork's `duo-ipa` and `xtool-duo` workflows still do, so that check fails
  here.
- The first build of this merge did not start the game on the iPhone Duo (iOS 27.3); see patch 0907
  below.

### Fixed

- **The game starts again with Built-in JIT (patch 0907).** Upstream's new Tolkara holds the largest
  free memory ranges below 64 GiB from launch. The JIT helper needs that space, so every request was
  refused and the app closed with "The game did not start". The ranges are now released right before
  the helper is asked. Confirmed on the iPhone Duo (iOS 27.3, 2026-12-26). The same symptom is
  reported upstream as [#187](https://github.com/jklock/wolkaraforever/issues/187).
- **xtool-duo is now xtool 1.26.0** plus the same memory-limit patch. The older one stopped signing:
  the server it asked for Apple's sign-in headers ("anisette" data) answered that it had to be set up
  again, which xtool showed as `keyNotFound ... X-Apple-I-MD-M`. xtool 1.26.0 uses SideStore's
  server, and `XTL_OMNISETTE_URL` names another one. **Download xtool-duo again** if you see that
  error.

## 2026-12-13

### Upstream sync

- **2 upstream commits merged** (to `17921bb`, 2026-12-06): separate sensitivity sliders for the
  movement and camera sticks in the touch controller settings (default 100%, the same response as
  before), and a fix to upstream's hosted test run. No fork patch changed. Not yet tried on the
  device.

## 2026-12-04

### Upstream sync

- **13 upstream commits merged** (to `b171432`, 2026-12-02): keeping the game alive through short
  screen locks, China region and Simplified Chinese, a bundled add-ons catalog, direct-touch
  fixes, opt-in host lifetime diagnostics, and upstream's own **Stay signed in** for the
  experimental Battle.net login (opt-in; Face ID or the passcode on each Play).
- **Patch 0901 removed:** upstream adopted the same fix (direct touch follows the interface mode,
  so it works with "iOS on Duo").
- **Kept:** the fork's reader for large add-on manifests. Upstream fixed one of the two places
  that read them; the fork's covers both.
- The fork's one-time cleanup of the session its own 2026-11-25 Stay signed in kept is removed:
  the first synced build crashed the launcher at every start on the Duo, and that cleanup (a
  WebKit call made at launch) was the main suspect. The crash handler now also logs a backtrace,
  and the executable's load address at start, so a crash names its place. *Seen on the Duo
  (2026-12-05, from its log): without that cleanup, the launcher started ten times with no crash.*

### Changed

- **Nothing builds by itself any more.** GitHub disabled this fork's workflows to cut wasted
  compute. They are back on, but only what the fork needs: the Duo IPA build runs when started
  by hand (a release is published on purpose, not on every push), and the xtool-duo AppImage
  still builds when its patch changes. Upstream's own checks and manual builds, and the weekly
  upstream sync, are switched off on GitHub; the sync runs from `duo/sync_upstream.sh`.

## 2026-11-29

### Added

- **A guide for JIT away from Wi-Fi.** On mobile data alone, JIT can't be prepared. The launcher
  now shows a message that can't be closed and tells you the next step: connect LocalDevVPN, turn
  on Airplane Mode, wait while JIT prepares (it retries by itself), then turn Airplane Mode off.
  It closes by itself when you're done, or when you join Wi-Fi. A failed update check runs again
  when the connection returns, and JIT is retried as soon as Wi-Fi is joined. *Confirmed on the Duo
  (2026-11-30, from its log): the whole sequence, twice, through to the game running on mobile data.*

### Changed

- **iOS Game Mode stays on, after a test without it.** Game Mode raises the memory limit to 8 GiB
  only while the game is on screen, so switching away while the game uses more than 6 GiB can end
  it. A build without Game Mode was tried to see if that helped: the limit was then 6 GiB on
  screen too, and the game was ended three times within about 25 seconds of entering the world.
  Game Mode is back. *Seen on the Duo, from its logs.*

### Removed

- **The landscape lock when unfolded** (patch 0904, added 2026-11-26), at the owner's request.
  The app is back to upstream's orientation behaviour on the Duo's inner screen.

## 2026-11-26

### Added

- **Unfolded, the game stays in landscape** (patch 0904). On the Duo's inner screen iOS treated
  the app as resizable and turned it to portrait, despite the iPhone's landscape-only setting
  (from iOS 27 that setting is a preference). On a phone screen at least 600 points on its
  shorter side, which is only the Duo's inner screen, the game now asks for landscape and then
  asks iOS to hold it while the game is visible. The cover screen keeps turning as before. iOS
  does not promise to honour the request. *Not yet tested on the Duo.*

- **Reset WoW Settings on This Device** (first named Reset All WoW Settings). A UI Manager button
  beside the graphics reset. It empties the
  game's `Config.wtf` except region, language, account name, the Battle.net agent's id, Gamepad
  UI and the cache bookkeeping, after the usual backup, so the settings in that file (graphics,
  sound, interface scale, gamepad) return to the game's own defaults and its hardware detection
  runs again. Settings the game keeps per account or character (most camera, nameplate,
  action-bar and chat options) live elsewhere and are not reset. Key bindings, macros, add-ons and
  their settings are kept. Tested on the Duo: the game came back at graphics level 4 with
  Render Scale 50%, its own choice for the unfolded screen (raise Render Scale again to taste).
- **Jump instead of camera stick.** A switch in the in-game touch controls, under **Sticks and
  jump only**, shown only while that is on. With it on, the camera stick is not drawn, a round
  Jump button the size of the stick itself sits where it was, and touches there go to the game,
  where dragging turns the camera. Off by default. *Confirmed in play on the Duo.*
- **Reset Positions in the layout editor.** Beside **Done editing**: every control of the
  arrangement being edited (Full or Simple) goes back to its default place, after a one-item
  confirmation menu. Sizes, switches and ability zones stay. *Confirmed on the Duo.*
- The fork's build also runs the `Config.wtf` rules tests.

### Fixed

- **Questie installed without its database.** The Add-On Manager skipped any add-on manifest
  (`.toc`) larger than 256 KiB, so a folder whose manifests are all large did not count as an
  add-on. QuestieDB keeps its database in its manifests (12 to 55 MB each), so importing
  Questie's archive installed Questie and QuestieTrace, left QuestieDB out without a word, and
  Questie then reported "QuestieDB not installed". The manager now reads the first 256 KiB of a
  manifest instead of skipping it. Not Duo-specific: upstream has the same code, and the fix is
  on branch `fix/addon-large-toc`, based on upstream's `main`. *Fixture-tested; not yet tested on
  the Duo.* If Questie is already installed, remove it in the Add-On Manager and import the
  archive again.
- **Closing page off-centre.** The "World of Warcraft Forever has closed" countdown page had no
  horizontal centring, so on the Duo's wide unfolded screen it sat to the right. It is now
  centred. (Upstream's page; a candidate to send upstream.)
- **The game measured the cover screen while starting on the inner one.** Before its first
  window, the game was told about iOS's "main screen", which on the Duo is the cover screen
  (466 x 678 points), so its log read "Monitor 0 ... Size(678x466)" and its hardware detection
  used that size while it played on the 951 x 669 point inner screen. It is now told about the
  screen the app is on (patch 0903, a candidate for upstream). The window itself was always
  resized correctly a moment later. Confirmed on the Duo: unfolded, the game now logs
  "Monitor 0 ... Size(951x669) ... Refresh Rate(120Hz)". Since then it also picks the window
  scene the player is using when there are several, the same one the game's window then goes
  on, and answers a question from another thread with the main thread's last answer instead of
  the main screen.
- **Reset All promised more than it does.** It resets the game's `Config.wtf` only. WoW: Forever
  keeps over half its settings (946 of 1,795, including 289 of 295 camera settings) per account
  or character in other files, synced with Blizzard, and those were never reset. The button is
  now **Reset WoW Settings on This Device** and its confirmation, in all three languages, says
  which settings it resets and which it does not.
- **Jump instead of camera stick's label** is now just its name. It had promised that dragging
  turns the camera before that was tested; it has since been confirmed in play.
- **Duo Quality after folding or unfolding.** The game's scale is fixed for a session, and
  Quality used the scale of whichever screen the launcher was on, so a session started folded
  drew 3x on the 2.8x inner screen after unfolding, about 14% more pixels than the panel. Quality
  is now the inner screen's scale wherever a session starts (remembered once the launcher has
  been shown unfolded); on the cover screen that is 2.81, a little under its native 3.
- **The graphics-only reset's list (upstream's).** 26 of its 49 setting names do not exist in
  WoW: Forever. They are replaced by the names the client uses, and the list now includes what
  it missed: the frame-rate caps, Target FPS, the raid and battleground graphics set, lighting,
  global illumination and PBR liquid detail. It still leaves `hwDetect`, as before, so it still
  does not re-run hardware detection. The unused performance preset's two frame-cap names are
  corrected the same way.
- **Battery Saver comments (upstream's)** said it reads the device's thermal state. It reads
  the charger and Low Power Mode only, as its rule says; the comments now agree.

### Notes

- The graphics-only reset leaves the game's `hwDetect` marker in place. On the Duo the game then
  came back at Graphics Quality 7, not the 4 its detection reports. The graphics reset is
  unchanged.

## 2026-11-25

### Added

- **Built-in JIT.** The External JIT app carries a helper extension that embeds StikJIT 2.0.1
  (MPL-2.0, unmodified; its licence and source location ship inside the helper). The app turns on
  JIT for itself through LocalDevVPN, with no StikDebug, SideStore or AltStore. *Tested on the Duo.*
- **JIT when the app opens.** JIT is prepared a few seconds after the app comes to the front, so
  Play starts the game at once, and JIT can be prepared in Airplane Mode before playing on mobile
  data. *JIT on opening is tested on the Duo; the full mobile-data sequence isn't yet.*
- **Linux signing with a free Apple ID.** `duo/install.sh` signs and installs with xtool-duo,
  which is xtool plus a patch that keeps the increased memory limit on free accounts. It prints
  the date the signature ends. *Tested from Fedora 44.*
- **One-step pairing.** `duo/push_pairing.sh` creates the Remote Pairing record over USB (no
  prompt) and copies it into the app. *Tested.*
- **iOS Game Mode.** The app declares Game Mode; with it, iOS raises the memory limit from 6 GiB
  to 8 GiB while the game is on screen. *Measured on the Duo.*
- **Quality render profile on the iPhone Duo.** The game gets the screen's native scale (2.81,
  2670 × 1878), so the interface is drawn pixel for pixel; the game's Render Scale lowers the 3D
  world. *Tested on the Duo.*
- **Releases.** Each green build is published as an unsigned `.ipa`, and xtool-duo as a Linux
  AppImage, with checksums and licences.
- **Upstream sync.** A weekly job merges upstream when it can; `duo/sync_upstream.sh` does it
  by hand.
- **Documentation.** [Install WolkaraForever without a Mac](../docs/INSTALL-WITHOUT-A-MAC.md),
  [llms.txt](../llms.txt), and this file.
- **Stay signed in (experimental Battle.net login).** An opt-in in the login sheet keeps
  Battle.net's web session on the device between app launches, so the sign-in page needs no
  typing after a restart. Off by default, as upstream keeps the session in memory only. *Not yet
  tested on a device.*

### Fixed

- **Direct touch with "iOS on Duo".** Upstream enabled direct touch only for the plain "iOS"
  interface mode; it now follows the interface mode, Duo included (patch 0901).

### Changed

- The fork's own patches are numbered `09xx` (0901, 0902, and 0903-0904 from 2026-11-26; 0904 was removed on 2026-11-29), apart from
  upstream's sequence.

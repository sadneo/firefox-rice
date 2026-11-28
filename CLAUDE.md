# firefox-rice

LibreWolf `userChrome.css` rice. The user describes what they want; Claude implements and verifies it visually.

Target: LibreWolf 160 with the **Nova** redesign (`browser.nova.enabled`, default on), the revamped sidebar (`sidebar.revamp=true`, launcher hidden) hosting **Sidebery**, tab strip hidden, **Flexoki Light** theme.

## Layout

- `chrome/userChrome.css` — entry point: only `@import`s of feature files.
- `chrome/<area>_<change>.css` — one file per feature, e.g. `navbar_hide-disabled-back-forward.css`, `urlbar_hide-page-actions-until-hover.css`, `findbar_icon-checkboxes.css`.
- `reference/goal.png` — the look we're working toward (old rice, Nova off, 1920×1080). Gitignored (contains personal info); local only.
- `reference/baseline-nova.png`, `reference/baseline-classic.png` — stock test profile, no userChrome, Nova on / off.
- `scripts/shoot.sh` — screenshot harness.
- `test/user.js` — prefs for the test profile (mirrors the real profile: toolbar layout, sidebar, theme).
- `test/extensions.txt` — extensions sideloaded into the test profile, pinned to the real profile's versions.
- `scripts/import-sidebery.sh` — snapshots Sidebery data (settings, panels, styles, tab tree) and the browser session from the real profile into `test/.cache/sidebery/`. `shoot.sh` seeds Sidebery into the template under the same extension UUID and restores the session lazily each run (only the selected tab loads), so all panels and the tab tree look like the real browser. Re-run to refresh.
- `test/page.html` — static first tab. `test/.cache/` and `screenshots/` are gitignored.
- `.claude/skills/good-css` — CSS skill (from skills.sh, `vojtaholik/good-css`).

## Workflow (every change)

1. Implement in `chrome/`. Follow `good-css` where it applies to browser chrome, plus the userChrome rules below.
2. Run `scripts/shoot.sh` (default output `screenshots/latest.png`; args `[out.png] [url ...]`).
   It copies a cached template profile (extensions installed, theme enabled), adds `chrome/`, opens LibreWolf on a temporary off-screen sway output, captures the whole window with grim, then quits and removes the output and profile. ~6s; first run after `test/` changes rebuilds the template (~+5s).
   Env: `RICE_SIZE=1920x1080`, `RICE_WAIT=5`, `RICE_NO_CHROME=1` (stock), `RICE_PREFS='user_pref("browser.nova.enabled", false);'` (one-off prefs), `RICE_KEEP=1` (keep profile), `RICE_REBUILD=1`, `RICE_NO_SESSION=1` (test tabs instead of the real session), `RICE_KEYS="ctrl+e ctrl+e"` (after the first capture, focus the window, press each combo with wtype and capture `<out>-N.png`; briefly takes keyboard focus), `RICE_KEY_WAIT=1.5`.
3. Read the screenshot, compare with the request / `reference/goal.png`, iterate. Report with the final screenshot.

## userChrome rules (beyond good-css)

- Verify every selector and `--variable` exists in the installed build before using it: run `scripts/check-selectors.sh` (unpacks `omni.ja` into `test/.cache/omni/` and checks every `#id`, `.class` and `--var` in `chrome/`; `--rice-*` must be defined in `chrome/`). Grep `test/.cache/omni/` to read Firefox's own rules. Firefox renames tokens often (e.g. `--toolbarbutton-outer-padding` → `--toolbarbutton-padding-outer` in 160).
- Overrides need `!important` — a user sheet only beats browser CSS that way. Use it consistently.
- Each feature file starts with a header comment: what it does and why, and `Tested: LibreWolf <version>`. Comments explain intent, never history.
- Custom properties are prefixed `--rice-` and live in `chrome/variables.css`. No repeated magic calcs.
- Prefer a pref or Customize Toolbar over CSS when one does the job (e.g. removing a button).
- No commented-out code; CSS comments don't nest.
- Sidebery's internals (tabs, panels) are an extension page: style them in Sidebery's own Styles editor, not userChrome. Keep those files in the repo under `sidebery/` if needed.

## Notes

- Never touch the user's real profile (`~/.librewolf`) except to read from it (prefs for mirroring, `scripts/import-sidebery.sh`). Never write to it.
- `scripts/install.sh [profile]` copies `chrome/` into the real profile (old one moved to `chrome~`, replacing any previous `chrome~`). The user runs it; Claude doesn't. Test it against a scratch dir containing a `prefs.js`.
- Screenshots taken with the real session show personal info (email addresses, tab titles). Never commit them; anything committed under `reference/` must be shot with `RICE_NO_SESSION=1`.
- Sidebery has "hide empty tabs panels" on; without the session (`RICE_NO_SESSION=1`) only the Main panel shows.
- Only the idle window is captured; hover states, menus and popups are not.
- Host sway is SwayFX with `default_dim_inactive`; the harness sets `dim_inactive 0` on the test window so colours are true.
- The harness sets `border none` on the test window and grows the output by swaybar's height, so the capture is exactly `RICE_SIZE`.

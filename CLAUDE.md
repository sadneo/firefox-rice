# firefox-rice

LibreWolf `userChrome.css` rice. The user describes what they want; Claude implements and verifies it visually.

Target: LibreWolf 160 with the **Nova** redesign (`browser.nova.enabled`, default on), the classic sidebar (`sidebar.revamp=false`) hosting **Sidebery**, tab strip hidden, **Flexoki Light** theme.

## Layout

- `chrome/userChrome.css` — entry point: only `@import`s of feature files.
- `chrome/<area>_<change>.css` — one file per feature, e.g. `navbar_hide-disabled-back-forward.css`, `urlbar_hide-page-actions-until-hover.css`, `findbar_icon-checkboxes.css`.
- `reference/goal.png` — the look we're working toward (old rice, Nova off, 1920×1080). Gitignored (contains personal info); local only.
- `reference/baseline-nova.png`, `reference/baseline-classic.png` — stock test profile, no userChrome, Nova on / off.
- `scripts/shoot.sh` — screenshot harness.
- `test/user.js` — prefs for the test profile (mirrors the real profile: toolbar layout, sidebar, theme).
- `test/extensions.txt` — extensions sideloaded into the test profile, pinned to the real profile's versions.
- `test/page.html` — static first tab. `test/.cache/` and `screenshots/` are gitignored.
- `.claude/skills/good-css` — CSS skill (from skills.sh, `vojtaholik/good-css`).

## Workflow (every change)

1. Implement in `chrome/`. Follow `good-css` where it applies to browser chrome, plus the userChrome rules below.
2. Run `scripts/shoot.sh` (default output `screenshots/latest.png`; args `[out.png] [url ...]`).
   It copies a cached template profile (extensions installed, theme enabled), adds `chrome/`, opens LibreWolf on a temporary off-screen sway output, captures the whole window with grim, then quits and removes the output and profile. ~6s; first run after `test/` changes rebuilds the template (~+5s).
   Env: `RICE_SIZE=1920x1080`, `RICE_WAIT=5`, `RICE_NO_CHROME=1` (stock), `RICE_PREFS='user_pref("browser.nova.enabled", false);'` (one-off prefs), `RICE_KEEP=1` (keep profile), `RICE_REBUILD=1`.
3. Read the screenshot, compare with the request / `reference/goal.png`, iterate. Report with the final screenshot.

## userChrome rules (beyond good-css)

- Verify every selector and `--variable` exists in the installed build before using it: grep the unpacked `omni.ja` files (`lib/librewolf/browser/omni.ja` and `lib/librewolf/omni.ja`). Firefox renames tokens often (e.g. `--toolbarbutton-outer-padding` → `--toolbarbutton-padding-outer` in 160).
- Overrides need `!important` — a user sheet only beats browser CSS that way. Use it consistently.
- Each feature file starts with a header comment: what it does and why, and `Tested: LibreWolf <version>`. Comments explain intent, never history.
- Custom properties are prefixed `--rice-` and live in `chrome/variables.css`. No repeated magic calcs.
- Prefer a pref or Customize Toolbar over CSS when one does the job (e.g. removing a button).
- No commented-out code; CSS comments don't nest.
- Sidebery's internals (tabs, panels) are an extension page: style them in Sidebery's own Styles editor, not userChrome. Keep those files in the repo under `sidebery/` if needed.

## Notes

- Never touch the user's real profile (`~/.librewolf`) except to read prefs for mirroring.
- Only the idle window is captured; hover states, menus and popups are not.
- Host sway is SwayFX with `default_dim_inactive`; the harness sets `dim_inactive 0` on the test window so colours are true.

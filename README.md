<img src="assets/icon.svg" width="64" height="64" alt="">

# firefox-rice

LibreWolf `userChrome.css` rice for the Nova redesign, with Sidebery in the
revamped sidebar and the Flexoki Light theme.

**What it's going for:** [docs/design.md](docs/design.md) covers the five
design decisions behind every file in `chrome/`.

## Reference

The rice in every state it changes: LibreWolf 160, test profile, no real
session. Regenerate with `scripts/reference.sh`; index in
[reference/v1/](reference/v1/README.md).

**Window at rest**

![window at rest](reference/v1/window.png)

**Nav bar**: at rest. No Back/Forward, extensions collapsed, soft URL bar fill.

![navbar](reference/v1/navbar.png)

**Back/Forward**: slide in once there is history.

![navbar-back-forward](reference/v1/navbar-back-forward.png)

**URL bar hovered**: stronger fill, page actions (star, reader view…) shown.

![urlbar-hover](reference/v1/urlbar-hover.png)

**URL bar focused**

![urlbar-focused](reference/v1/urlbar-focused.png)

**URL bar dropdown**: no "This time, search with" row.

![urlbar-dropdown](reference/v1/urlbar-dropdown.png)

**Right end of the nav bar hovered**: pinned extensions and the Extensions
button revealed, in grayscale.

![navbar-end-hover](reference/v1/navbar-end-hover.png)

**Extensions panel**: no border. Pinned extensions live in the nav bar, so it
lists none.

![extensions-panel](reference/v1/extensions-panel.png)

**Bookmark star panel**: the page actions stay shown while it is open.

![bookmark-panel](reference/v1/bookmark-panel.png)

**☰ menu**: borderless panel, ☰ button kept off the window edge.

![app-menu](reference/v1/app-menu.png)

**Context menu** (toolbar): no border.

![context-menu](reference/v1/context-menu.png)

**Find bar**: borderless field with the match count inside, icon toggles.

![findbar](reference/v1/findbar.png)

**Sidebar/page splitter hovered**: the revamp highlight on a single hairline.

![sidebar-splitter-hover](reference/v1/sidebar-splitter-hover.png)

**Bookmarks toolbar** (off in the real profile): rounded top corners, compact
buttons.

![bookmarks-toolbar](reference/v1/bookmarks-toolbar.png)

**Stock LibreWolf for comparison** (no userChrome): Nova on, then Nova off.

![stock, Nova on](reference/v0/baseline-nova.png)

![stock, Nova off](reference/v0/baseline-classic.png)

## Where I left off

- [ ] **Apply the latest settings.** `scripts/apply-settings.sh --dry-run`
  still lists changes the real profile doesn't have: `ui.key.contentAccess`,
  `permissions.default.shortcuts`, Ctrl+1–4 cleared, and the newer Sidebery
  shortcuts (Alt+1/3/4, Alt+N/O, Alt+G, Alt+Space). Quit LibreWolf, then run
  `scripts/apply-settings.sh`.
- [ ] **Sidebery: group pages go stale** (details below). Until it's fixed,
  press F5 on a group page that looks wrong. To fix it: patch Sidebery and/or
  send the fix upstream.
- [ ] **Sidebery: outdent only works on the last tab in a branch**
  ([#1199](https://github.com/mbnuqw/sidebery/issues/1199), open upstream
  since 2023). Workaround: drag the tab. To fix it: patch Sidebery and/or
  comment a repro on the issue.
- [ ] **Maybe: keep Sidebery's own settings in the repo.** They live only in
  the profile today (see "Sidebery's settings" below).

### Sidebery: group pages show a stale tree, or drop tabs

A group tab's page (`sidebery/group.html`) can disagree with the sidebar: tabs
sit at the wrong depth, and sometimes vanish from the page.

- **Cause** (Sidebery 5.6.1): the page builds its list when it loads. After
  that, the sidebar only sends it updates when a moved tab's *direct* parent
  is the group. Indenting, outdenting or moving a tab deeper in the branch
  never reaches an open group page.
- **Vanishing tabs** are probably the same thing: the page stops listing at
  the first tab whose (stale) depth puts it outside the group. Not yet
  reproduced on its own.
- **Repro:** open a group page whose branch is at least 3 levels deep, switch
  to a grandchild tab, outdent it, switch back: the page shows the old depth.
  Unloaded group tabs are fine; they rebuild when opened.
- **Fix idea:** after any move, refresh the nearest group above both the
  tab's old and new positions.

### Running a patched Sidebery (if I go that way)

Build from upstream's `v5` branch with the patch, keeping Sidebery's add-on ID
so settings and the tab tree carry over. It's unsigned, so it needs
`xpinstall.signatures.required=false`. Sidebery also ships signed **nightly**
builds that auto-update (link in its README); once a fix is merged upstream,
switching to nightly gets it within weeks without patching. Stable releases
come every 3–4 months. Small PRs there usually merge within days, often with
no review comments.

## The three places settings live

| What | Real profile (`~/.librewolf/…`) | Repo | Test profile (screenshots) |
|---|---|---|---|
| CSS | `chrome/` | `chrome/` | copied in on every `shoot.sh` run |
| about:config prefs, about:keyboard keys, extension shortcuts | `prefs.js`, `customKeys.json`, `extension-settings.json` | `config/settings.json` | `RICE_SETTINGS=1 scripts/shoot.sh` |
| Look-only prefs (toolbar layout, sidebar, theme) | `prefs.js` | `test/user.js` | built into the template profile |
| Extensions | installed add-ons | `test/extensions.txt` (versions pinned) | sideloaded into the template |
| Sidebery settings, panels, styles, tab tree, session | Sidebery storage, session | not in the repo | `test/.cache/sidebery/` (local, gitignored) |

### Repo → real profile

```sh
scripts/install.sh                  # copy chrome/ in (old one kept as chrome~); restart LibreWolf
scripts/apply-settings.sh --dry-run # list what would change
scripts/apply-settings.sh           # apply config/settings.json; quit LibreWolf first
```

- `install.sh` replaces the profile's `chrome/` wholesale. Undo by hand:
  move `chrome~` back. It also prints the manual toolbar steps (Customize
  Toolbar), since the toolbar layout isn't applied by any script.
- `apply-settings.sh` writes once, as if you'd changed each setting by hand,
  and backs up each changed file to `<file>~`. It only touches entries listed
  in `settings.json`. It refuses to run while LibreWolf is open.

### Real profile → repo

Nothing syncs back on its own. After changing something in the browser:

- **A pref, key or shortcut you want to keep:** add it to
  `config/settings.json` with a `why`. Otherwise the next `apply-settings.sh`
  puts the old value back. `--dry-run` shows differences: `extra` lines are
  shortcuts set in the browser that the file doesn't list yet. New
  about:config prefs don't show up that way; add them yourself.
- **Toolbar, sidebar or theme changes:** mirror them in `test/user.js` so the
  screenshots match.
- **Extension updates:** bump the URLs in `test/extensions.txt`.
- **Sidebery settings, styles or tabs:** run `scripts/import-sidebery.sh` to
  refresh the test profile's copy (read-only on the real profile).

### Sidebery's settings

Its options (e.g. "Select the active tab first"), panels and styles live in
Sidebery's own storage, not in `settings.json`. Only its keyboard shortcuts
are in the repo. Back the rest up with Sidebery's Settings → Help → "Export addon
data". Committing that export under `sidebery/` is the open task above. It
contains panel names, so check it before committing.

## Screenshots and checks

- `scripts/shoot.sh [out.png] [url …]`: opens LibreWolf off-screen with a
  throwaway copy of the setup and saves a screenshot (`screenshots/latest.png`).
  Options are environment variables, listed at the top of the script (e.g.
  `RICE_NO_SESSION=1` for test tabs instead of your real ones).
- `scripts/check-selectors.sh`: checks that every selector and variable in
  `chrome/` still exists in the installed LibreWolf.
- `scripts/reference.sh reference/vN`: screenshots of the rice in every state
  it changes (hovers, focused URL bar, dropdown, menus, panels, find bar), each
  cropped, with a `README.md` index. No real tabs, so safe to commit.
- `reference/v1/` is the current look ([index](reference/v1/README.md)).
  `reference/v0/` is from before the Nova port: the old rice (`goal.png`, local
  only) and stock LibreWolf with Nova on and off.
- Screenshots taken with the real session show personal info. Don't commit
  them; anything committed under `reference/` is shot with `RICE_NO_SESSION=1`.

## After an update

- **LibreWolf:** run `scripts/check-selectors.sh` (and `uvx fxcss audit` as a
  second opinion), run `scripts/reference.sh reference/vN` (the next
  number), compare it with the previous set, and bump the
  `Tested: LibreWolf <version>` header in each file you re-verify
  (`chrome/*.css`, `settings.json`).
- **Sidebery:** bump `test/extensions.txt`. If `apply-settings.sh` stops
  matching a shortcut, the command was renamed: check Sidebery's
  `manifest.json`. Check whether the two Sidebery issues above are fixed.

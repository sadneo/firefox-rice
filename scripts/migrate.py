"""Bring the profile files Nix can't own in line with config/settings.json.

These are the about:keyboard overrides (customKeys.json), extension shortcuts
(extension-settings.json) and the active theme. LibreWolf rewrites them on
exit, so changes are only made while it isn't running on the profile.
"""

import argparse
import copy
import fcntl
import json
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile

THEME_PREF = "extensions.activeThemeID"


def read_json(path, default):
    try:
        data = json.loads(path.read_text())
    except FileNotFoundError:
        return default
    if not isinstance(data, dict):
        raise ValueError(f"expected an object in {path}")
    return data


def dump_json(data):
    return json.dumps(data, indent=2, ensure_ascii=False) + "\n"


def with_keys(settings, current):
    return current | {
        key: {name: value for name, value in entry.items() if name != "why"}
        for key, entry in settings["keys"].items()
    }


def with_shortcuts(extension, addon, current):
    """LibreWolf stores only overrides of the manifest, newest install first."""
    updated = copy.deepcopy(current)
    commands = updated.setdefault("commands", {})
    for command, shortcut in extension["keys"].items():
        records = commands.setdefault(command, {"precedenceList": []})["precedenceList"]
        record = next((item for item in records if item["id"] == addon["id"]), None)
        if record is None:
            record = {
                "id": addon["id"],
                "installDate": addon["installDate"],
                "value": {},
                "enabled": True,
            }
            records.append(record)
            records.sort(key=lambda item: item["installDate"], reverse=True)
        record["enabled"] = True
        record["value"]["shortcut"] = shortcut
    return updated


def with_theme(theme_id, current):
    updated = copy.deepcopy(current)
    for addon in updated["addons"]:
        if addon.get("type") == "theme":
            addon["active"] = addon["id"] == theme_id
            addon["userDisabled"] = not addon["active"]
    return updated


def with_pref(name, value, prefs_js):
    line = f"user_pref({json.dumps(name)}, {json.dumps(value)});"
    pattern = re.compile(rf"^user_pref\({re.escape(json.dumps(name))}, .*\);$", re.M)
    if pattern.search(prefs_js):
        return pattern.sub(lambda _: line, prefs_js)
    return prefs_js.rstrip("\n") + f"\n{line}\n"


def plan(settings, profile):
    """Return ({path: new text, or None to delete}, [what drifted], [blockers])."""
    changes, drift, blockers = {}, [], []

    path = profile / "customKeys.json"
    old = read_json(path, {})
    new = with_keys(settings, old)
    if new != old:
        changes[path] = dump_json(new)
        drift += [f"key {key}" for key in new if new[key] != old.get(key)]

    database = profile / "extensions.json"
    old_db = read_json(database, {"addons": []})
    addons = {addon["id"]: addon for addon in old_db["addons"]}

    path = profile / "extension-settings.json"
    old = new = read_json(path, {"version": 3})
    for addon_id, extension in settings["shortcuts"].items():
        if not addons.get(addon_id, {}).get("active"):
            blockers.append(f"{extension['name']} is not installed and enabled")
            continue
        before = new
        new = with_shortcuts(extension, addons[addon_id], before)
        drift += [
            f"shortcut {extension['name']} {command} = {shortcut or '(cleared)'}"
            for command, shortcut in extension["keys"].items()
            if new["commands"][command] != before.get("commands", {}).get(command)
        ]
    if new != old:
        changes[path] = dump_json(new)

    theme = settings["prefs"]["look"][THEME_PREF]
    if theme["value"] not in addons:
        blockers.append(f"{theme['name']} is not installed")
    else:
        path = profile / "prefs.js"
        old_prefs = path.read_text()
        new_prefs = with_pref(THEME_PREF, theme["value"], old_prefs)
        # Other themes may differ in userDisabled only; what counts is which is active.
        active = [a["id"] for a in addons.values() if a.get("type") == "theme" and a.get("active")]
        if active != [theme["value"]] or new_prefs != old_prefs:
            drift.append(f"theme {theme['name']}")
            changes[path] = new_prefs
            changes[database] = dump_json(with_theme(theme["value"], old_db))
            # A cache of the database; LibreWolf rebuilds it when missing.
            cache = profile / "addonStartup.json.lz4"
            if cache.exists():
                changes[cache] = None
    return changes, drift, blockers


def write_changes(profile, changes):
    links = [str(path) for path in changes if path.is_symlink()]
    if links:
        raise ValueError(f"refusing to replace symlinks: {', '.join(links)}")
    backup = Path(tempfile.mkdtemp(prefix=".firefox-rice-backup-", dir=profile))
    for path in changes:
        if path.exists():
            shutil.copy2(path, backup / path.name)
    created = [path.name for path in changes if not path.exists()]
    (backup / "created.json").write_text(json.dumps(created) + "\n")
    # Write everything next to its target before replacing anything.
    staged = {}
    try:
        for path, text in changes.items():
            if text is None:
                continue
            temporary = backup / f"{path.name}.new"
            temporary.write_text(text)
            temporary.chmod(path.stat().st_mode & 0o777 if path.exists() else 0o600)
            staged[path] = temporary
        for path in changes:
            if path in staged:
                staged[path].replace(path)
            else:
                path.unlink()
    finally:
        for temporary in staged.values():
            temporary.unlink(missing_ok=True)
    print(f"backup: {backup}")


def try_lock(profile, create):
    """Take the lock LibreWolf holds on a profile in use.

    Returns the open file, None when there is nothing to lock, or raises
    BlockingIOError. The process name is no guide: NixOS wraps the binary.
    """
    flags, kind = (
        (os.O_RDWR | os.O_CREAT, fcntl.LOCK_EX) if create else (os.O_RDONLY, fcntl.LOCK_SH)
    )
    try:
        lock = os.fdopen(os.open(profile / ".parentlock", flags | os.O_NOFOLLOW, 0o600), "rb")
    except FileNotFoundError:
        return None
    try:
        fcntl.lockf(lock, kind | fcntl.LOCK_NB)
    except (BlockingIOError, PermissionError):
        lock.close()
        raise BlockingIOError("LibreWolf is running on this profile; quit it first") from None
    return lock


def migrate(settings, profile, dry_run):
    try:
        lock = try_lock(profile, create=not dry_run)
    except BlockingIOError as error:
        if not dry_run:
            raise
        print(f"note: {error} (files on disk may be out of date)")
        lock = None
    try:
        changes, drift, blockers = plan(settings, profile)
        for line in drift:
            print(f"{'would set' if dry_run else 'set'}: {line}")
        if blockers:
            print("nothing changed; fix in about:addons first: " + "; ".join(blockers))
            return 1
        if not changes:
            print("already up to date")
        elif dry_run:
            print("dry run: would change " + ", ".join(path.name for path in changes))
        else:
            write_changes(profile, changes)
            print("changed " + ", ".join(path.name for path in changes))
        return 0
    finally:
        if lock:
            lock.close()


def status(settings, profile, chrome):
    _, drift, blockers = plan(settings, profile)
    link = profile / "chrome"
    if link.resolve() != chrome.resolve():
        kind = "missing" if not link.exists() else "not this rice's chrome/"
        drift.append(f"chrome is {kind}")
    for line in drift + blockers:
        print(f"drift: {line}")
    if not drift and not blockers:
        print("up to date")
    return int(bool(drift or blockers))


def main():
    parser = argparse.ArgumentParser(prog="firefox-rice")
    parser.add_argument("--settings", required=True, type=Path, help=argparse.SUPPRESS)
    parser.add_argument("--chrome", required=True, type=Path, help=argparse.SUPPRESS)
    commands = parser.add_subparsers(dest="command", required=True)
    for name, about in (
        ("migrate", "apply shortcuts and the theme to a closed profile"),
        ("status", "report drift without changing anything; exits 1 if there is any"),
    ):
        command = commands.add_parser(name, help=about, description=about)
        command.add_argument("--profile", type=Path, help="path to an existing LibreWolf profile")
        if name == "migrate":
            command.add_argument("-n", "--dry-run", action="store_true")
    args = parser.parse_args()

    profile = args.profile
    if profile is None:
        name = os.environ.get("RICE_DEFAULT_PROFILE")
        if not name:
            parser.error("specify --profile or use the Home Manager package")
        profile = Path.home() / ".librewolf" / name
    if not (profile / "prefs.js").is_file():
        raise ValueError(f"not a LibreWolf profile (no prefs.js): {profile}")

    print(f"profile: {profile}")
    settings = json.loads(args.settings.read_text())
    if args.command == "status":
        return status(settings, profile, args.chrome)
    return migrate(settings, profile, args.dry_run)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, TypeError) as error:
        sys.exit(f"firefox-rice: {type(error).__name__}: {error}")

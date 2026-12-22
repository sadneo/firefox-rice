"""Compare rice CSS tokens with typed evidence in LibreWolf's omni archives."""

from pathlib import Path
import re
import subprocess
import sys
import tempfile

NAME = r"[A-Za-z_][\w-]*"
COMMENT = re.compile(r"/\*.*?\*/", re.S)
STRING = re.compile(r"""(["'])(?:\\.|(?!\1)[^\\])*\1""")
ATTRIBUTE = re.compile(r"""(?<![\w-])(id|class)\s*=\s*(["'])(.*?)\2""")
ID_LOOKUP = re.compile(r"""\bgetElementById\(\s*(["'])(.*?)\1""")
CLASS_UPDATE = re.compile(r"""\bclassList\.(?:add|remove|toggle|contains)\(\s*(["'])(.*?)\1""")


def css_tokens(css):
    css = STRING.sub('""', COMMENT.sub("", css))
    # Take the selector before each rule block, skipping declarations that
    # precede nested rules. Variable definitions are collected separately.
    selectors = re.findall(r"([^{};]+)\{", css)
    return {
        "id": set(re.findall(r"#(" + NAME + ")", "\n".join(selectors))),
        "class": set(re.findall(r"\.(" + NAME + ")", "\n".join(selectors))),
        "variable": set(re.findall(r"(--" + NAME + r")\s*:", css)),
    }


def browser_tokens(lib_dir):
    found = {kind: set() for kind in ("id", "class", "variable")}
    for path in (lib_dir / "omni.ja", lib_dir / "browser/omni.ja"):
        with tempfile.TemporaryDirectory() as directory:
            # Mozilla puts the ZIP directory first. Info-ZIP extracts everything
            # but exits 2; a file it did lose would show up as missing names.
            result = subprocess.run(
                ["unzip", "-q", str(path), "-d", directory], capture_output=True
            )
            if result.returncode not in (0, 1, 2):
                raise RuntimeError(result.stderr.decode(errors="replace"))
            for entry in Path(directory).rglob("*"):
                if entry.suffix not in {".css", ".xhtml", ".html", ".xul", ".js", ".mjs", ".inc"}:
                    continue
                source = entry.read_text(encoding="utf-8", errors="replace")
                if entry.suffix == ".css":
                    for kind, names in css_tokens(source).items():
                        found[kind].update(names)
                else:
                    for kind, _, value in ATTRIBUTE.findall(source):
                        found[kind].update(value.split())
                    found["id"].update(value for _, value in ID_LOOKUP.findall(source))
                    found["class"].update(value for _, value in CLASS_UPDATE.findall(source))
    return found


def main(lib_dir, chrome):
    css = "\n".join(path.read_text() for path in sorted(chrome.glob("*.css")))
    required = css_tokens(css)
    defined = required["variable"]
    required["variable"] = set(re.findall(r"var\(\s*(--" + NAME + ")", COMMENT.sub("", css)))
    found = browser_tokens(lib_dir)
    found["variable"].update(name for name in defined if name.startswith("--rice-"))
    misses = [
        f"missing {kind}: {name}"
        for kind, names in required.items()
        for name in sorted(names - found[kind])
    ]
    if misses:
        print("\n".join(misses), file=sys.stderr)
        return 1
    print("All rice selectors and variables have matching typed evidence.")
    return 0


if __name__ == "__main__":
    sys.exit(main(*map(Path, sys.argv[1:])))

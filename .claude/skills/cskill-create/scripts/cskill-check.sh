#!/usr/bin/env bash
set -euo pipefail

# cskill-check.sh: check the conventions scripts/check.sh does not enforce for
# one skill. Read-only, except that it runs each bundled script of the checked
# skill with --help. Run it before the repo gate, not instead of it.

usage() {
  cat <<'USAGE'
Usage: cskill-check.sh <name> [--local] [--approved FILE] [--final --verdict FILE]

Check one skill against this repo's unenforced conventions. Default target is
the plugin plugins/<name>/; --local checks .claude/skills/<name>/.

  --local          Check a repo tool under .claude/skills/<name>/.
  --approved FILE  The evals the user approved (evals.approved.json). Fails if
                   an approved eval was removed, or its prompt, expected_output
                   or an assertion changed. Prints the file's sha256.
  --final          Finish-stage checks: the upgrade memo docs/upgrades/<name>.md
                   (plugins only) and an accepting verdict.
  --verdict FILE   The judge's verdict.md of the last round. Required with
                   --final; its first line must be "VERDICT: ACCEPT".
  -h, --help

Exit codes: 0 all checks passed, 1 at least one failed, 2 bad arguments.
USAGE
}

for arg in "$@"; do
  case "$arg" in
    -h | --help)
      usage
      exit 0
      ;;
  esac
done

repo_root="$(git rev-parse --show-toplevel)"
# shellcheck source=scripts/lib/common.sh
source "$repo_root/scripts/lib/common.sh"

local_target=false
final=false
name=""
approved=""
verdict=""
while (($# > 0)); do
  case "$1" in
    --local) local_target=true ;;
    --final) final=true ;;
    --verdict)
      if (($# < 2)); then
        log_error "--verdict needs a file"
        exit 2
      fi
      verdict="$(realpath -- "$2")"
      shift
      ;;
    --approved)
      if (($# < 2)); then
        log_error "--approved needs a file"
        exit 2
      fi
      approved="$(realpath -- "$2")"
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    -*)
      log_error "unknown option: $1"
      usage
      exit 2
      ;;
    *)
      if [[ -n "$name" ]]; then
        log_error "only one skill name at a time"
        exit 2
      fi
      name="$1"
      ;;
  esac
  shift
done

if [[ -z "$name" ]]; then
  usage
  exit 2
fi

cd "$REPO_ROOT"
require_tool python3

status=0
python3 - "$name" "$local_target" "$final" "$approved" "$verdict" <<'PY' || status=$?
import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path

name, local_target, final = sys.argv[1], sys.argv[2] == "true", sys.argv[3] == "true"
approved_path, verdict_path = sys.argv[4], sys.argv[5]
EM_DASH = chr(0x2014)  # spelled as a code point so this file passes its own check
PLACEHOLDER = "TODO(cskill)"
TEXT_SUFFIXES = {".md", ".sh", ".json", ".yaml", ".yml", ".txt", ".py"}

failures = []
passed = 0


def fail(path, message):
    failures.append(f"{path}: {message}")


def ok():
    global passed
    passed += 1


def check(condition, path, message):
    if condition:
        ok()
    else:
        fail(path, message)
    return condition


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True)


def load_json(path):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        fail(path, f"cannot read as JSON: {exc}")
        return None


def frontmatter(text):
    """Flat key/value frontmatter with folded or literal block values. No YAML library."""
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        return None
    out, key = {}, None
    for line in lines[1:]:
        if line.strip() == "---":
            return {k: v.strip() for k, v in out.items()}
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_-]*):\s*(.*)$", line)
        if m:
            key, value = m.group(1), m.group(2).strip()
            out[key] = "" if re.fullmatch(r"[>|][+-]?", value) else value.strip("\"'")
        elif key is not None:
            out[key] = f"{out[key]} {line.strip()}"
    return None


if not re.fullmatch(r"[a-z][a-z0-9]*(-[a-z0-9]+)*", name) or len(name) > 64:
    print(f"error: '{name}' is not a kebab-case name of at most 64 characters", file=sys.stderr)
    sys.exit(2)

skill_dir = Path(".claude/skills") / name if local_target else Path("plugins") / name / "skills" / name
root_dir = skill_dir if local_target else Path("plugins") / name
skill_md = skill_dir / "SKILL.md"

if not root_dir.is_dir():
    print(f"error: {root_dir} does not exist", file=sys.stderr)
    sys.exit(1)

# SKILL.md: frontmatter, size, routing.
body = ""
if check(skill_md.is_file(), skill_md, "missing"):
    body = skill_md.read_text(encoding="utf-8")
    fm = frontmatter(body)
    if check(fm is not None, skill_md, "frontmatter must start on line 1 with --- and be closed by ---"):
        check(fm.get("name") == name, skill_md, f"frontmatter name is '{fm.get('name')}', expected '{name}'")
        description = fm.get("description", "")
        check(bool(description), skill_md, "frontmatter description is empty")
        check(
            len(description) <= 1024,
            skill_md,
            f"description is {len(description)} characters; the Agent Skills limit is 1024",
        )
        check(
            "<" not in description and ">" not in description,
            skill_md,
            "description contains < or >, which skill listings escape; use [brackets]",
        )
        if not local_target:
            extra = sorted(set(fm) - {"name", "description"})
            check(
                not extra,
                skill_md,
                f"plugin frontmatter here is only name and description, as in every plugin (found {', '.join(extra)}); "
                "a key outside the six Agent Skills fields also fails upload and packaging",
            )
    line_count = len(body.splitlines())
    check(line_count <= 500, skill_md, f"{line_count} lines; keep SKILL.md at 500 or fewer and move detail to references/")

for sub in ("references", "scripts"):
    for path in sorted((skill_dir / sub).glob("*")):
        if path.is_file():
            check(
                path.name in body,
                path,
                f"not named in SKILL.md; a {sub} file nobody is routed to is never read",
            )

if not local_target:
    # Claude Code expands these only when it loads the skill; other agents read them as text.
    for path in sorted(skill_dir.rglob("*.md")):
        if "evals" in path.relative_to(skill_dir).parts:
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        found = [token for token in ("${CLAUDE_SKILL_DIR}", "$ARGUMENTS") if token in text]
        check(not found, path, f"uses {', '.join(found)}, which only Claude Code expands")

# Bundled scripts: executable and self-describing.
for path in sorted((skill_dir / "scripts").glob("*.sh")):
    # The mode git records is what users receive; the working file can differ.
    recorded = git("ls-files", "-s", "--", str(path)).stdout.split(" ", 1)[0]
    executable = recorded == "100755" if recorded else os.access(path, os.X_OK)
    check(executable, path, "not executable (chmod +x, then git add)")
    try:
        result = subprocess.run(["bash", str(path), "--help"], capture_output=True, text=True, timeout=15)
        check(result.returncode == 0, path, f"'--help' exited {result.returncode}; every bundled script documents itself")
    except subprocess.TimeoutExpired:
        fail(path, "'--help' did not return within 15s")

# Evals: enough of them, and gradable.
evals_path = skill_dir / "evals" / "evals.json"
if check(evals_path.is_file(), evals_path, "missing"):
    data = load_json(evals_path)
    if data is not None:
        check(data.get("skill_name") == name, evals_path, f"skill_name is '{data.get('skill_name')}', expected '{name}'")
        evals = data.get("evals") if isinstance(data.get("evals"), list) else []
        check(len(evals) >= 3, evals_path, f"{len(evals)} eval(s); at least 3 are needed to tell a skill from luck")
        ids = [e.get("id") for e in evals if isinstance(e, dict)]
        check(len(ids) == len(set(map(str, ids))), evals_path, "duplicate eval ids")

        def gradable(assertion):
            # Both shapes in use here: a sentence, or {"name": ..., "description": ...}.
            if isinstance(assertion, dict):
                assertion = assertion.get("description")
            return isinstance(assertion, str) and bool(assertion.strip())

        def has_assertions(item):
            assertions = item.get("assertions")
            return isinstance(assertions, list) and len(assertions) >= 3 and all(gradable(a) for a in assertions)

        def label(items):
            return ", ".join(str(e.get("id", "?")) for e in items)

        objects = [e for e in evals if isinstance(e, dict)]
        check(len(objects) == len(evals), evals_path, "every eval must be an object")
        no_expected = [e for e in objects if not (isinstance(e.get("expected_output"), str) and e["expected_output"].strip())]
        check(not no_expected, evals_path, f"no expected_output in eval id(s) {label(no_expected)}")
        no_assertions = [e for e in objects if not has_assertions(e)]
        check(
            not no_assertions,
            evals_path,
            f"fewer than 3 gradable assertions in eval id(s) {label(no_assertions)}; without them a run cannot be graded",
        )

        def sentences(item):
            raw = item.get("assertions") if isinstance(item.get("assertions"), list) else []
            return [a.get("description", "") if isinstance(a, dict) else a for a in raw if isinstance(a, (str, dict))]

        # Teaching the test: an assertion copied into the skill passes the eval and helps nobody else.
        skill_text = "\n".join(
            p.read_text(encoding="utf-8", errors="replace")
            for p in skill_dir.rglob("*.md")
            if "evals" not in p.relative_to(skill_dir).parts
        )
        leaked = [e for e in objects if any(len(a) >= 40 and a in skill_text for a in sentences(e))]
        check(not leaked, skill_md, f"contains assertion text from eval id(s) {label(leaked)} verbatim; teach the rule, not the test")

        if approved_path:
            approved = load_json(approved_path) or {}
            digest = hashlib.sha256(Path(approved_path).read_bytes()).hexdigest()
            print(f"approved evals sha256: {digest}  (must equal evals_sha256 in log.md)")
            current = {str(e.get("id")): e for e in objects}
            for wanted in approved.get("evals", []):
                key = str(wanted.get("id"))
                have = current.get(key)
                if not check(have is not None, evals_path, f"approved eval id {key} was removed"):
                    continue
                check(have.get("prompt") == wanted.get("prompt"), evals_path, f"prompt of approved eval id {key} was changed")
                check(
                    have.get("expected_output") == wanted.get("expected_output"),
                    evals_path,
                    f"expected_output of approved eval id {key} was changed",
                )
                lost = [a for a in sentences(wanted) if a not in sentences(have)]
                check(
                    not lost,
                    evals_path,
                    f"eval id {key} lost {len(lost)} approved assertion(s); adding is fine, weakening needs the user",
                )

for stray in sorted(p for p in (skill_dir / "evals").rglob("*") if p.name in ("prompt.md", "case.yaml", "graders")):
    fail(stray, "skill-creator case-folder file; this repo keeps evals in evals/evals.json only")

# File hygiene inside the skill's own tree.
tracked = set(git("ls-files", "--", str(root_dir)).stdout.splitlines())
untracked = git("ls-files", "--others", "--exclude-standard", "--", str(root_dir)).stdout.splitlines()
check(
    not untracked,
    root_dir,
    f"{len(untracked)} file(s) not staged ({', '.join(untracked[:3])}); the repo checks only see tracked files, run git add",
)
if skill_md.is_file():
    check(str(skill_md) in tracked, skill_md, "not tracked; if git ignores it, the .gitignore allowlist line is missing")

base = next((ref for ref in ("main", "origin/main") if git("rev-parse", "--verify", "-q", ref).returncode == 0), None)


def is_new(path):
    return base is None or git("cat-file", "-e", f"{base}:{path}").returncode != 0


# Tracked plus unstaged files, so gitignored scratch (a *-workspace/) is never scanned.
for path in sorted(Path(p) for p in tracked | set(untracked)):
    if path.suffix not in TEXT_SUFFIXES or not path.is_file():
        continue
    text = path.read_text(encoding="utf-8", errors="replace")
    # Only the file types cskill-init.sh scaffolds: prose may name the marker.
    if path.suffix in {".json", ".yaml", ".yml"}:
        check(PLACEHOLDER not in text, path, f"still contains {PLACEHOLDER}")
    # Only files this branch adds: text that predates the rule is left alone.
    if is_new(str(path)):
        count = text.count(EM_DASH)
        check(count == 0, path, f"{count} em dash(es) in a new file; use a colon, comma or parentheses")

if local_target:
    ignore_lines = Path(".gitignore").read_text(encoding="utf-8").splitlines()
    check(
        f"!.claude/skills/{name}" in ignore_lines,
        ".gitignore",
        f"missing allowlist line '!.claude/skills/{name}'; .claude/skills/* is ignored",
    )
else:
    claude_manifest = root_dir / ".claude-plugin" / "plugin.json"
    codex_manifest = root_dir / ".codex-plugin" / "plugin.json"
    claude = load_json(claude_manifest) if check(claude_manifest.is_file(), claude_manifest, "missing") else None
    codex = load_json(codex_manifest) if check(codex_manifest.is_file(), codex_manifest, "missing; README requires both manifests") else None
    if codex is not None:
        check(codex.get("name") == name, codex_manifest, f"name is '{codex.get('name')}', expected '{name}'")
        check(codex.get("skills") == "./skills/", codex_manifest, "skills must be \"./skills/\"")
        check(isinstance(codex.get("interface"), dict), codex_manifest, "missing interface block")
    if claude is not None and codex is not None:
        check(
            bool(claude.get("version")) and claude.get("version") == codex.get("version"),
            codex_manifest,
            f"version '{codex.get('version')}' differs from the Claude manifest '{claude.get('version')}'",
        )

    codex_catalog = Path(".agents/plugins/marketplace.json")
    catalog = load_json(codex_catalog) if codex_catalog.is_file() else None
    entries = [p for p in (catalog or {}).get("plugins", []) if isinstance(p, dict) and p.get("name") == name]
    if check(len(entries) == 1, codex_catalog, f"expected exactly one entry named '{name}', found {len(entries)}"):
        source = entries[0].get("source")
        check(
            isinstance(source, dict) and source.get("path") == f"./plugins/{name}",
            codex_catalog,
            f"entry '{name}' must have source.path ./plugins/{name}",
        )

    claude_catalog = load_json(".claude-plugin/marketplace.json") or {}
    listed = [p for p in claude_catalog.get("plugins", []) if isinstance(p, dict) and p.get("name") == name]
    if check(len(listed) == 1, ".claude-plugin/marketplace.json", f"expected exactly one entry named '{name}', found {len(listed)}"):
        entry = listed[0]
        check(bool(str(entry.get("description", "")).strip()), ".claude-plugin/marketplace.json", f"entry '{name}' has no description")
        check(
            entry.get("category") in ("cloud-native", "developer-tools"),
            ".claude-plugin/marketplace.json",
            f"entry '{name}' category is '{entry.get('category')}'; the catalog uses cloud-native or developer-tools",
        )
        check(isinstance(entry.get("tags"), list) and bool(entry.get("tags")), ".claude-plugin/marketplace.json", f"entry '{name}' has no tags")

    openai_yaml = skill_dir / "agents" / "openai.yaml"
    if check(openai_yaml.is_file(), openai_yaml, "missing; every plugin ships it for Codex"):
        yaml_text = openai_yaml.read_text(encoding="utf-8")
        for key in ("display_name", "short_description", "default_prompt"):
            check(re.search(rf"^\s+{key}:\s*\S", yaml_text, re.M), openai_yaml, f"missing interface.{key}")
        check(f"${name}" in yaml_text, openai_yaml, f"default_prompt should invoke the skill as ${name}")

    readme = Path("README.md").read_text(encoding="utf-8")
    registrations = {
        "Plugins table row": rf"^\| `{re.escape(name)}` \|",
        "Method 4 single-skill line": rf"^npx skills add glapsfun/cnative-skills --skill {re.escape(name)} --agent codex",
        "install-all slash command": rf"^/plugin install {re.escape(name)}@cnative-skills$",
        "Codex install-all list": rf"^  --skill {re.escape(name)} \\$",
    }
    for label, pattern in registrations.items():
        check(re.search(pattern, readme, re.M), "README.md", f"missing {label} for '{name}'")

    if final:
        memo = Path("docs/upgrades") / f"{name}.md"
        if check(memo.is_file(), memo, "missing; scaffold it with cupgrade-memo-init.sh and fill it"):
            memo_text = memo.read_text(encoding="utf-8")
            check("TODO" not in memo_text, memo, "still contains TODO markers")
            check(
                not re.search(r"^verified_version:\s*unknown\s*$", memo_text, re.M),
                memo,
                "verified_version is unknown; a new skill knows which upstream version it was written against",
            )
            check(
                not re.search(r"^verified_proxy:\s*true\s*$", memo_text, re.M),
                memo,
                "verified_proxy is true; delete the line once verified_version is set from research",
            )
            if claude is not None:
                check(
                    re.search(rf"^plugin_version:\s*{re.escape(str(claude.get('version')))}\s*$", memo_text, re.M),
                    memo,
                    f"plugin_version does not match the manifest version {claude.get('version')}",
                )
            check(EM_DASH not in memo_text, memo, "em dash in a new memo; the scaffold's heading and skill map use them, replace with a colon")
            index = Path("docs/upgrades/README.md")
            check(
                index.is_file() and re.search(rf"\b{re.escape(name)}\b", index.read_text(encoding="utf-8")),
                index,
                f"index does not list '{name}'; run cupgrade-status.sh --offline --index",
            )

if final:
    # The author cannot accept the skill: only a judge's verdict file can.
    if check(bool(verdict_path), root_dir, "--final needs --verdict FILE, the judge's verdict.md of the last round"):
        try:
            lines = [line.strip() for line in Path(verdict_path).read_text(encoding="utf-8").splitlines() if line.strip()]
            first_line = lines[0] if lines else ""
        except OSError as exc:
            first_line = f"(unreadable: {exc})"
        check(first_line == "VERDICT: ACCEPT", verdict_path, f"first line is '{first_line}', not 'VERDICT: ACCEPT'")

for line in failures:
    print(f"FAIL  {line}")
print(f"{passed} check(s) passed, {len(failures)} failed for {root_dir}")
sys.exit(1 if failures else 0)
PY

if ((status == 2)); then
  exit 2
fi
if ((status != 0)); then
  log_error "cskill-check failed for '$name'"
  exit 1
fi
# CI=true turns a missing linter into a failure instead of a silent skip.
log_ok "cskill-check passed for '$name'. Next: CI=true scripts/check.sh --all"

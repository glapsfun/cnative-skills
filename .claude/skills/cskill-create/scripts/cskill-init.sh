#!/usr/bin/env bash
set -euo pipefail

# cskill-init.sh: scaffold the boilerplate a new skill needs in this repo.
# Run it only after the baseline runs have reported: until then nothing may
# exist under the target directory, or a baseline run can find it.
# Without --force it never overwrites a file. SKILL.md is deliberately not
# created: it is written against the baseline results.
# Shared files (catalogs, README, .gitignore) are printed, not edited, because
# a scripted rewrite would reformat lines other plugins own.

usage() {
  cat <<'USAGE'
Usage: cskill-init.sh <name> --evals FILE [--local] [--force]

Scaffold a new skill. Default target is a plugin under plugins/<name>/;
--local targets a repo tool under .claude/skills/<name>/.

  --evals FILE  The approved evals (evals.approved.json from the workspace).
                Copied verbatim to the skill's evals/evals.json.
  --local       Scaffold .claude/skills/<name>/ instead of a plugin.
  --force       Overwrite files this script creates (never shared files).
  -h, --help

Every placeholder is written as TODO(cskill); cskill-check.sh fails while any
remain. Registrations in shared files are printed for you to add by hand.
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

if ! command -v python3 >/dev/null 2>&1; then
  echo "error: python3 is required" >&2
  exit 1
fi

local_target=false
force=false
name=""
evals_file=""
while (($# > 0)); do
  case "$1" in
    --local) local_target=true ;;
    --force) force=true ;;
    --evals)
      if (($# < 2)); then
        echo "--evals needs a file" >&2
        exit 2
      fi
      evals_file="$2"
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    -*)
      echo "unknown option: $1" >&2
      usage
      exit 2
      ;;
    *)
      if [[ -n "$name" ]]; then
        echo "only one skill name at a time" >&2
        exit 2
      fi
      name="$1"
      ;;
  esac
  shift
done

if [[ -z "$name" || -z "$evals_file" ]]; then
  usage
  exit 2
fi
if [[ ! -f "$evals_file" ]]; then
  echo "error: evals file not found: $evals_file" >&2
  exit 1
fi
evals_file="$(realpath -- "$evals_file")"
cd "$(git rev-parse --show-toplevel)"
if [[ ! "$name" =~ ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ ]] || ((${#name} > 64)); then
  echo "error: '$name' is not a kebab-case name of at most 64 characters" >&2
  exit 2
fi

created=0
skipped=0

# write_new PATH: write stdin to PATH unless it exists (or --force).
write_new() {
  local path="$1"
  if [[ -e "$path" && "$force" != true ]]; then
    echo "skip   $path (exists)"
    skipped=$((skipped + 1))
    cat >/dev/null
    return 0
  fi
  mkdir -p "$(dirname "$path")"
  cat >"$path"
  echo "create $path"
  created=$((created + 1))
}

# The approved evals name the skill they belong to; a mismatch means the wrong file.
evals_skill="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("skill_name", ""))' "$evals_file")"
if [[ "$evals_skill" != "$name" ]]; then
  echo "error: $evals_file has skill_name '$evals_skill', expected '$name'" >&2
  exit 1
fi

if [[ "$local_target" == true ]]; then
  if [[ -d "plugins/$name" ]]; then
    echo "error: plugins/$name exists; a local skill must not share a plugin's name" >&2
    exit 1
  fi
  skill_dir=".claude/skills/$name"
  write_new "$skill_dir/evals/evals.json" <"$evals_file"

  cat <<EOF

Scaffolded $created file(s), skipped $skipped. Add by hand:

1. .gitignore, next to the other allowlisted skills (without it git ignores the skill):
   !.claude/skills/$name

Next: write $skill_dir/SKILL.md against the baseline results, then git add.
EOF
  exit 0
fi

if [[ -d ".claude/skills/$name" ]]; then
  echo "error: .claude/skills/$name exists; a plugin must not share a local skill's name" >&2
  exit 1
fi

plugin_dir="plugins/$name"
skill_dir="$plugin_dir/skills/$name"

write_new "$plugin_dir/.claude-plugin/plugin.json" <<EOF
{
  "\$schema": "https://json.schemastore.org/claude-code-plugin-manifest.json",
  "name": "$name",
  "displayName": "TODO(cskill)",
  "version": "1.0.0",
  "description": "TODO(cskill): one sentence, same text as the Codex manifest",
  "author": {
    "name": "vladtara",
    "email": "vlad@glaps.fun"
  },
  "homepage": "https://github.com/glapsfun/cnative-skills",
  "repository": "https://github.com/glapsfun/cnative-skills",
  "license": "MIT",
  "keywords": ["TODO(cskill)"]
}
EOF

write_new "$plugin_dir/.codex-plugin/plugin.json" <<EOF
{
  "name": "$name",
  "version": "1.0.0",
  "description": "TODO(cskill): one sentence, same text as the Claude manifest",
  "author": {
    "name": "vladtara",
    "email": "vlad@glaps.fun",
    "url": "https://github.com/glapsfun"
  },
  "homepage": "https://github.com/glapsfun/cnative-skills",
  "repository": "https://github.com/glapsfun/cnative-skills",
  "license": "MIT",
  "keywords": ["TODO(cskill)"],
  "skills": "./skills/",
  "interface": {
    "displayName": "TODO(cskill)",
    "shortDescription": "TODO(cskill)",
    "longDescription": "TODO(cskill)",
    "developerName": "vladtara",
    "category": "Developer Tools",
    "capabilities": ["Interactive", "Read", "Write"],
    "websiteURL": "https://github.com/glapsfun/cnative-skills",
    "privacyPolicyURL": "https://github.com/glapsfun/cnative-skills",
    "termsOfServiceURL": "https://github.com/glapsfun/cnative-skills",
    "defaultPrompt": ["TODO(cskill): three example requests"],
    "brandColor": "TODO(cskill)",
    "screenshots": []
  }
}
EOF

write_new "$skill_dir/agents/openai.yaml" <<EOF
interface:
  display_name: "TODO(cskill)"
  short_description: "TODO(cskill)"
  default_prompt: "Use \$$name to TODO(cskill)."
EOF

write_new "$skill_dir/evals/evals.json" <"$evals_file"
mkdir -p "$skill_dir/references"

cat <<EOF

Scaffolded $created file(s), skipped $skipped. Add by hand, matching the neighbouring entries:

1. .claude-plugin/marketplace.json, in "plugins":
   {
     "name": "$name",
     "source": "./plugins/$name",
     "description": "TODO",
     "category": "cloud-native",
     "tags": ["TODO"]
   }
   (category is "cloud-native" or "developer-tools")

2. .agents/plugins/marketplace.json, in "plugins":
   {
     "name": "$name",
     "source": { "source": "local", "path": "./plugins/$name" },
     "policy": { "installation": "AVAILABLE", "authentication": "ON_INSTALL" },
     "category": "Developer Tools"
   }
   (.agents/* is gitignored and this file is tracked: plain 'git add' works for the edit)

3. README.md, four places:
   Plugins table:      | \`$name\` | TODO description |
   Method 4 list:      npx skills add glapsfun/cnative-skills --skill $name --agent codex --global -y
   Install-all list:   /plugin install $name@cnative-skills
   Codex install-all:    --skill $name \\

Next: write $skill_dir/SKILL.md and at least one file under references/ against the
baseline results, fill every TODO(cskill), then git add.
EOF

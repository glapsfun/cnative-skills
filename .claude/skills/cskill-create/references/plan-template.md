# Skill plan template

The plan is what the user approves, so it has to be something they can read in five minutes.
It says what the skill covers and how it will be proven. It is not an implementation script.

- One file, `plan.md`, at most 150 lines, with table cells short enough to read. A plan the
  user has to skim is a gate nobody passed through.
- No code, no file contents, no step-by-step task list. Those belong to the build stage.
- Nothing is prototyped before approval, not even as a scratch script in the workspace.
- The evals are part of the plan. Their full text lives in `evals.approved.json` beside it;
  the plan shows them in a table. The file is named for what approval freezes: until the
  plan's Status says approved, it is a draft like the plan.

Copy the block below and fill every slot. Delete a slot only where it says so.

```markdown
# Skill plan: <name>

Status: draft
Topic: <the request in one line>
Target: plugin `plugins/<name>/` | local `.claude/skills/<name>/`
Branch: `cskill/<name>`

## Why
Two or three lines: who asks for this, and what an agent without the skill gets wrong
(from Likely blind spots in `research.md`).

## Scope
In: <the tasks the skill handles, as a short list>
Out: <what it leaves to a sibling plugin or to nobody, with the reason>

## Skill type and how it is tested
Reference | technique | pattern | discipline, and the matching kind of eval:
retrieval and application for a reference skill, a new scenario for a technique,
recognition and counter-examples for a pattern, pressure for a discipline rule.

## Description (draft)
The frontmatter description as it will ship.

## Files
| Path | Purpose | Content comes from |
| --- | --- | --- |
| `SKILL.md` | routing, operating rules, the facts needed on every task | research sections ... |
| `references/<file>.md` | ... | <source URL> |
| `scripts/<file>.sh` | read-only: ... | ... |

## Registrations
Keep the block for your target, written out in full, and delete the other. The user approves
this list, so nothing in it may be shorthand.

Plugin:
- `plugins/<name>/.claude-plugin/plugin.json` and `plugins/<name>/.codex-plugin/plugin.json`, both at 1.0.0
- `plugins/<name>/skills/<name>/agents/openai.yaml`
- an entry in `.claude-plugin/marketplace.json` and in `.agents/plugins/marketplace.json`
- `README.md`: the Plugins table row, the Method 4 `npx skills add` line, the
  `/plugin install <name>@cnative-skills` line, the Codex install-all `--skill` line
- the upgrade memo `docs/upgrades/<name>.md` and its row in the ledger index

Local:
- `.gitignore`: the allowlist line `!.claude/skills/<name>`
- Not a plugin: no manifests, no marketplace entries, no README lines, no upgrade memo

## Evals
Three to five. Each has at least three assertions that a grader can check from the answer.
| Name | What the user types (short) | Assertions |
| --- | --- | --- |

## Test plan
Testers on both sides work without network access, so the test shows what the skill adds
when an agent does not stop to research. A tester using the skill may still run a script
the skill bundles, even one that calls the network. Evals that cannot be done without
network access: <names, or none>.
1. All evals run without the skill first. Fewer than three failing assertions, or failures
   in only one eval, means the evals are too easy or the skill is not needed: the run stops
   and asks you.
2. The skill is written against what failed.
3. Round 1 runs every eval with the skill. Each run is graded by a separate agent, an
   auditor checks the facts, a judge accepts or returns a fix list. At most three rounds.
Cost: about <4 x evals + 3> agents for research, the baseline and round 1, <2 x evals + 2>
for each further round.

## Sources
Verified against <tool> <version> on <date>.
- <role>: <url>

## My calls
Decisions made without asking, one line each, so they can be overruled here.

## Open questions
Must be empty before approval.
```

## Status values

- `draft`: written and not approved. A run that was told to stop at the plan, or whose user
  is away without having approved in advance, ends here: say that the plan awaits approval
  and which answers were assumed.
- `approved <date>`: the user approved this text and `evals.approved.json`.
- `approved: assumed`: the request approved the plan in advance or said to carry the work
  through without waiting. Say so in the final report, with every assumed answer.

## Writing the evals

- A prompt is something a real user would type: specific, with the detail and the vagueness
  real requests have. Not "explain X".
- `expected_output` names the commands, flags, fields or values a correct answer contains.
  "Uses the right flags" cannot be graded.
- An assertion is one checkable statement about the result. Aim them at Likely blind spots:
  an assertion any agent passes from memory measures nothing.
- Use plain strings for assertions. Input files go in `evals/files/` and are named in
  `files`.

The same evals in `evals.approved.json`, in the repo's schema:

```json
{
  "skill_name": "<name>",
  "evals": [
    {
      "id": 1,
      "name": "<kebab-case-name>",
      "prompt": "<what the user types>",
      "expected_output": "<what a correct answer contains>",
      "files": [],
      "assertions": ["<one checkable statement>", "<another>", "<another>"]
    }
  ]
}
```

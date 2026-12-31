#!/bin/bash
set -euo pipefail

repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
sync_bin="$repo_dir/bin/sync-agent-skills"
manifest="$repo_dir/Skillsfile.json"

scratch=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-skills-test.XXXXXX")
cleanup() {
  rm -rf -- "$scratch"
}
trap cleanup EXIT HUP INT TERM

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

assert_eq() {
  local actual=$1
  local expected=$2
  local msg=$3
  if [ "$actual" != "$expected" ]; then
    fail "$msg (expected '$expected', got '$actual')"
  fi
}

assert_link() {
  local path=$1
  local expected=$2
  [ -L "$path" ] || fail "expected symlink: $path"
  local actual
  actual=$(readlink "$path")
  assert_eq "$actual" "$expected" "unexpected symlink target for $path"
  [ -e "$path" ] || fail "expected live symlink target for $path"
}

assert_exists() {
  [ -e "$1" ] || fail "expected path to exist: $1"
}

assert_not_exists() {
  [ ! -e "$1" ] && [ ! -L "$1" ] || fail "expected path to be absent: $1"
}

# Create mock npx in isolated bin dir
mock_bin="$scratch/mock-bin"
mkdir -p "$mock_bin"
cat >"$mock_bin/npx" <<'MOCK'
#!/bin/bash
set -euo pipefail

# Expected: npx --yes skills@1.7.0 add <repo> --global --agent cline claude-code --yes --skill <s1> [<s2> ...]
printf '%s\n' "$*" >> "$MOCK_NPX_LOG"

repo=""
in_skills=0
skills=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    add)
      repo=$2
      shift 2
      ;;
    --skill)
      in_skills=1
      shift
      ;;
    --*)
      in_skills=0
      shift
      ;;
    *)
      if [ "$in_skills" -eq 1 ]; then
        skills+=("$1")
      fi
      shift
      ;;
  esac
done

mkdir -p "$HOME/.agents/skills" "$HOME/.claude/skills"
for skill in "${skills[@]}"; do
  mkdir -p "$HOME/.agents/skills/$skill"
  printf '# %s from %s\n' "$skill" "$repo" > "$HOME/.agents/skills/$skill/SKILL.md"
  # Simulate npx skills creating an absolute symlink in ~/.claude/skills
  ln -sfn "$HOME/.agents/skills/$skill" "$HOME/.claude/skills/$skill"
done
MOCK
chmod +x "$mock_bin/npx"

# ---------------------------------------------------------------------------
# 1. Manifest profile purity checks
# ---------------------------------------------------------------------------
personal_leaks=$(jq -r '
  .sources[]
  | select(.profiles | index("personal"))
  | .repository
  | select(test("^(warmhub|warmhub-labs|warmautomation)/|^jschilli/formation$"; "i"))
' "$manifest")
[ -z "$personal_leaks" ] || fail "personal profile contains work repo(s): $personal_leaks"

personal_count=$(jq '[.sources[] | select(.profiles | index("personal"))] | length' "$manifest")
work_count=$(jq '[.sources[] | select(.profiles | index("work"))] | length' "$manifest")
total_count=$(jq '.sources | length' "$manifest")
[ "$personal_count" -gt 0 ] || fail "expected personal sources"
assert_eq "$work_count" "$total_count" "work profile should include all declared sources"
[ "$work_count" -gt "$personal_count" ] || fail "work profile should include work-only sources beyond personal"

# ---------------------------------------------------------------------------
# 2. Fail-closed profile resolution & argument validation
# ---------------------------------------------------------------------------
home_fail="$scratch/home-fail"
mkdir -p "$home_fail"

if HOME="$home_fail" PATH="$mock_bin:$PATH" "$sync_bin" >"$scratch/out" 2>"$scratch/err"; then
  fail "expected missing profile to fail closed"
fi
grep -Fq -- '--profile <personal|work>' "$scratch/err" || fail "missing --profile hint in error"
grep -Fq 'skill-profile' "$scratch/err" || fail "missing skill-profile hint in error"

if HOME="$home_fail" PATH="$mock_bin:$PATH" "$sync_bin" --profile staging >"$scratch/out" 2>"$scratch/err"; then
  fail "expected invalid --profile to fail"
fi
grep -Fq "invalid profile 'staging'" "$scratch/err" || fail "missing invalid profile diagnostic"

mkdir -p "$home_fail/.config/dotfiles"
printf 'invalid-value\n' > "$home_fail/.config/dotfiles/skill-profile"
if HOME="$home_fail" PATH="$mock_bin:$PATH" "$sync_bin" >"$scratch/out" 2>"$scratch/err"; then
  fail "expected invalid skill-profile file to fail"
fi

if HOME="$home_fail" PATH="$mock_bin:$PATH" "$sync_bin" --profile personal --dry-run --apply >"$scratch/out" 2>"$scratch/err"; then
  fail "expected conflicting --dry-run and --apply to fail"
fi

# Defense-in-depth: manifest tagging warmhub/* as personal must be refused
bad_manifest="$scratch/bad-skillsfile.json"
jq '.sources[0].profiles = ["personal", "work"]' "$manifest" > "$bad_manifest"
if HOME="$home_fail" AGENT_SKILLS_MANIFEST="$bad_manifest" PATH="$mock_bin:$PATH" "$sync_bin" --profile personal --dry-run >"$scratch/out" 2>"$scratch/err"; then
  fail "expected personal profile to refuse warmhub/warmautomation repo"
fi
grep -Fq 'refusing personal profile sync' "$scratch/err" || fail "missing anti-leakage diagnostic"

# ---------------------------------------------------------------------------
# 3. Profile file fallback & dry-run non-mutation
# ---------------------------------------------------------------------------
home_dry="$scratch/home-dry"
mkdir -p "$home_dry/.config/dotfiles" "$home_dry/.agents/skills/obsolete-skill" "$home_dry/.claude/skills" "$home_dry/.gemini/skills"
printf '\n# Machine profile\n  personal  \n' > "$home_dry/.config/dotfiles/skill-profile"
ln -s "../../.agents/skills/obsolete-skill" "$home_dry/.claude/skills/obsolete-skill"
ln -s "../../.agents/skills/obsolete-skill" "$home_dry/.gemini/skills/obsolete-skill"

dry_log="$scratch/dry-npx.log"
HOME="$home_dry" MOCK_NPX_LOG="$dry_log" PATH="$mock_bin:$PATH" \
  "$sync_bin" --prune >"$scratch/dry.out" 2>"$scratch/dry.err"

assert_not_exists "$dry_log"
assert_exists "$home_dry/.agents/skills/obsolete-skill"
assert_link "$home_dry/.claude/skills/obsolete-skill" "../../.agents/skills/obsolete-skill"
assert_link "$home_dry/.gemini/skills/obsolete-skill" "../../.agents/skills/obsolete-skill"
grep -Fq 'Would run: npx --yes skills@1.7.0 add jschilli/agent-skills' "$scratch/dry.out" || fail "expected personal repo in dry-run output"
if grep -Eq 'warmhub|warmautomation|jschilli/formation' "$scratch/dry.out"; then
  fail "personal dry-run leaked work repository"
fi
grep -Fq "Would prune: $home_dry/.agents/skills/obsolete-skill" "$scratch/dry.out" || fail "expected canonical prune preview"
grep -Fq "Would prune broken symlink: $home_dry/.claude/skills/obsolete-skill" "$scratch/dry.out" || fail "expected claude symlink prune preview"
grep -Fq "Would prune broken symlink: $home_dry/.gemini/skills/obsolete-skill" "$scratch/dry.out" || fail "expected gemini symlink prune preview"

# ---------------------------------------------------------------------------
# 4. Apply work -> verify all installed & projected -> switch to personal + --prune
#    Verify Orca-digest (directory layout) + protected paths + prune safety
# ---------------------------------------------------------------------------
home_main="$scratch/home-main"
external_target="$scratch/external-skill-target"
custom_claude_target="$scratch/custom-claude-skill"
mkdir -p \
  "$home_main/.agents/.orca-skill-digests" \
  "$home_main/.agents/skills/orca-dir-skill" \
  "$home_main/.agents/skills/orca-json-skill" \
  "$home_main/.agents/skills/orca-sha-skill" \
  "$home_main/.agents/skills/orca-manifest-skill" \
  "$home_main/.agents/skills/stale-manual" \
  "$home_main/.claude/skills/synced" \
  "$home_main/.gemini/config/skills/keep-config-skill" \
  "$home_main/.orca/bots/home-bot/skills/keep-bot-skill" \
  "$external_target" \
  "$custom_claude_target"

# Populate Orca digest directory in multiple entry styles
printf 'sha256:111\n' > "$home_main/.agents/.orca-skill-digests/orca-dir-skill"
printf '{"digest":"sha256:222"}\n' > "$home_main/.agents/.orca-skill-digests/orca-json-skill.json"
printf 'sha256:333\n' > "$home_main/.agents/.orca-skill-digests/orca-sha-skill.sha256"
printf '{"skills":["orca-manifest-skill"]}\n' > "$home_main/.agents/.orca-skill-digests/manifest.json"

# Populate Orca skills, protected files, unmanaged skills, and broken symlinks
for s in orca-dir-skill orca-json-skill orca-sha-skill orca-manifest-skill; do
  printf 'orca skill %s\n' "$s" > "$home_main/.agents/skills/$s/SKILL.md"
  ln -s "../../.agents/skills/$s" "$home_main/.claude/skills/$s"
  mkdir -p "$home_main/.gemini/skills"
  ln -s "../../.agents/skills/$s" "$home_main/.gemini/skills/$s"
done
printf 'keep hidden\n' > "$home_main/.agents/skills/.hidden-marker"
printf 'keep external\n' > "$external_target/SKILL.md"
ln -s "$external_target" "$home_main/.agents/skills/stale-link"
printf 'keep synced\n' > "$home_main/.claude/skills/synced/keep.txt"
ln -s "$custom_claude_target" "$home_main/.claude/skills/custom-external"
ln -s "../../.agents/skills/nonexistent-a" "$home_main/.claude/skills/already-broken"
ln -s "../../.agents/skills/nonexistent-b" "$home_main/.gemini/skills/already-broken"
printf 'keep gemini config\n' > "$home_main/.gemini/config/skills/keep-config-skill/SKILL.md"
printf 'keep bot skill\n' > "$home_main/.orca/bots/home-bot/skills/keep-bot-skill/SKILL.md"

# 4a. Apply work profile
work_log="$scratch/work-npx.log"
HOME="$home_main" MOCK_NPX_LOG="$work_log" PATH="$mock_bin:$PATH" \
  "$sync_bin" --profile work --apply >"$scratch/work.out" 2>"$scratch/work.err"

grep -Fq 'warmautomation/warmhub-claude-marketplace' "$work_log" || fail "work profile should install marketplace"
grep -Fq 'warmhub/agent-vent' "$work_log" || fail "work profile should install agent-vent"
grep -Fq 'jschilli/formation' "$work_log" || fail "work profile should install formation"
grep -Fq 'jschilli/agent-skills' "$work_log" || fail "work profile should install personal agent-skills"

# Verify relative symlink projections in both .claude/skills and .gemini/skills
for skill in essential tdd effect vent formation simplifier; do
  assert_exists "$home_main/.agents/skills/$skill/SKILL.md"
  assert_link "$home_main/.claude/skills/$skill" "../../.agents/skills/$skill"
  assert_link "$home_main/.gemini/skills/$skill" "../../.agents/skills/$skill"
done

# 4b. Switch to personal profile with --apply --prune
personal_log="$scratch/personal-npx.log"
HOME="$home_main" MOCK_NPX_LOG="$personal_log" PATH="$mock_bin:$PATH" \
  "$sync_bin" --profile personal --apply --prune >"$scratch/personal.out" 2>"$scratch/personal.err"

if grep -Eq 'warmhub|warmautomation|jschilli/formation' "$personal_log"; then
  fail "personal apply invoked work repository"
fi
grep -Fq 'jschilli/agent-skills' "$personal_log" || fail "personal apply missed jschilli/agent-skills"
grep -Fq 'mattpocock/skills' "$personal_log" || fail "personal apply missed mattpocock/skills"

# Personal skills remain installed and projected
for skill in essential tdd effect skill-creator oracle; do
  assert_exists "$home_main/.agents/skills/$skill/SKILL.md"
  assert_link "$home_main/.claude/skills/$skill" "../../.agents/skills/$skill"
  assert_link "$home_main/.gemini/skills/$skill" "../../.agents/skills/$skill"
done

# Work-only and unmanaged skills pruned from canonical + projection roots
for removed in vent formation simplifier lane warmhub-autoresearch stale-manual stale-link; do
  assert_not_exists "$home_main/.agents/skills/$removed"
  assert_not_exists "$home_main/.claude/skills/$removed"
  assert_not_exists "$home_main/.gemini/skills/$removed"
done

# External target of pruned symlink was NOT deleted
assert_exists "$external_target/SKILL.md"

# Already-broken symlinks cleaned
assert_not_exists "$home_main/.claude/skills/already-broken"
assert_not_exists "$home_main/.gemini/skills/already-broken"

# Orca-managed skills & digest files preserved
for s in orca-dir-skill orca-json-skill orca-sha-skill orca-manifest-skill; do
  assert_exists "$home_main/.agents/skills/$s/SKILL.md"
  assert_link "$home_main/.claude/skills/$s" "../../.agents/skills/$s"
  assert_link "$home_main/.gemini/skills/$s" "../../.agents/skills/$s"
done
assert_exists "$home_main/.agents/.orca-skill-digests/orca-dir-skill"
assert_exists "$home_main/.agents/.orca-skill-digests/orca-json-skill.json"
assert_exists "$home_main/.agents/.orca-skill-digests/orca-sha-skill.sha256"
assert_exists "$home_main/.agents/.orca-skill-digests/manifest.json"

# Protected paths completely untouched
assert_exists "$home_main/.agents/skills/.hidden-marker"
assert_exists "$home_main/.claude/skills/synced/keep.txt"
assert_link "$home_main/.claude/skills/custom-external" "$custom_claude_target"
assert_exists "$home_main/.gemini/config/skills/keep-config-skill/SKILL.md"
assert_exists "$home_main/.orca/bots/home-bot/skills/keep-bot-skill/SKILL.md"

# ---------------------------------------------------------------------------
# 5. Orca digest as a single JSON file (~/.agents/.orca-skill-digests)
# ---------------------------------------------------------------------------
home_file_digest="$scratch/home-file-digest"
mkdir -p "$home_file_digest/.agents/skills/orca-file-skill" "$home_file_digest/.agents/skills/unmanaged-skill"
printf '{"orca-file-skill":"sha256:abc"}\n' > "$home_file_digest/.agents/.orca-skill-digests"
printf 'orca file skill\n' > "$home_file_digest/.agents/skills/orca-file-skill/SKILL.md"
printf 'unmanaged\n' > "$home_file_digest/.agents/skills/unmanaged-skill/SKILL.md"

file_digest_log="$scratch/file-digest-npx.log"
HOME="$home_file_digest" MOCK_NPX_LOG="$file_digest_log" PATH="$mock_bin:$PATH" \
  "$sync_bin" --profile personal --apply --prune >"$scratch/fd.out" 2>"$scratch/fd.err"

assert_exists "$home_file_digest/.agents/skills/orca-file-skill/SKILL.md"
assert_exists "$home_file_digest/.agents/.orca-skill-digests"
assert_not_exists "$home_file_digest/.agents/skills/unmanaged-skill"

# ---------------------------------------------------------------------------
# 6. Personal AGENTS.md hygiene & periodic sync templates
# ---------------------------------------------------------------------------
personal_agents="$repo_dir/agents/AGENTS.personal.md"
assert_exists "$personal_agents"
if grep -Eiq 'warmhub|warm-dev|wh -P|agent-vents|wh-pr-reply|gmail\.com|@warmhub' "$personal_agents"; then
  fail "agents/AGENTS.personal.md contains forbidden work or PII reference"
fi

plist="$repo_dir/launchd/com.jschilli.sync-agent-skills.plist"
assert_exists "$plist"
if command -v plutil >/dev/null 2>&1; then
  plutil -lint "$plist" >/dev/null || fail "plutil -lint failed for $plist"
  plutil -convert json -o - "$plist" | jq -r '.ProgramArguments[2]' | bash -n \
    || fail "plist ProgramArguments[2] failed bash -n"
fi
# shellcheck disable=SC2016
grep -Fq 'git -C "$HOME/.dotfiles" pull --ff-only' "$plist" || fail "plist missing git pull --ff-only"
grep -Fq -- '--profile personal --apply --prune' "$plist" || fail "plist missing personal apply prune command"
grep -Fq '<key>RunAtLoad</key>' "$plist" || fail "plist missing RunAtLoad"

svc="$repo_dir/systemd/sync-agent-skills.service"
tmr="$repo_dir/systemd/sync-agent-skills.timer"
assert_exists "$svc"
assert_exists "$tmr"
# shellcheck disable=SC2016
grep -Fq 'git -C "$HOME/.dotfiles" pull --ff-only' "$svc" || fail "systemd service missing git pull --ff-only"
grep -Fq -- '--profile personal --apply --prune' "$svc" || fail "systemd service missing personal apply prune command"
grep -Fq 'OnCalendar=*-*-* 05:00:00' "$tmr" || fail "systemd timer missing daily 05:00 schedule"

# Verify personal AGENTS.md installs cleanly via ./install in isolated HOME
home_agents="$scratch/home-agents"
mkdir -p "$home_agents"
HOME="$home_agents" "$repo_dir/install" --profile linux --without-tools --agent-instructions "$personal_agents" >/dev/null
cmp -s "$personal_agents" "$home_agents/.agents/AGENTS.md" || fail "installed personal AGENTS.md mismatch"
for link in .claude/CLAUDE.md .codex/AGENTS.md .gemini/AGENTS.md; do
  assert_link "$home_agents/$link" "../.agents/AGENTS.md"
done

printf 'sync-agent-skills tests passed\n'

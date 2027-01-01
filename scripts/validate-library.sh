#!/usr/bin/env bash
# Validates that every agent in agents/ follows the library structure and
# governance rules defined in CONTRIBUTING.md. Run locally before opening a
# PR; CI runs it too.
#
# HARD RULES (fail the build):
#   1.  README present with all 7 required sections
#   2.  Agent Script source (.agent) present under aiAuthoringBundles/
#   3.  Agent listed in the root README index
#   4.  Only known SFDX type folders at the agent root
#   5.  No obvious secrets
#   6.  Naming: folder == bundle folder == <name>.agent == <name>.bundle-meta.xml
#   7.  Required Agent Script blocks present: system, config, variables,
#       language, and exactly one start_agent
#   8.  Blocks appear in canonical order:
#       system -> config -> variables -> language -> start_agent
#   9.  Descriptions present on: config block, every subagent/start_agent,
#       every variable, and every tool action (one with a `target:`)
#   10. Descriptions present on every custom field, flow, permission set,
#       and custom object metadata file
#   12. Neutral: no org-bound usernames, real email addresses, or generated
#       bot/planner metadata
#   11. Self-containment: every flow:// and apex:// action target resolves to
#       a file inside the agent folder
#
# WARNINGS (advisory, do not fail): custom fields (__c) referenced by the
#   agent's flows/Apex that are not packaged in the agent folder — these must
#   either be added to the package or declared under External Dependencies in
#   the README (a reviewer confirms which).
set -uo pipefail

cd "$(dirname "$0")/.."
ERRORS=0
WARNINGS=0

fail() { echo "  ✗ $1"; ERRORS=$((ERRORS + 1)); }
ok()   { echo "  ✓ $1"; }
warn() { echo "  ⚠ $1"; WARNINGS=$((WARNINGS + 1)); }

# Presence-of-description test that tolerates split tags: <description>,
# <description attr>, and <description\n  >...
has_xml_description() { grep -qE "<description([ >]|$)" "$1"; }

[ -d agents ] || { echo "✗ No agents/ directory found"; exit 1; }

for dir in agents/*/; do
  agent="$(basename "$dir")"
  echo "── $agent"

  # 0. Agent folder naming convention: PascalCase tokens joined by single
  #    underscores, no camelCase humps (a hump signals a missing underscore).
  #    OK: Verification_Agent, FAQ_Escalation_Agent, Customer_Service_Agent.
  #    Rejected: CustomerServiceAgent (should be Customer_Service_Agent).
  if printf '%s' "$agent" | grep -qE '[a-z][A-Z]'; then
    fail "folder '$agent' has a camelCase hump — separate words with underscores (e.g. Customer_Service_Agent)"
  elif ! printf '%s' "$agent" | grep -qE '^[A-Z][A-Za-z0-9]*(_[A-Z0-9][A-Za-z0-9]*)*$'; then
    fail "folder '$agent' must be PascalCase tokens separated by single underscores (e.g. Verification_Agent)"
  else
    ok "folder name follows naming convention"
  fi

  # 1. README present and follows the template
  if [ -f "$dir/README.md" ]; then
    ok "README.md exists"
    for section in "## Purpose" "## Examples" "## Components" "## External Dependencies" \
                   "## Deploy" "## Post-Deploy Configuration" "## Testing" "## Owner"; do
      if grep -q "^$section" "$dir/README.md"; then
        ok "README has '$section'"
      else
        fail "README missing required section '$section'"
      fi
    done
  else
    fail "README.md is missing"
  fi

  # 2. Agent Script source of truth present
  agentfile=""
  if compgen -G "$dir/aiAuthoringBundles/*/*.agent" > /dev/null; then
    ok "aiAuthoringBundles contains .agent source"
    agentfile="$(ls "$dir"aiAuthoringBundles/*/*.agent | head -1)"
  else
    fail "no .agent file under aiAuthoringBundles/ (Agent Script source is required)"
  fi

  # 3. Listed in the library index
  if grep -q "$agent" README.md; then
    ok "listed in root README agent index"
  else
    fail "not listed in the root README.md agent index"
  fi

  # 4. Only known SFDX type folders at the agent root
  for sub in "$dir"*/; do
    name="$(basename "$sub")"
    case "$name" in
      aiAuthoringBundles|bots|genAiPlannerBundles|genAiPlugins|genAiFunctions|\
      flows|classes|triggers|objects|permissionsets|genAiPromptTemplates|\
      customMetadata|staticresources|labels|lwc)
        ;;
      *)
        fail "unexpected folder '$name/' — not a standard agent package folder (see CONTRIBUTING.md)"
        ;;
    esac
  done

  # 5. Naive secret scan
  if grep -rniE "(password|client_secret|access_token|api[_-]?key)[\"' ]*[:=]" "$dir" \
       --include="*.xml" --include="*.agent" --include="*.json" -l 2>/dev/null | grep -q .; then
    fail "possible secret detected — review flagged files"
  else
    ok "no obvious secrets"
  fi

  # 12. Neutral content: templates must not carry anyone's org or identity
  leaks="$(grep -rnEi '@00d[a-z0-9]+|[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}' "$dir" 2>/dev/null \
    | grep -vEi '@([a-z0-9-]+\.)*example\.(com|org)' || true)"
  [ -z "$leaks" ] && ok "no org-bound usernames or real email addresses" \
    || fail "org-bound username or real email address: $(echo "$leaks" | head -3)"
  if [ -d "$dir/bots" ] || [ -d "$dir/genAiPlannerBundles" ]; then
    fail "bots/ and genAiPlannerBundles/ are generated per org — publish recreates them"
  fi

  # 6. Naming: folder == bundle folder == <name>.agent == <name>.bundle-meta.xml
  bundleroot="$dir/aiAuthoringBundles"
  if [ -d "$bundleroot" ]; then
    nbundles=$(find "$bundleroot" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')
    if [ "$nbundles" != "1" ]; then
      fail "aiAuthoringBundles must contain exactly one bundle folder (found $nbundles)"
    else
      bundlename="$(basename "$(find "$bundleroot" -mindepth 1 -maxdepth 1 -type d)")"
      [ "$bundlename" = "$agent" ] \
        && ok "bundle folder name matches agent folder ('$agent')" \
        || fail "bundle folder '$bundlename' != agent folder '$agent' (folder name must equal the API name)"
      [ -f "$bundleroot/$bundlename/$bundlename.agent" ] \
        && ok "$bundlename.agent present" \
        || fail "expected $bundlename.agent inside the bundle folder"
      [ -f "$bundleroot/$bundlename/$bundlename.bundle-meta.xml" ] \
        && ok "$bundlename.bundle-meta.xml present" \
        || fail "expected $bundlename.bundle-meta.xml inside the bundle folder"
    fi
  fi

  # 7 + 8. Required Agent Script blocks + canonical order
  if [ -n "$agentfile" ]; then
    ls_system=$(grep -nE "^system:" "$agentfile"       | head -1 | cut -d: -f1)
    ls_config=$(grep -nE "^config:" "$agentfile"       | head -1 | cut -d: -f1)
    ls_vars=$(grep -nE "^variables:" "$agentfile"      | head -1 | cut -d: -f1)
    ls_lang=$(grep -nE "^language:" "$agentfile"       | head -1 | cut -d: -f1)
    ls_start=$(grep -nE "^start_agent " "$agentfile"   | head -1 | cut -d: -f1)
    n_start=$(grep -cE "^start_agent " "$agentfile")

    for pair in "system:$ls_system" "config:$ls_config" "variables:$ls_vars" \
                "language:$ls_lang" "start_agent:$ls_start"; do
      key="${pair%%:*}"; val="${pair##*:}"
      [ -n "$val" ] && ok "block '$key' present" || fail "missing required block '$key:'"
    done
    [ "$n_start" = "1" ] && ok "exactly one start_agent" \
      || fail "must have exactly one start_agent (found $n_start)"

    if [ -n "$ls_system" ] && [ -n "$ls_config" ] && [ -n "$ls_vars" ] \
       && [ -n "$ls_lang" ] && [ -n "$ls_start" ]; then
      if [ "$ls_system" -lt "$ls_config" ] && [ "$ls_config" -lt "$ls_vars" ] \
         && [ "$ls_vars" -lt "$ls_lang" ] && [ "$ls_lang" -lt "$ls_start" ]; then
        ok "blocks in canonical order (system → config → variables → language → start_agent)"
      else
        fail "blocks out of order — expected system → config → variables → language → start_agent (lines: system=$ls_system config=$ls_config variables=$ls_vars language=$ls_lang start_agent=$ls_start)"
      fi
    fi

    # 9. Agent Script descriptions (config, subagents, variables, tool actions)
    awk '
      function indent(s,   n){ match(s, /^[ \t]*/); return RLENGTH }
      BEGIN { blk=""; blkindent=-1; blkhasdesc=0; blklabel=""; problems=0 }
      # close the currently tracked block when a shallower/equal line arrives
      function closeblk(){
        if (blk != "" && !blkhasdesc) { print "MISSING_DESC " blk " " blklabel; problems++ }
        blk=""; blkindent=-1; blkhasdesc=0; blklabel=""
      }
      {
        line=$0
        if (line ~ /^[[:space:]]*#/ || line ~ /^[[:space:]]*$/) next
        ind=indent(line)
        # end an open block once we return to its indent or shallower
        if (blk != "" && ind <= blkindent) closeblk()

        # detect config block start
        if (line ~ /^config:/)      { blk="config"; blkindent=ind; blkhasdesc=0; blklabel="(config block)"; next }
        # detect subagent / start_agent
        if (line ~ /^start_agent /) { closeblk(); blk="subagent"; blkindent=ind; blkhasdesc=0; blklabel=$2; next }
        if (line ~ /^subagent /)    { closeblk(); blk="subagent"; blkindent=ind; blkhasdesc=0; blklabel=$2; next }
        # leaving into another top-level block closes tracking
        if (ind==0 && line !~ /^(config:|subagent |start_agent )/) closeblk()

        if (blk != "" && line ~ /description:/) blkhasdesc=1
      }
      END { closeblk(); if (problems>0) exit 3 }
    ' "$agentfile" > /tmp/agent_desc_$$.txt 2>/dev/null
    if [ -s /tmp/agent_desc_$$.txt ]; then
      while read -r _tag kind label; do
        fail "Agent Script $kind '$label' has no description:"
      done < /tmp/agent_desc_$$.txt
    else
      ok "config + all subagents have descriptions"
    fi
    rm -f /tmp/agent_desc_$$.txt

    # variables + tool-action descriptions (indentation-relative)
    awk '
      function indent(s,   n){ match(s, /^[ \t]*/); return RLENGTH }
      BEGIN{ invars=0; varind=-1; curvar=""; vardesc=0; vproblems=0
             inact=0; actind=-1; curact=""; acthasdesc=0; acthastarget=0; aproblems=0 }
      function closevar(){ if(curvar!="" && !vardesc){print "VAR " curvar; vproblems++} curvar=""; vardesc=0 }
      function closeact(){ if(curact!="" && acthastarget && !acthasdesc){print "ACT " curact; aproblems++}
                           curact=""; acthasdesc=0; acthastarget=0 }
      {
        line=$0
        if (line ~ /^[[:space:]]*#/ || line ~ /^[[:space:]]*$/) next
        ind=indent(line)

        # ---- variables block ----
        if (line ~ /^variables:/){ invars=1; varind=-1; next }
        if (invars){
          if (ind==0){ closevar(); invars=0 }
          else {
            if (varind<0) varind=ind
            if (ind==varind && line ~ /:/){ closevar(); curvar=$1; sub(/:.*/,"",curvar) }
            else if (line ~ /description:/) vardesc=1
          }
        }

        # ---- tool actions (blocks containing a target:) ----
        if (line ~ /(^|[[:space:]])actions:[[:space:]]*$/){ inact=1; actind=-1; closeact(); next }
        if (inact){
          if (ind==0){ closeact(); inact=0 }
          else {
            if (actind<0) actind=ind
            if (ind==actind && line ~ /:/){ closeact(); curact=$1; sub(/:.*/,"",curact) }
            else {
              if (line ~ /description:/) acthasdesc=1
              if (line ~ /target:/)      acthastarget=1
            }
          }
        }
      }
      END{ closevar(); closeact() }
    ' "$agentfile" > /tmp/agent_va_$$.txt 2>/dev/null
    if [ -s /tmp/agent_va_$$.txt ]; then
      while read -r kind name; do
        if [ "$kind" = "VAR" ]; then fail "variable '$name' has no description:"
        else fail "tool action '$name' (has target:) has no description:"; fi
      done < /tmp/agent_va_$$.txt
    else
      ok "all variables and tool actions have descriptions"
    fi
    rm -f /tmp/agent_va_$$.txt

    # 11. Self-containment: flow:// and apex:// targets resolve inside the folder
    missing_targets=0
    for fl in $(grep -oE 'flow://[A-Za-z0-9_]+' "$agentfile" | sed 's#flow://##' | sort -u); do
      [ -f "$dir/flows/$fl.flow-meta.xml" ] || { fail "action target flow://$fl not found in flows/"; missing_targets=1; }
    done
    for ap in $(grep -oE 'apex://[A-Za-z0-9_]+' "$agentfile" | sed 's#apex://##' | sort -u); do
      [ -f "$dir/classes/$ap.cls" ] || { fail "action target apex://$ap not found in classes/"; missing_targets=1; }
    done
    [ "$missing_targets" = "0" ] && ok "all flow:// and apex:// targets resolve inside the package"
  fi

  # 10. Descriptions on custom metadata (fields, flows, permission sets, objects)
  while IFS= read -r m; do
    has_xml_description "$m" || fail "custom field missing <description>: ${m#$dir}"
  done < <(find "$dir" -name "*.field-meta.xml")
  while IFS= read -r m; do
    has_xml_description "$m" || fail "flow missing <description>: ${m#$dir}"
  done < <(find "$dir" -name "*.flow-meta.xml")
  while IFS= read -r m; do
    has_xml_description "$m" || fail "permission set missing <description>: ${m#$dir}"
  done < <(find "$dir" -name "*.permissionset-meta.xml")
  while IFS= read -r m; do
    has_xml_description "$m" || fail "custom object missing <description>: ${m#$dir}"
  done < <(find "$dir" -name "*.object-meta.xml")

  # WARNING: custom fields referenced by flows/Apex but not packaged
  if [ -d "$dir/flows" ] || [ -d "$dir/classes" ]; then
    refs=$(grep -rhoE "[A-Za-z0-9_]+__c" "$dir/flows" "$dir/classes" 2>/dev/null | sort -u)
    for fld in $refs; do
      if ! find "$dir/objects" -name "$fld.field-meta.xml" 2>/dev/null | grep -q .; then
        warn "custom field '$fld' is referenced by a flow/Apex but not packaged — add it to objects/ or declare it under External Dependencies"
      fi
    done
  fi
done

echo
[ "$WARNINGS" -gt 0 ] && echo "⚠ $WARNINGS warning(s) — review, but not blocking."
if [ "$ERRORS" -gt 0 ]; then
  echo "✗ Validation failed with $ERRORS error(s). See CONTRIBUTING.md."
  exit 1
fi
echo "✓ Library structure is valid."

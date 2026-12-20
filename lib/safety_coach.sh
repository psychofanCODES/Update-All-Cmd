# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154
# Safety Coach: Homebrew tap trust (cached + allowlist-aware), OSV malicious/advisory
# package audit, smart exposed-port & firewall posture audit, and guided post-receipt
# remediation walkthrough with non-destructive guardrails and AI safety log export.
# Public-safe: zero hardcoded user paths, private IPs, or secrets.

: "${UPDATE_ALL_SECURITY_SCAN:=1}"
: "${UPDATE_ALL_NONINTERACTIVE:=0}"
: "${UPDATE_ALL_OSV_MOCK_FILE:=}"
: "${UPDATE_ALL_OSV_TUPLES_MOCK_FILE:=}"
: "${UPDATE_ALL_OSV_VULN_MOCK_DIR:=}"
: "${UPDATE_ALL_PORTS_MOCK_FILE:=}"
: "${UPDATE_ALL_FIREWALL_MOCK_STATE:=}"
: "${UPDATE_ALL_SAFETY_ALLOWLIST_FILE:=${XDG_CONFIG_HOME:-$HOME/.config}/update-all/safety-allowlist.conf}"
: "${UPDATE_ALL_SAFETY_LOG_FLAG:=0}"
: "${UPDATE_ALL_SAFETY_LOG_PATH:=}"
: "${_ua_brew_trust_inspected:=0}"
: "${_ua_brew_preflight_shown:=0}"
: "${_ua_count_security:=0}"
: "${_ua_fw_state:=unknown}"
: "${_ua_fw_note:=firewall status not checked}"
: "${_ua_safety_allowlist_loaded:=0}"
: "${_ua_safety_log_exported:=0}"
: "${_ua_safety_log_json_path:=}"
: "${_ua_safety_log_md_path:=}"
: "${G_OK:=✓}"
: "${G_FAIL:=✗}"
: "${G_SKIP:=·}"
: "${G_WARN:=▲}"
: "${G_SAFETY:=◆}"
: "${G_ARROW:=→}"
: "${G_GUTTER:=│}"

if ! declare -p _ua_sec_kind >/dev/null 2>&1; then
  declare -a _ua_sec_kind=()
  declare -a _ua_sec_sev=()
  declare -a _ua_sec_target=()
  declare -a _ua_sec_id=()
  declare -a _ua_sec_summary=()
  declare -a _ua_sec_remedy_desc=()
  declare -a _ua_sec_remedy_cmd=()
  declare -a _ua_sec_alt_cmd=()
  declare -a _ua_sec_risk=()
  declare -a _ua_sec_allow_key=()
  declare -a _ua_sec_evidence=()
fi
if ! declare -p _ua_sec_suppressed_cat >/dev/null 2>&1; then
  declare -a _ua_sec_suppressed_cat=()
  declare -a _ua_sec_suppressed_item=()
  declare -a _ua_sec_suppressed_reason=()
fi
if ! declare -p _ua_safety_allowlist >/dev/null 2>&1; then
  declare -a _ua_safety_allowlist=()
fi
if ! declare -p _ua_brew_all_taps >/dev/null 2>&1; then
  declare -a _ua_brew_all_taps=()
fi
if ! declare -p _ua_osv_eco >/dev/null 2>&1; then
  declare -a _ua_osv_eco=()
  declare -a _ua_osv_mgr=()
  declare -a _ua_osv_pkg=()
  declare -a _ua_osv_ver=()
fi

add_security_finding() {
  local kind="$1" sev="$2" target="$3" id="$4" summary="$5"
  local remedy_desc="$6" remedy_cmd="$7" alt_cmd="${8:-}"
  local risk="${9:-advisory}" allow_key="${10:-}" evidence="${11:-}"
  _ua_sec_kind+=("$kind")
  _ua_sec_sev+=("$sev")
  _ua_sec_target+=("$target")
  _ua_sec_id+=("$id")
  _ua_sec_summary+=("$summary")
  _ua_sec_remedy_desc+=("$remedy_desc")
  _ua_sec_remedy_cmd+=("$remedy_cmd")
  _ua_sec_alt_cmd+=("$alt_cmd")
  _ua_sec_risk+=("$risk")
  _ua_sec_allow_key+=("$allow_key")
  _ua_sec_evidence+=("$evidence")
  _ua_count_security=$(( _ua_count_security + 1 ))

  if declare -F add_concern >/dev/null 2>&1; then
    add_concern \
      "Safety Coach [${sev}]: ${target} (${id})" \
      "$summary" \
      "${remedy_desc}${remedy_cmd:+ Command: ${remedy_cmd}}"
  fi
}

add_suppressed_finding() {
  local cat="$1" item="$2" reason="$3"
  _ua_sec_suppressed_cat+=("$cat")
  _ua_sec_suppressed_item+=("$item")
  _ua_sec_suppressed_reason+=("$reason")
}

_safety_valid_pkg_token() {
  local re='^[A-Za-z0-9@][A-Za-z0-9@._/+:-]*$'
  [[ "$1" =~ $re ]]
}

_safety_valid_brew_tap() {
  local re='^[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._-]*$'
  [[ "$1" =~ $re ]]
}

_safety_valid_osv_id() {
  local re='^[A-Za-z0-9][A-Za-z0-9._-]*$'
  [[ "$1" =~ $re ]]
}

_safety_valid_allowlist_entry() {
  local entry="$1"
  local re_tap='^tap:[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._-]*$'
  local re_port='^port:(tcp|udp):[0-9]{1,5}(:[A-Za-z0-9._@-]+)?$'
  local re_mcp='^mcp:[A-Za-z0-9._/-]+$'
  if [[ "$entry" =~ $re_tap ]] || [[ "$entry" =~ $re_port ]] || [[ "$entry" =~ $re_mcp ]]; then
    return 0
  fi
  return 1
}

safety_allowlist_load() {
  local line clean
  if [ "${_ua_safety_allowlist_loaded:-0}" = 1 ]; then
    return 0
  fi
  _ua_safety_allowlist_loaded=1
  _ua_safety_allowlist=()
  [ -r "${UPDATE_ALL_SAFETY_ALLOWLIST_FILE:-}" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    clean="${line%%#*}"
    clean="$(printf '%s' "$clean" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    [ -n "$clean" ] || continue
    if _safety_valid_allowlist_entry "$clean"; then
      _ua_safety_allowlist+=("$clean")
    fi
  done < "$UPDATE_ALL_SAFETY_ALLOWLIST_FILE"
}

safety_allowlist_has() {
  local key="$1" i
  [ -n "$key" ] || return 1
  safety_allowlist_load
  for ((i = 0; i < ${#_ua_safety_allowlist[@]}; i++)); do
    if [ "${_ua_safety_allowlist[$i]}" = "$key" ]; then
      return 0
    fi
  done
  return 1
}

safety_allowlist_add() {
  local key="$1" dir
  if ! _safety_valid_allowlist_entry "$key"; then
    return 1
  fi
  if safety_allowlist_has "$key"; then
    return 0
  fi
  dir="$(dirname "$UPDATE_ALL_SAFETY_ALLOWLIST_FILE")"
  mkdir -p -- "$dir" || return 1
  chmod 700 "$dir" 2>/dev/null || true
  if [ ! -e "$UPDATE_ALL_SAFETY_ALLOWLIST_FILE" ]; then
    {
      printf '# update-all Safety Coach local trust allowlist\n'
      printf '# Format: tap:<owner>/<repo> | port:<tcp|udp>:<port>[:<proc>] | mcp:<name>\n'
      printf '# Malicious packages (MAL-*) and CRITICAL findings can never be allowlisted.\n'
    } > "$UPDATE_ALL_SAFETY_ALLOWLIST_FILE"
    chmod 600 "$UPDATE_ALL_SAFETY_ALLOWLIST_FILE" 2>/dev/null || true
  fi
  printf '%s\n' "$key" >> "$UPDATE_ALL_SAFETY_ALLOWLIST_FILE"
  _ua_safety_allowlist+=("$key")
  return 0
}

brew_tap_index() {
  local tap="$1" i
  for ((i = 0; i < ${#_ua_brew_taps[@]}; i++)); do
    if [ "${_ua_brew_taps[$i]}" = "$tap" ]; then
      printf '%s' "$i"
      return 0
    fi
  done
  return 1
}

inspect_brew_tap_trust() {
  local taps tap info source installed="" installed_from_tap
  if [ "${_ua_brew_trust_inspected:-0}" = 1 ]; then
    return 0
  fi
  _ua_brew_trust_inspected=1
  _ua_brew_all_taps=()
  _ua_brew_taps=()
  _ua_brew_sources=()
  _ua_brew_installed=()
  _ua_brew_untap_choices=()

  safety_allowlist_load
  command -v brew >/dev/null 2>&1 || return 0
  if declare -F run_probe_bounded >/dev/null 2>&1; then
    taps="$(run_probe_bounded "${UPDATE_ALL_PROBE_TIMEOUT:-15s}" env HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew tap || true)"
  else
    taps="$(HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew tap 2>/dev/null || true)"
  fi
  [ -n "$taps" ] || return 0

  while IFS= read -r tap; do
    [ -n "$tap" ] || continue
    if ! _safety_valid_brew_tap "$tap"; then
      continue
    fi
    _ua_brew_all_taps+=("$tap")
    if safety_allowlist_has "tap:${tap}"; then
      add_suppressed_finding "allowlisted-tap" "$tap" "Trusted by user allowlist (tap:${tap})"
      continue
    fi
    if declare -F run_probe_bounded >/dev/null 2>&1; then
      info="$(run_probe_bounded "${UPDATE_ALL_PROBE_TIMEOUT:-15s}" env HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew tap-info "$tap" || true)"
    else
      info="$(HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew tap-info "$tap" 2>&1 || true)"
    fi
    if printf '%s\n' "$info" | grep -Eq '(^|[[:space:]])Untrusted($|[[:space:]])'; then
      source="$(printf '%s\n' "$info" | sed -n 's/^From:[[:space:]]*//p' | sed -n '1p')"
      if [ -z "$installed" ]; then
        if declare -F run_probe_bounded >/dev/null 2>&1; then
          installed="$(
            run_probe_bounded "${UPDATE_ALL_PROBE_TIMEOUT:-15s}" env HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew list --formula --full-name || true
            run_probe_bounded "${UPDATE_ALL_PROBE_TIMEOUT:-15s}" env HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew list --cask --full-name || true
          )"
        else
          installed="$(
            HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew list --formula --full-name 2>/dev/null || true
            HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew list --cask --full-name 2>/dev/null || true
          )"
        fi
      fi
      installed_from_tap="$(printf '%s\n' "$installed" | grep -F "${tap}/" || true)"
      _ua_brew_taps+=("$tap")
      _ua_brew_sources+=("$source")
      _ua_brew_installed+=("$installed_from_tap")
      _ua_brew_untap_choices+=("no")
    fi
  done <<< "$taps"
}

insight_row() {
  local icon="$1" label="$2" text="$3" label_color="${4:-${C_LABEL:-}}"
  printf '  %b%s%b %b%s%b %b%-12s%b %s\n' \
    "${C_FRAME:-}" "$G_GUTTER" "${C_RESET:-}" \
    "${C_UNIT:-}" "$icon" "${C_RESET:-}" \
    "$label_color" "$label" "${C_RESET:-}" "$text"
}

print_brew_tap_insight() {
  local tap="$1" source="${2:-}" installed_from_tap="${3:-}" item
  local top_corner="╭─" bot_corner="╰─"
  if [ "${_ua_utf8:-1}" -eq 0 ]; then
    top_corner="+-"
    bot_corner="+-"
  fi

  printf '\n  %b%s%b %bINSIGHT%b %bHomebrew trust warning%b\n' \
    "${C_FRAME:-}" "$top_corner" "${C_RESET:-}" "${C_ORANGE:-}" "${C_RESET:-}" "${C_HEADER:-}" "${C_RESET:-}"
  printf '  %b%s%b\n' "${C_FRAME:-}" "$G_GUTTER" "${C_RESET:-}"
  insight_row "$G_WARN" "Signal" "Homebrew marks this tap as Untrusted: $tap" "${C_WARN:-}"
  insight_row "?" "Tap" "A tap is an extra Homebrew package source, like an added shelf outside the default store." "${C_LABEL:-}"
  insight_row "?" "Untrusted" "Homebrew cannot prove who controls this source. That is a provenance warning, not a malware verdict." "${C_LABEL:-}"
  insight_row "?" "Untap means" "brew untap removes this package source from Homebrew, so future brew runs stop reading it." "${C_LABEL:-}"
  insight_row "$G_OK" "Boundary" "It does not delete your projects or random files. Homebrew may refuse if installed tools still depend on it." "${C_OK:-}"
  insight_row "$G_OK" "Panic level" "Do not panic. Pause, check whether you use it, and remove it if it is unfamiliar or unused." "${C_OK:-}"
  [ -n "$source" ] && insight_row "$G_ARROW" "Source" "$source" "${C_PATH:-}"
  if [ -n "$installed_from_tap" ]; then
    insight_row "$G_ARROW" "Installed" "Tools from this tap were found below; keep only if you intentionally rely on them." "${C_WARN:-}"
    printf '%s\n' "$installed_from_tap" | while IFS= read -r item; do
      [ -n "$item" ] || continue
      printf '  %b%s%b   %b-%b %s\n' "${C_FRAME:-}" "$G_GUTTER" "${C_RESET:-}" "${C_TIP:-}" "${C_RESET:-}" "$item"
    done
    insight_row "$G_ARROW" "Action" "Keep for now if you recognize those tools, then review the source or allowlist it in Safety Coach." "${C_WARN:-}"
  else
    insight_row "$G_ARROW" "Installed" "None detected from this tap by brew list --full-name." "${C_OK:-}"
    insight_row "$G_ARROW" "Action" "Recommended: untap it now. Unused untrusted taps should not stay in your update path." "${C_OK:-}"
  fi
  insight_row "$" "Command" "brew untap $tap" "${C_CMD:-}"
  printf '  %b%s%b %bPlain English:%b scary word, boring rule: unknown package sources deserve review.\n' \
    "${C_FRAME:-}" "$bot_corner" "${C_RESET:-}" "${C_HEADER:-}" "${C_RESET:-}"
}

show_brew_tap_trust_preflight() {
  local i tap idx untrusted_count=0 remove_code=0 tap_remedy_cmd="" tap_alt_cmd=""
  local tap_installed="" tap_installed_one=""

  _ua_brew_preflight_shown=1
  inspect_brew_tap_trust

  pending_updates_begin "brew tap trust preflight"
  printf '  %bWhat this checks:%b extra Homebrew tap repositories outside the default Homebrew set.\n' "${C_HEADER:-}" "${C_RESET:-}"
  printf '  %bPlain English:%b an Untrusted tap is not automatically malware and it is not an expired license.\n' "${C_HEADER:-}" "${C_RESET:-}"
  printf '  It means Homebrew cannot prove the tap belongs to a trusted source. A tap can define install and update code, so it deserves a pause.\n'
  printf '  %bGold standard:%b remove unused or unrecognized untrusted taps; keep one only when you intentionally need it and trust its source.\n' "${C_HEADER:-}" "${C_RESET:-}"
  printf '  update-all collected any untap choices before the update sweep started.\n'

  if [ "${#_ua_brew_all_taps[@]}" -eq 0 ]; then
    pending_update_note "no third-party taps are configured"
    printf '\n'
    track "brew tap trust" 0 "" "" "no third-party taps configured"
    return 0
  fi

  for ((i = 0; i < ${#_ua_brew_all_taps[@]}; i++)); do
    tap="${_ua_brew_all_taps[$i]}"
    if ! _safety_valid_brew_tap "$tap"; then
      continue
    fi
    if safety_allowlist_has "tap:${tap}"; then
      pending_update_note "$tap: trusted by local safety allowlist"
      continue
    fi
    idx="$(brew_tap_index "$tap" 2>/dev/null || true)"
    if [ -n "$idx" ]; then
      untrusted_count=$((untrusted_count + 1))
      tap_installed="${_ua_brew_installed[$idx]:-}"
      pending_update_note "$tap: insight shown during upfront choices"
      if choice_is_yes "${_ua_brew_untap_choices[$idx]}"; then
        if [ "${UPDATE_ALL_DRY_RUN:-0}" = 1 ]; then
          show_cmd brew untap "$tap"
          add_concern "Trust source action" \
            "Dry-run previewed removing the untrusted Homebrew tap $tap." \
            "In a live run, answer yes only if you do not recognize or use this tap; Homebrew may refuse if installed tools still depend on it."
        else
          printf '%bRUN%b upfront choice was yes: untapping %s before brew update.\n' "${C_OK:-}" "${C_RESET:-}" "$tap"
          if run_cmd env HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew untap "$tap"; then
            add_concern "Trust source removed" \
              "Homebrew no longer reads package definitions from $tap." \
              "Nothing else is needed unless you later discover a tool expected that tap; then install from a trusted source."
          else
            remove_code=1
            add_concern "Trust source removal failed" \
              "Homebrew could not untap $tap. This often happens when installed tools still depend on that tap." \
              "Read the error above, decide whether those tools are still needed, and retry manually with care."
          fi
        fi
      else
        printf '%bKEEP%b %s left installed by upfront choice.\n' "${C_WARN:-}" "${C_RESET:-}" "$tap"
        tap_remedy_cmd=""
        tap_alt_cmd=""
        if [ -n "$tap_installed" ]; then
          tap_installed_one="$(printf '%s' "$tap_installed" | tr '\n' ',' | sed 's/,$//;s/,/, /g')"
          if _safety_valid_brew_tap "$tap"; then
            # Active tools depend on this tap: default [1] is safe inspect, NOT destructive untap.
            tap_remedy_cmd="brew tap-info $tap"
            tap_alt_cmd="brew untap $tap"
          fi
          add_security_finding \
            "UNTRUSTED TAP" \
            "WARN" \
            "$tap (active: ${tap_installed_one})" \
            "BREW-UNTRUSTED-TAP" \
            "Homebrew marks third-party tap $tap as Untrusted, but installed tool(s) currently rely on it (${tap_installed_one}). Default action is read-only inspection so installed tools are not broken." \
            "Inspect the tap source; press [a] to allowlist tap:${tap} if you trust its maintainer, or remove dependent tools before untapping." \
            "$tap_remedy_cmd" \
            "$tap_alt_cmd" \
            "safe_inspect" \
            "tap:${tap}" \
            "installed=${tap_installed_one}; source=${_ua_brew_sources[$idx]:-unknown}"
        else
          if _safety_valid_brew_tap "$tap"; then
            tap_remedy_cmd="brew untap $tap"
            tap_alt_cmd="brew tap-info $tap"
          fi
          add_security_finding \
            "UNTRUSTED TAP" \
            "WARN" \
            "$tap" \
            "BREW-UNTRUSTED-TAP" \
            "The untrusted Homebrew tap $tap stayed in your update path because the upfront answer was no, and no installed tools appear to use it." \
            "Remove this unused tap, or press [a] to allowlist tap:${tap} if you intentionally trust its maintainer." \
            "$tap_remedy_cmd" \
            "$tap_alt_cmd" \
            "destructive" \
            "tap:${tap}" \
            "installed=none; source=${_ua_brew_sources[$idx]:-unknown}"
        fi
      fi
    else
      pending_update_note "$tap: no untrusted marker reported"
    fi
  done

  if [ "$untrusted_count" -eq 0 ]; then
    pending_update_note "no untrusted taps reported by brew tap-info"
    track "brew tap trust" 0 "" "" "no untrusted taps reported"
  elif [ "$remove_code" -eq 0 ]; then
    track "brew tap trust" 0 "" "" "reviewed $untrusted_count untrusted tap(s); removals were prompt-gated"
  else
    track "brew tap trust" 1 "" "" "one or more requested brew untap commands failed"
  fi
  printf '\n'
  return "$remove_code"
}

_safety_json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '%s' "$s"
}

_safety_osv_remedy_for() {
  local mgr="$1" pkg="$2" is_mal="$3" __cmd_var="$4" __alt_var="$5"
  local _sel_cmd="" _sel_alt=""
  if ! _safety_valid_pkg_token "$pkg"; then
    printf -v "$__cmd_var" '%s' ""
    printf -v "$__alt_var" '%s' ""
    return 0
  fi
  case "$mgr" in
    npm)
      if [ "$is_mal" = 1 ]; then
        _sel_cmd="npm uninstall -g $pkg"
        _sel_alt="npm list -g $pkg"
      else
        _sel_cmd="npm install -g ${pkg}@latest"
        _sel_alt="npm uninstall -g $pkg"
      fi
      ;;
    uv)
      if [ "$is_mal" = 1 ]; then
        _sel_cmd="uv tool uninstall $pkg"
        _sel_alt="uv tool list"
      else
        _sel_cmd="uv tool upgrade $pkg"
        _sel_alt="uv tool uninstall $pkg"
      fi
      ;;
    pipx|PyPI)
      if [ "$is_mal" = 1 ]; then
        _sel_cmd="pipx uninstall $pkg"
        _sel_alt="pipx list"
      else
        _sel_cmd="pipx upgrade $pkg"
        _sel_alt="pipx uninstall $pkg"
      fi
      ;;
    cargo|crates.io)
      if [ "$is_mal" = 1 ]; then
        _sel_cmd="cargo uninstall $pkg"
        _sel_alt="cargo install --list"
      else
        _sel_cmd="cargo install $pkg"
        _sel_alt="cargo uninstall $pkg"
      fi
      ;;
    brew|Homebrew)
      if [ "$is_mal" = 1 ]; then
        _sel_cmd="brew uninstall $pkg"
        _sel_alt="brew info $pkg"
      else
        _sel_cmd="brew upgrade $pkg"
        _sel_alt="brew uninstall $pkg"
      fi
      ;;
  esac
  printf -v "$__cmd_var" '%s' "$_sel_cmd"
  printf -v "$__alt_var" '%s' "$_sel_alt"
}

_safety_osv_query_cmd() {
  if command -v timeout >/dev/null 2>&1; then
    timeout 6s "$@" 2>/dev/null || true
  else
    "$@" 2>/dev/null || true
  fi
}

_safety_collect_osv_tuples() {
  local pkg ver raw
  _ua_osv_eco=()
  _ua_osv_mgr=()
  _ua_osv_pkg=()
  _ua_osv_ver=()

  if command -v npm >/dev/null 2>&1; then
    raw="$(_safety_osv_query_cmd npm list -g --depth=0 | sed -nE 's/^.* ([^[:space:]@][^[:space:]]*|@[^[:space:]]+\/[^[:space:]@]+)@([0-9][^[:space:]]*).*$/\1|\2/p' || true)"
    while IFS='|' read -r pkg ver; do
      [ -n "$pkg" ] && [ -n "$ver" ] || continue
      _ua_osv_eco+=("npm"); _ua_osv_mgr+=("npm"); _ua_osv_pkg+=("$pkg"); _ua_osv_ver+=("$ver")
    done <<< "$raw"
  fi

  if command -v uv >/dev/null 2>&1; then
    raw="$(_safety_osv_query_cmd uv tool list | sed -nE 's/^([A-Za-z0-9._-]+)[[:space:]]+v?([0-9][A-Za-z0-9._+-]*).*$/\1|\2/p' || true)"
    while IFS='|' read -r pkg ver; do
      [ -n "$pkg" ] && [ -n "$ver" ] || continue
      _ua_osv_eco+=("PyPI"); _ua_osv_mgr+=("uv"); _ua_osv_pkg+=("$pkg"); _ua_osv_ver+=("$ver")
    done <<< "$raw"
  fi

  if command -v pipx >/dev/null 2>&1; then
    raw="$(_safety_osv_query_cmd pipx list --short | sed -nE 's/^([A-Za-z0-9._-]+)[[:space:]]+([0-9][A-Za-z0-9._+-]*).*$/\1|\2/p' || true)"
    while IFS='|' read -r pkg ver; do
      [ -n "$pkg" ] && [ -n "$ver" ] || continue
      _ua_osv_eco+=("PyPI"); _ua_osv_mgr+=("pipx"); _ua_osv_pkg+=("$pkg"); _ua_osv_ver+=("$ver")
    done <<< "$raw"
  fi

  if command -v cargo >/dev/null 2>&1; then
    raw="$(_safety_osv_query_cmd cargo install --list | sed -nE 's/^([A-Za-z0-9._-]+)[[:space:]]+v([0-9][A-Za-z0-9._+-]*):.*$/\1|\2/p' || true)"
    while IFS='|' read -r pkg ver; do
      [ -n "$pkg" ] && [ -n "$ver" ] || continue
      _ua_osv_eco+=("crates.io"); _ua_osv_mgr+=("cargo"); _ua_osv_pkg+=("$pkg"); _ua_osv_ver+=("$ver")
    done <<< "$raw"
  fi
}

_safety_parse_osv_batch() {
  local json_text="$1"
  if command -v python3 >/dev/null 2>&1; then
    printf '%s' "$json_text" | python3 -c '
import json, math, sys

def cvss_roundup(val):
    int_input = round(val * 100000)
    if (int_input % 10000) == 0:
        return int_input / 100000.0
    return (math.floor(int_input / 10000) + 1) / 10.0

def cvss_v3_score(vector):
    if not isinstance(vector, str):
        return None
    s = vector.strip().upper()
    if not (s.startswith("CVSS:3.0/") or s.startswith("CVSS:3.1/")):
        return None
    metrics = {}
    for part in s.split("/")[1:]:
        if ":" in part:
            k, v = part.split(":", 1)
            metrics[k] = v
    scope = metrics.get("S")
    if scope not in ("U", "C"):
        return None
    av_map = {"N": 0.85, "A": 0.62, "L": 0.55, "P": 0.20}
    ac_map = {"L": 0.77, "H": 0.44}
    pr_map = {"N": 0.85, "L": 0.62, "H": 0.27} if scope == "U" else {"N": 0.85, "L": 0.68, "H": 0.50}
    ui_map = {"N": 0.85, "R": 0.62}
    impact_map = {"H": 0.56, "L": 0.22, "N": 0.0}
    try:
        av = av_map[metrics["AV"]]
        ac = ac_map[metrics["AC"]]
        pr = pr_map[metrics["PR"]]
        ui = ui_map[metrics["UI"]]
        c = impact_map[metrics["C"]]
        i = impact_map[metrics["I"]]
        a = impact_map[metrics["A"]]
    except KeyError:
        return None
    impact_sub = 1.0 - ((1.0 - c) * (1.0 - i) * (1.0 - a))
    if scope == "U":
        impact = 6.42 * impact_sub
    else:
        impact = 7.52 * (impact_sub - 0.029) - 3.25 * ((impact_sub - 0.02) ** 15)
    if impact <= 0.0:
        return 0.0
    exploitability = 8.22 * av * ac * pr * ui
    raw = (impact + exploitability) if scope == "U" else (1.08 * (impact + exploitability))
    return cvss_roundup(min(raw, 10.0))

def cvss_to_sev(score):
    if isinstance(score, bool):
        return ""
    val = None
    if isinstance(score, (int, float)):
        val = float(score)
    elif isinstance(score, str):
        st = score.strip()
        if st.upper().startswith(("CVSS:3.0/", "CVSS:3.1/")):
            val = cvss_v3_score(st)
        else:
            try:
                val = float(st)
            except (TypeError, ValueError):
                val = None
    if val is None:
        return ""
    if val >= 9.0:
        return "CRITICAL"
    if val >= 7.0:
        return "HIGH"
    if val >= 4.0:
        return "MEDIUM"
    if val > 0.0:
        return "LOW"
    return ""

def extract_sev(v):
    db = v.get("database_specific")
    if isinstance(db, dict):
        if db.get("severity"):
            return str(db.get("severity")).upper().strip()
        cvss = db.get("cvss")
        if isinstance(cvss, dict) and cvss.get("score") is not None:
            s = cvss_to_sev(cvss.get("score"))
            if s:
                return s
    for a in (v.get("affected") or []):
        if not isinstance(a, dict):
            continue
        for key in ("database_specific", "ecosystem_specific"):
            sub = a.get(key)
            if isinstance(sub, dict) and sub.get("severity"):
                return str(sub.get("severity")).upper().strip()
    best = ""
    order = {"": 0, "LOW": 1, "MEDIUM": 2, "MODERATE": 2, "HIGH": 3, "CRITICAL": 4}
    for sev_obj in (v.get("severity") or []):
        if isinstance(sev_obj, dict):
            s = cvss_to_sev(sev_obj.get("score"))
            if order.get(s, 0) > order.get(best, 0):
                best = s
    return best

try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(0)
results = data.get("results") or []
for idx, entry in enumerate(results):
    if not isinstance(entry, dict):
        continue
    for v in (entry.get("vulns") or []):
        if not isinstance(v, dict):
            continue
        vid = str(v.get("id") or "").strip()
        if not vid:
            continue
        raw_sum = str(v.get("summary") or v.get("details") or "")
        summary = " ".join(raw_sum.replace("|", "/").split())[:180].strip()
        sev = extract_sev(v)
        if vid.startswith("MAL-"):
            sev = "CRITICAL"
        needs_hydrate = "1" if (not summary or not sev) else "0"
        aff_pkg = ""
        aff_eco = ""
        for a in (v.get("affected") or []):
            if not isinstance(a, dict):
                continue
            p = a.get("package") or {}
            if isinstance(p, dict) and p.get("name"):
                aff_pkg = str(p.get("name"))
                aff_eco = str(p.get("ecosystem") or "")
                break
        print(f"{idx}|{vid}|{sev}|{needs_hydrate}|{aff_pkg}|{aff_eco}|{summary}")
' 2>/dev/null || true
    return 0
  fi

  if command -v jq >/dev/null 2>&1; then
    # shellcheck disable=SC2016 # jq variables and string interpolation are intentional
    printf '%s' "$json_text" | jq -r '
      def norm_sev:
        if type == "string" then ascii_upcase | gsub("^\\s+|\\s+$"; "") else "" end;
      def pow15:
        . as $x | ($x * $x) as $x2 | ($x2 * $x2) as $x4 | ($x4 * $x4) as $x8 | ($x8 * $x4 * $x2 * $x);
      def cvss_roundup:
        ((. * 100000 + 0.5) | floor) as $i |
        if ($i - (($i / 10000 | floor) * 10000)) == 0 then ($i / 100000)
        else ((($i / 10000) | floor) + 1) / 10 end;
      def cvss_v3_num($vec):
        ($vec | ascii_upcase | split("/")[1:] | reduce .[] as $p ({}; ($p | split(":")) as $kv | if ($kv | length) >= 2 then .[$kv[0]] = $kv[1] else . end)) as $m |
        ($m.S // "") as $s |
        if ($s != "U" and $s != "C") then empty
        else
          ({"N": 0.85, "A": 0.62, "L": 0.55, "P": 0.20}[$m.AV // ""]) as $av |
          ({"L": 0.77, "H": 0.44}[$m.AC // ""]) as $ac |
          ((if $s == "U" then {"N": 0.85, "L": 0.62, "H": 0.27} else {"N": 0.85, "L": 0.68, "H": 0.50} end)[$m.PR // ""]) as $pr |
          ({"N": 0.85, "R": 0.62}[$m.UI // ""]) as $ui |
          ({"H": 0.56, "L": 0.22, "N": 0.0}[$m.C // ""]) as $c |
          ({"H": 0.56, "L": 0.22, "N": 0.0}[$m.I // ""]) as $ci |
          ({"H": 0.56, "L": 0.22, "N": 0.0}[$m.A // ""]) as $ca |
          if ($av == null or $ac == null or $pr == null or $ui == null or $c == null or $ci == null or $ca == null) then empty
          else
            (1.0 - ((1.0 - $c) * (1.0 - $ci) * (1.0 - $ca))) as $impact_sub |
            (if $s == "U" then (6.42 * $impact_sub) else (7.52 * ($impact_sub - 0.029) - 3.25 * (($impact_sub - 0.02) | pow15)) end) as $imp |
            if $imp <= 0 then 0.0
            else
              (8.22 * $av * $ac * $pr * $ui) as $exp |
              (if $s == "U" then ($imp + $exp) else (1.08 * ($imp + $exp)) end) as $raw |
              ((if $raw > 10.0 then 10.0 else $raw end) | cvss_roundup)
            end
          end
        end;
      def cvss_num($val):
        if ($val | type) == "number" then $val
        elif ($val | type) == "string" then
          ($val | gsub("^\\s+|\\s+$"; "")) as $t |
          if ($t | test("^[0-9]+(\\.[0-9]+)?$")) then ($t | tonumber)
          elif ($t | ascii_upcase | test("^CVSS:3\\.[01]/")) then cvss_v3_num($t)
          else empty end
        else empty end;
      def cvss_sev($arr; $db_score):
        ([($arr[]? | cvss_num(.score?)), cvss_num($db_score)] | max) as $m |
        if $m == null then ""
        elif $m >= 9.0 then "CRITICAL"
        elif $m >= 7.0 then "HIGH"
        elif $m >= 4.0 then "MEDIUM"
        elif $m > 0 then "LOW"
        else "" end;
      def extract_sev($v):
        (($v.database_specific.severity? // "" | norm_sev) as $s1 |
         if $s1 != "" then $s1
         else ([$v.affected[]? | (.database_specific.severity? // .ecosystem_specific.severity? // empty)] | first // "" | norm_sev) as $s2 |
           if $s2 != "" then $s2
           else cvss_sev(($v.severity // []); ($v.database_specific.cvss.score? // null))
           end
         end);
      (.results // []) | to_entries[] | .key as $idx | (.value.vulns // [])[] |
      (.id // "" | tostring) as $vid |
      select($vid != "") |
      (if ($vid | startswith("MAL-")) then "CRITICAL" else extract_sev(.) end) as $sev |
      ((.summary // .details // "") | tostring | gsub("[\r\n\t]+"; " ") | gsub("\\|"; "/") | gsub("^ +| +$"; "") | .[0:180]) as $sum |
      (if ($sum == "" or $sev == "") then "1" else "0" end) as $need |
      ((.affected // [])[0].package.name? // "" | tostring) as $pkg |
      ((.affected // [])[0].package.ecosystem? // "" | tostring) as $eco |
      "\($idx)|\($vid)|\($sev)|\($need)|\($pkg)|\($eco)|\($sum)"
    ' 2>/dev/null || true
    return 0
  fi

  return 1
}

_safety_parse_osv_vuln() {
  local json_text="$1"
  if command -v python3 >/dev/null 2>&1; then
    printf '%s' "$json_text" | python3 -c '
import json, math, sys

def cvss_roundup(val):
    int_input = round(val * 100000)
    if (int_input % 10000) == 0:
        return int_input / 100000.0
    return (math.floor(int_input / 10000) + 1) / 10.0

def cvss_v3_score(vector):
    if not isinstance(vector, str):
        return None
    s = vector.strip().upper()
    if not (s.startswith("CVSS:3.0/") or s.startswith("CVSS:3.1/")):
        return None
    metrics = {}
    for part in s.split("/")[1:]:
        if ":" in part:
            k, v = part.split(":", 1)
            metrics[k] = v
    scope = metrics.get("S")
    if scope not in ("U", "C"):
        return None
    av_map = {"N": 0.85, "A": 0.62, "L": 0.55, "P": 0.20}
    ac_map = {"L": 0.77, "H": 0.44}
    pr_map = {"N": 0.85, "L": 0.62, "H": 0.27} if scope == "U" else {"N": 0.85, "L": 0.68, "H": 0.50}
    ui_map = {"N": 0.85, "R": 0.62}
    impact_map = {"H": 0.56, "L": 0.22, "N": 0.0}
    try:
        av = av_map[metrics["AV"]]
        ac = ac_map[metrics["AC"]]
        pr = pr_map[metrics["PR"]]
        ui = ui_map[metrics["UI"]]
        c = impact_map[metrics["C"]]
        i = impact_map[metrics["I"]]
        a = impact_map[metrics["A"]]
    except KeyError:
        return None
    impact_sub = 1.0 - ((1.0 - c) * (1.0 - i) * (1.0 - a))
    if scope == "U":
        impact = 6.42 * impact_sub
    else:
        impact = 7.52 * (impact_sub - 0.029) - 3.25 * ((impact_sub - 0.02) ** 15)
    if impact <= 0.0:
        return 0.0
    exploitability = 8.22 * av * ac * pr * ui
    raw = (impact + exploitability) if scope == "U" else (1.08 * (impact + exploitability))
    return cvss_roundup(min(raw, 10.0))

def cvss_to_sev(score):
    if isinstance(score, bool):
        return ""
    val = None
    if isinstance(score, (int, float)):
        val = float(score)
    elif isinstance(score, str):
        st = score.strip()
        if st.upper().startswith(("CVSS:3.0/", "CVSS:3.1/")):
            val = cvss_v3_score(st)
        else:
            try:
                val = float(st)
            except (TypeError, ValueError):
                val = None
    if val is None:
        return ""
    if val >= 9.0:
        return "CRITICAL"
    if val >= 7.0:
        return "HIGH"
    if val >= 4.0:
        return "MEDIUM"
    if val > 0.0:
        return "LOW"
    return ""

try:
    v = json.load(sys.stdin)
except Exception:
    sys.exit(0)
if not isinstance(v, dict):
    sys.exit(0)

sev = ""
db = v.get("database_specific")
if isinstance(db, dict):
    if db.get("severity"):
        sev = str(db.get("severity")).upper().strip()
    elif isinstance(db.get("cvss"), dict) and db["cvss"].get("score") is not None:
        sev = cvss_to_sev(db["cvss"].get("score"))
if not sev:
    for a in (v.get("affected") or []):
        if not isinstance(a, dict):
            continue
        for key in ("database_specific", "ecosystem_specific"):
            sub = a.get(key)
            if isinstance(sub, dict) and sub.get("severity"):
                sev = str(sub.get("severity")).upper().strip()
                break
        if sev:
            break
if not sev:
    order = {"": 0, "LOW": 1, "MEDIUM": 2, "MODERATE": 2, "HIGH": 3, "CRITICAL": 4}
    for sev_obj in (v.get("severity") or []):
        if isinstance(sev_obj, dict):
            s = cvss_to_sev(sev_obj.get("score"))
            if order.get(s, 0) > order.get(sev, 0):
                sev = s

raw_sum = str(v.get("summary") or v.get("details") or "")
summary = " ".join(raw_sum.replace("|", "/").split())[:180].strip()
aff_pkg = ""
aff_eco = ""
for a in (v.get("affected") or []):
    if not isinstance(a, dict):
        continue
    p = a.get("package") or {}
    if isinstance(p, dict) and p.get("name"):
        aff_pkg = str(p.get("name"))
        aff_eco = str(p.get("ecosystem") or "")
        break
print(f"{sev}|{aff_pkg}|{aff_eco}|{summary}")
' 2>/dev/null || true
    return 0
  fi

  if command -v jq >/dev/null 2>&1; then
    # shellcheck disable=SC2016 # jq variables and string interpolation are intentional
    printf '%s' "$json_text" | jq -r '
      def norm_sev:
        if type == "string" then ascii_upcase | gsub("^\\s+|\\s+$"; "") else "" end;
      def pow15:
        . as $x | ($x * $x) as $x2 | ($x2 * $x2) as $x4 | ($x4 * $x4) as $x8 | ($x8 * $x4 * $x2 * $x);
      def cvss_roundup:
        ((. * 100000 + 0.5) | floor) as $i |
        if ($i - (($i / 10000 | floor) * 10000)) == 0 then ($i / 100000)
        else ((($i / 10000) | floor) + 1) / 10 end;
      def cvss_v3_num($vec):
        ($vec | ascii_upcase | split("/")[1:] | reduce .[] as $p ({}; ($p | split(":")) as $kv | if ($kv | length) >= 2 then .[$kv[0]] = $kv[1] else . end)) as $m |
        ($m.S // "") as $s |
        if ($s != "U" and $s != "C") then empty
        else
          ({"N": 0.85, "A": 0.62, "L": 0.55, "P": 0.20}[$m.AV // ""]) as $av |
          ({"L": 0.77, "H": 0.44}[$m.AC // ""]) as $ac |
          ((if $s == "U" then {"N": 0.85, "L": 0.62, "H": 0.27} else {"N": 0.85, "L": 0.68, "H": 0.50} end)[$m.PR // ""]) as $pr |
          ({"N": 0.85, "R": 0.62}[$m.UI // ""]) as $ui |
          ({"H": 0.56, "L": 0.22, "N": 0.0}[$m.C // ""]) as $c |
          ({"H": 0.56, "L": 0.22, "N": 0.0}[$m.I // ""]) as $ci |
          ({"H": 0.56, "L": 0.22, "N": 0.0}[$m.A // ""]) as $ca |
          if ($av == null or $ac == null or $pr == null or $ui == null or $c == null or $ci == null or $ca == null) then empty
          else
            (1.0 - ((1.0 - $c) * (1.0 - $ci) * (1.0 - $ca))) as $impact_sub |
            (if $s == "U" then (6.42 * $impact_sub) else (7.52 * ($impact_sub - 0.029) - 3.25 * (($impact_sub - 0.02) | pow15)) end) as $imp |
            if $imp <= 0 then 0.0
            else
              (8.22 * $av * $ac * $pr * $ui) as $exp |
              (if $s == "U" then ($imp + $exp) else (1.08 * ($imp + $exp)) end) as $raw |
              ((if $raw > 10.0 then 10.0 else $raw end) | cvss_roundup)
            end
          end
        end;
      def cvss_num($val):
        if ($val | type) == "number" then $val
        elif ($val | type) == "string" then
          ($val | gsub("^\\s+|\\s+$"; "")) as $t |
          if ($t | test("^[0-9]+(\\.[0-9]+)?$")) then ($t | tonumber)
          elif ($t | ascii_upcase | test("^CVSS:3\\.[01]/")) then cvss_v3_num($t)
          else empty end
        else empty end;
      def cvss_sev($arr; $db_score):
        ([($arr[]? | cvss_num(.score?)), cvss_num($db_score)] | max) as $m |
        if $m == null then ""
        elif $m >= 9.0 then "CRITICAL"
        elif $m >= 7.0 then "HIGH"
        elif $m >= 4.0 then "MEDIUM"
        elif $m > 0 then "LOW"
        else "" end;
      ((.database_specific.severity? // "" | norm_sev) as $s1 |
       if $s1 != "" then $s1
       else ([.affected[]? | (.database_specific.severity? // .ecosystem_specific.severity? // empty)] | first // "" | norm_sev) as $s2 |
         if $s2 != "" then $s2
         else cvss_sev((.severity // []); (.database_specific.cvss.score? // null))
         end
       end) as $sev |
      ((.summary // .details // "") | tostring | gsub("[\r\n\t]+"; " ") | gsub("\\|"; "/") | gsub("^ +| +$"; "") | .[0:180]) as $sum |
      ((.affected // [])[0].package.name? // "" | tostring) as $pkg |
      ((.affected // [])[0].package.ecosystem? // "" | tostring) as $eco |
      "\($sev)|\($pkg)|\($eco)|\($sum)"
    ' 2>/dev/null || true
    return 0
  fi

  return 1
}

scan_osv_packages() {
  local payload="" i max_q=150 max_hydrate=15 response="" parsed=""
  local idx vid sev needs_hydrate aff_pkg aff_eco summary pkg mgr ver kind rcmd acmd found=0 is_mal=0
  local m_eco m_mgr m_pkg m_ver vuln_json hydrated_line h_sev h_pkg h_eco h_sum
  local cache_i cache_hit=0 hydrated_count=0
  local -a cache_id_list=() cache_sev_list=() cache_pkg_list=() cache_eco_list=() cache_sum_list=()

  if [ "${UPDATE_ALL_SECURITY_SCAN:-1}" = 0 ]; then
    skip_step "safety coach: OSV package scan" "disabled via UPDATE_ALL_SECURITY_SCAN=0"
    return 0
  fi

  if [ "${UPDATE_ALL_DRY_RUN:-0}" = 1 ] && [ -z "${UPDATE_ALL_OSV_MOCK_FILE:-}" ]; then
    show_cmd curl -fsS --max-time 8 -H "Content-Type: application/json" https://api.osv.dev/v1/querybatch
    track "safety coach: OSV package scan" 0 "" "" "dry-run preview (sends only package name, ecosystem, and version)"
    return 0
  fi

  if ! command -v python3 >/dev/null 2>&1 && ! command -v jq >/dev/null 2>&1; then
    skip_step "safety coach: OSV package scan" "OSV response parser requires python3 or jq"
    return 0
  fi

  if [ -n "${UPDATE_ALL_OSV_MOCK_FILE:-}" ] && [ -r "$UPDATE_ALL_OSV_MOCK_FILE" ]; then
    _ua_osv_eco=()
    _ua_osv_mgr=()
    _ua_osv_pkg=()
    _ua_osv_ver=()
    if [ -n "${UPDATE_ALL_OSV_TUPLES_MOCK_FILE:-}" ] && [ -r "$UPDATE_ALL_OSV_TUPLES_MOCK_FILE" ]; then
      while IFS='|' read -r m_eco m_mgr m_pkg m_ver; do
        [ -n "$m_pkg" ] || continue
        _ua_osv_eco+=("$m_eco")
        _ua_osv_mgr+=("$m_mgr")
        _ua_osv_pkg+=("$m_pkg")
        _ua_osv_ver+=("$m_ver")
      done < "$UPDATE_ALL_OSV_TUPLES_MOCK_FILE"
    fi
    response="$(cat "$UPDATE_ALL_OSV_MOCK_FILE")"
  else
    _safety_collect_osv_tuples
    if ! command -v curl >/dev/null 2>&1; then
      skip_step "safety coach: OSV package scan" "curl not installed"
      return 0
    fi
    if [ "${#_ua_osv_pkg[@]}" -eq 0 ]; then
      track "safety coach: OSV package scan" 0 "" "" "no global packages discovered to query"
      return 0
    fi

    payload='{"queries":['
    for ((i = 0; i < ${#_ua_osv_pkg[@]} && i < max_q; i++)); do
      [ "$i" -gt 0 ] && payload="${payload},"
      payload="${payload}{\"package\":{\"name\":\"$(_safety_json_escape "${_ua_osv_pkg[$i]}")\",\"ecosystem\":\"$(_safety_json_escape "${_ua_osv_eco[$i]}")\"},\"version\":\"$(_safety_json_escape "${_ua_osv_ver[$i]}")\"}"
    done
    payload="${payload}]}"

    if ! response="$(curl -fsS --max-time 8 -H 'Content-Type: application/json' -d "$payload" 'https://api.osv.dev/v1/querybatch' 2>/dev/null)"; then
      skip_step "safety coach: OSV package scan" "offline or api.osv.dev unreachable; skipped safely"
      return 0
    fi
  fi

  parsed="$(_safety_parse_osv_batch "$response")"
  while IFS='|' read -r idx vid sev needs_hydrate aff_pkg aff_eco summary; do
    [ -n "$vid" ] || continue
    if ! _safety_valid_osv_id "$vid"; then
      continue
    fi

    if [ "$needs_hydrate" = "1" ] && { [ -z "${UPDATE_ALL_OSV_MOCK_FILE:-}" ] || [ -n "${UPDATE_ALL_OSV_VULN_MOCK_DIR:-}" ]; }; then
      cache_hit=0
      h_sev=""
      h_pkg=""
      h_eco=""
      h_sum=""
      for ((cache_i = 0; cache_i < ${#cache_id_list[@]}; cache_i++)); do
        if [ "${cache_id_list[$cache_i]}" = "$vid" ]; then
          h_sev="${cache_sev_list[$cache_i]}"
          h_pkg="${cache_pkg_list[$cache_i]}"
          h_eco="${cache_eco_list[$cache_i]}"
          h_sum="${cache_sum_list[$cache_i]}"
          cache_hit=1
          break
        fi
      done

      if [ "$cache_hit" -eq 0 ] && [ "$hydrated_count" -lt "$max_hydrate" ]; then
        hydrated_count=$((hydrated_count + 1))
        vuln_json=""
        if [ -n "${UPDATE_ALL_OSV_VULN_MOCK_DIR:-}" ] && [ -r "${UPDATE_ALL_OSV_VULN_MOCK_DIR}/${vid}.json" ]; then
          vuln_json="$(cat "${UPDATE_ALL_OSV_VULN_MOCK_DIR}/${vid}.json")"
        elif [ -z "${UPDATE_ALL_OSV_MOCK_FILE:-}" ] && command -v curl >/dev/null 2>&1; then
          vuln_json="$(curl -fsS --max-time 4 "https://api.osv.dev/v1/vulns/${vid}" 2>/dev/null || true)"
        fi
        if [ -n "$vuln_json" ]; then
          hydrated_line="$(_safety_parse_osv_vuln "$vuln_json")"
          IFS='|' read -r h_sev h_pkg h_eco h_sum <<< "$hydrated_line"
        fi
        cache_id_list+=("$vid")
        cache_sev_list+=("$h_sev")
        cache_pkg_list+=("$h_pkg")
        cache_eco_list+=("$h_eco")
        cache_sum_list+=("$h_sum")
      fi

      [ -n "$sev" ] || sev="$h_sev"
      [ -n "$aff_pkg" ] || aff_pkg="$h_pkg"
      [ -n "$aff_eco" ] || aff_eco="$h_eco"
      [ -n "$summary" ] || summary="$h_sum"
    fi

    is_mal=0
    kind="ADVISORY"
    case "$vid" in
      MAL-*)
        is_mal=1
        kind="MALICIOUS"
        sev="CRITICAL"
        [ -n "$summary" ] || summary="OpenSSF Malicious Package match reported by OSV."
        ;;
      GHSA-*|CVE-*|PYSEC-*|RUSTSEC-*)
        case "$sev" in
          CRITICAL|HIGH) ;;
          LOW|MODERATE|MEDIUM) continue ;;
          "") sev="WARN" ;;
          *) continue ;;
        esac
        [ -n "$summary" ] || summary="Security advisory reported by OSV."
        ;;
      *)
        case "$sev" in
          CRITICAL|HIGH) ;;
          *) continue ;;
        esac
        [ -n "$summary" ] || summary="Security advisory reported by OSV."
        ;;
    esac

    found=$((found + 1))
    pkg=""
    mgr=""
    ver=""
    if [ -n "$idx" ] && [ "$idx" -ge 0 ] && [ "$idx" -lt "${#_ua_osv_pkg[@]}" ]; then
      pkg="${_ua_osv_pkg[$idx]}"
      mgr="${_ua_osv_mgr[$idx]}"
      ver="${_ua_osv_ver[$idx]}"
    fi
    [ -n "$pkg" ] || pkg="${aff_pkg:-unknown-package}"
    [ -n "$mgr" ] || mgr="${aff_eco:-npm}"

    _safety_osv_remedy_for "$mgr" "$pkg" "$is_mal" rcmd acmd
    if [ "$is_mal" = 1 ]; then
      add_security_finding "$kind" "$sev" "${pkg}${ver:+@${ver}} (${mgr})" "$vid" \
        "OpenSSF flagged this package as malicious: ${summary}" \
        "Uninstall this package immediately and rotate any credentials exposed in its environment." \
        "$rcmd" "$acmd" "destructive" "" "source=osv.dev; untrusted_external_summary=true"
    elif [ "$sev" = "WARN" ]; then
      add_security_finding "$kind" "$sev" "${pkg}${ver:+@${ver}} (${mgr})" "$vid" \
        "Security advisory (severity unrated in OSV): ${summary}" \
        "Review this advisory and upgrade to a patched version or remove the package if unused." \
        "$rcmd" "$acmd" "advisory" "" "source=osv.dev; untrusted_external_summary=true"
    else
      add_security_finding "$kind" "$sev" "${pkg}${ver:+@${ver}} (${mgr})" "$vid" \
        "High-severity security advisory: ${summary}" \
        "Upgrade to a patched version or remove the package if unused." \
        "$rcmd" "$acmd" "advisory" "" "source=osv.dev; untrusted_external_summary=true"
    fi
  done <<< "$parsed"

  if [ "$found" -eq 0 ]; then
    track "safety coach: OSV package scan" 0 "" "" "checked ${#_ua_osv_pkg[@]} global package(s); no MAL-* or critical/high advisories found"
  else
    track "safety coach: OSV package scan" 0 "" "" "found ${found} package security finding(s) — guided walkthrough will appear after receipt"
  fi
}

_safety_is_loopback_addr() {
  local addr="$1"
  case "$addr" in
    127.*|::1|'[::1]'|localhost|*%lo) return 0 ;;
    *) return 1 ;;
  esac
}

_safety_collect_vpn_ips() {
  local line ifname ip_cidr ip_only ips="|"
  [ -z "${UPDATE_ALL_PORTS_MOCK_FILE:-}" ] || { printf '%s' "$ips"; return 0; }
  command -v ip >/dev/null 2>&1 || { printf '%s' "$ips"; return 0; }
  while IFS= read -r line; do
    ifname="$(printf '%s\n' "$line" | awk '{print $2}')"
    case "$ifname" in
      tailscale*|wg*|zt*|tun*|utun*|nebula*|cscotun*)
        ip_cidr="$(printf '%s\n' "$line" | awk '{print $4}')"
        ip_only="${ip_cidr%%/*}"
        [ -n "$ip_only" ] && ips="${ips}${ip_only}|"
        ;;
    esac
  done < <(ip -o addr show 2>/dev/null || true)
  printf '%s' "$ips"
}

_safety_classify_bind_addr() {
  local raw="$1" vpn_ips="${2:-}" clean iface="" o1 o2 rest
  clean="${raw#\[}"
  clean="${clean%\]}"
  case "$clean" in
    *%*)
      iface="${clean#*%}"
      clean="${clean%%%*}"
      ;;
  esac

  case "$iface" in
    lo)
      printf 'loopback'
      return 0
      ;;
    tailscale*|wg*|zt*|tun*|utun*|nebula*)
      case "$clean" in
        fe80:*|FE80:*|ff*|FF*) printf 'multicast_or_linklocal'; return 0 ;;
      esac
      printf 'tailnet'
      return 0
      ;;
  esac

  if [ -n "$vpn_ips" ] && [ -n "$clean" ]; then
    case "$vpn_ips" in
      *"|${clean}|"*)
        case "$clean" in
          fe80:*|FE80:*) printf 'multicast_or_linklocal'; return 0 ;;
        esac
        printf 'tailnet'
        return 0
        ;;
    esac
  fi

  case "$clean" in
    127.*|::1|localhost)
      printf 'loopback'
      return 0
      ;;
    0.0.0.0|'*')
      printf 'wildcard_v4'
      return 0
      ;;
    ::|'')
      printf 'wildcard_v6'
      return 0
      ;;
    ff*|FF*|fe80:*|FE80:*)
      printf 'multicast_or_linklocal'
      return 0
      ;;
    fd7a:115c:a1e0:*|FD7A:115C:A1E0:*)
      printf 'tailnet'
      return 0
      ;;
    fc*|FC*|fd*|FD*)
      printf 'lan'
      return 0
      ;;
  esac

  case "$clean" in
    *.*.*.*)
      o1="${clean%%.*}"
      rest="${clean#*.}"
      o2="${rest%%.*}"
      if [ -z "$o1" ] || [ -z "$o2" ]; then
        printf 'public'
        return 0
      fi
      case "$o1:$o2" in
        *[!0-9:]*) printf 'public'; return 0 ;;
      esac
      if [ "$o1" -ge 224 ] && [ "$o1" -le 255 ]; then
        printf 'multicast_or_linklocal'
        return 0
      elif [ "$o1" -eq 169 ] && [ "$o2" -eq 254 ]; then
        printf 'multicast_or_linklocal'
        return 0
      elif [ "$o1" -eq 100 ] && [ "$o2" -ge 64 ] && [ "$o2" -le 127 ]; then
        printf 'tailnet'
        return 0
      elif [ "$o1" -eq 10 ]; then
        printf 'lan'
        return 0
      elif [ "$o1" -eq 172 ] && [ "$o2" -ge 16 ] && [ "$o2" -le 31 ]; then
        printf 'lan'
        return 0
      elif [ "$o1" -eq 192 ] && [ "$o2" -eq 168 ]; then
        printf 'lan'
        return 0
      fi
      ;;
  esac

  printf 'public'
}

_safety_describe_bind_addr() {
  local raw="$1" scope="${2:-}"
  [ -n "$scope" ] || scope="$(_safety_classify_bind_addr "$raw" "")"
  case "$scope" in
    wildcard_v4) printf 'all interfaces (0.0.0.0)' ;;
    wildcard_v6) printf 'all IPv6 interfaces (::)' ;;
    tailnet)     printf 'private VPN/tailnet interface' ;;
    lan)         printf 'LAN interface' ;;
    multicast_or_linklocal) printf 'multicast/link-local address' ;;
    loopback)    printf 'localhost (127.0.0.1)' ;;
    *)           printf 'non-loopback interface' ;;
  esac
}

_safety_firewall_probe() {
  local out=""
  _ua_fw_state="unknown"
  _ua_fw_note="firewall status not readable without sudo"

  if [ -n "${UPDATE_ALL_FIREWALL_MOCK_STATE:-}" ]; then
    case "$UPDATE_ALL_FIREWALL_MOCK_STATE" in
      ufw-active)
        _ua_fw_state="active"
        _ua_fw_note="ufw (Status: active)"
        return 0
        ;;
      ufw-inactive)
        _ua_fw_state="inactive"
        _ua_fw_note="ufw (Status: inactive)"
        return 0
        ;;
      firewalld-running)
        _ua_fw_state="active"
        _ua_fw_note="firewalld (running)"
        return 0
        ;;
      firewalld-inactive)
        _ua_fw_state="inactive"
        _ua_fw_note="firewalld (not running)"
        return 0
        ;;
    esac
  fi

  if command -v ufw >/dev/null 2>&1; then
    out="$(ufw status 2>/dev/null | sed -n '1p' || true)"
    if [ -z "$out" ] && command -v sudo >/dev/null 2>&1; then
      out="$(sudo -n ufw status 2>/dev/null | sed -n '1p' || true)"
    fi
    if [ -n "$out" ]; then
      _ua_fw_note="ufw (${out})"
      case "$out" in
        *[Ii]nactive*) _ua_fw_state="inactive" ;;
        *[Aa]ctive*)   _ua_fw_state="active" ;;
        *)             _ua_fw_state="unknown" ;;
      esac
      return 0
    fi
    if command -v systemctl >/dev/null 2>&1; then
      out="$(systemctl is-active ufw 2>/dev/null || true)"
      if [ -n "$out" ]; then
        _ua_fw_note="ufw service (${out})"
        case "$out" in
          active)   _ua_fw_state="active" ;;
          inactive|dead|failed) _ua_fw_state="inactive" ;;
          *)        _ua_fw_state="unknown" ;;
        esac
        return 0
      fi
    fi
  elif command -v firewall-cmd >/dev/null 2>&1; then
    out="$(firewall-cmd --state 2>/dev/null || true)"
    if [ -n "$out" ]; then
      _ua_fw_note="firewalld (${out})"
      case "$out" in
        running) _ua_fw_state="active" ;;
        *)       _ua_fw_state="inactive" ;;
      esac
      return 0
    fi
  fi
}

_safety_firewall_posture() {
  _safety_firewall_probe
  printf '%s' "$_ua_fw_note"
}

_safety_resolve_proc_context() {
  local proc="$1" pid="$2" proto="$3" port="$4"
  local unit="" cmd_hint="" svc=""

  if [ -z "${UPDATE_ALL_PORTS_MOCK_FILE:-}" ] && [ -n "$pid" ]; then
    case "$pid" in
      *[!0-9]*) pid="" ;;
    esac
    if [ -n "$pid" ] && [ -r "/proc/${pid}/cgroup" ]; then
      unit="$(sed -nE 's|.*/([^/]+\.service)$|\1|p' "/proc/${pid}/cgroup" 2>/dev/null | sed -n '1p' || true)"
      unit="${unit%.service}"
    fi
    if [ -z "$unit" ] && [ -n "$pid" ] && [ -r "/proc/${pid}/cmdline" ]; then
      cmd_hint="$(tr '\000' ' ' < "/proc/${pid}/cmdline" 2>/dev/null | awk '{print $1, $2}' | head -c 90 || true)"
      case "$cmd_hint" in
        *wsdd*) unit="wsdd" ;;
        *llamacpp-private-proxy*) unit="llamacpp-private-proxy" ;;
        *hermes*) unit="hermes-gateway" ;;
        *ollama*) unit="ollama" ;;
        *vllm*) unit="vllm" ;;
        *open-webui*) unit="open-webui" ;;
      esac
    fi
  fi

  if [ "$proc" = "unknown" ] && [ -z "$unit" ]; then
    case "${proto}:${port}" in
      tcp:22)
        if [ -z "${UPDATE_ALL_PORTS_MOCK_FILE:-}" ] && command -v systemctl >/dev/null 2>&1; then
          for svc in ssh sshd; do
            if [ "$(systemctl is-active "$svc" 2>/dev/null || true)" = "active" ]; then
              unit="$svc"
              break
            fi
          done
        fi
        [ -n "$unit" ] || unit="sshd"
        ;;
      tcp:445|tcp:139) unit="smbd" ;;
      udp:5353)        unit="avahi-daemon" ;;
      udp:41641)       unit="tailscaled" ;;
      udp:51820)       unit="wireguard" ;;
      tcp:631)         unit="cupsd" ;;
    esac
  fi

  printf '%s' "$unit"
}

_safety_is_ai_service_listener() {
  local proc="$1" unit="$2" port="$3" combined lower
  combined="${proc} ${unit}"
  lower="$(printf '%s' "$combined" | tr '[:upper:]' '[:lower:]')"
  case "$lower" in
    *hermes*|*openclaw*|*ollama*|*llama-server*|*llamacpp*|*vllm*|*litellm*|*open-webui*|*openwebui*|*mcporter*|*mcp-server*|*mcp_*|*qdrant*|*chromadb*|*chroma*|*comfyui*|*localai*|*lmstudio*|*koboldcpp*|*text-generation*|*flowise*|*langflow*|*n8n*|*autogpt*)
      return 0
      ;;
  esac
  case "$port" in
    11434|1234|6333|8188|16901|16902)
      return 0
      ;;
  esac
  return 1
}

scan_public_ports() {
  local raw="" fw_note parsed="" seen="|" proto addr port proc pid bind_scope bind_desc key
  local found=0 suppressed_count=0 proto_up unit proc_disp allow_key_short allow_key_proc
  local use_firewalld=0 fw_remedy_desc="" fw_remedy_cmd="" alt_cmd=""
  local vpn_ips="" wildcard_exposed=0 samba_reported=0 samba_ports=""

  if [ "${UPDATE_ALL_SECURITY_SCAN:-1}" = 0 ]; then
    skip_step "safety coach: open ports" "disabled via UPDATE_ALL_SECURITY_SCAN=0"
    return 0
  fi

  safety_allowlist_load

  if [ -n "${UPDATE_ALL_PORTS_MOCK_FILE:-}" ] && [ -r "$UPDATE_ALL_PORTS_MOCK_FILE" ]; then
    raw="$(cat "$UPDATE_ALL_PORTS_MOCK_FILE")"
  elif [ "${UPDATE_ALL_DRY_RUN:-0}" = 1 ]; then
    show_cmd ss -tulnpH
    track "safety coach: open ports" 0 "" "" "dry-run preview (read-only local listener check)"
    return 0
  elif command -v ss >/dev/null 2>&1; then
    raw="$(ss -tulnpH 2>/dev/null || ss -tulnH 2>/dev/null || true)"
  elif command -v netstat >/dev/null 2>&1; then
    raw="$(netstat -tulnp 2>/dev/null || netstat -tuln 2>/dev/null || true)"
  else
    skip_step "safety coach: open ports" "ss and netstat not installed"
    return 0
  fi

  _safety_firewall_probe
  fw_note="$_ua_fw_note"
  if ! command -v ufw >/dev/null 2>&1 && command -v firewall-cmd >/dev/null 2>&1; then
    use_firewalld=1
  fi
  if [ "${UPDATE_ALL_FIREWALL_MOCK_STATE:-}" = "firewalld-running" ] || [ "${UPDATE_ALL_FIREWALL_MOCK_STATE:-}" = "firewalld-inactive" ]; then
    use_firewalld=1
  fi

  vpn_ips="$(_safety_collect_vpn_ips)"

  parsed="$(printf '%s\n' "$raw" | awk '
    /^[[:space:]]*(tcp|udp|tcp6|udp6)[[:space:]]/ {
      proto = $1
      sub(/6$/, "", proto)
      state = ""
      local_col = ""
      # ss -tulnpH: Netid State Recv-Q Send-Q Local_Address:Port Peer_Address:Port [Process]
      # netstat -tulnp: Proto Recv-Q Send-Q Local_Address Foreign_Address [State] [PID/Program]
      if ($2 ~ /^(LISTEN|UNCONN|ESTAB|TIME-WAIT)$/) {
        state = $2
        local_col = $5
      } else {
        local_col = $4
      }
      if (local_col == "" || local_col !~ /:/) next
      n = split(local_col, parts, ":")
      port = parts[n]
      if (port !~ /^[0-9]+$/) next
      addr = substr(local_col, 1, length(local_col) - length(port) - 1)
      proc = "unknown"
      pid = ""
      if (match($0, /users:\(\("[^"]+"/)) {
        proc = substr($0, RSTART + 9, RLENGTH - 10)
      }
      if (match($0, /pid=[0-9]+/)) {
        pid = substr($0, RSTART + 4, RLENGTH - 4)
      }
      if (proc == "unknown" && $NF ~ /^[0-9]+\//) {
        proc = $NF
        pid = $NF
        sub(/\/.*$/, "", pid)
        sub(/^[0-9]+\//, "", proc)
        sub(/:$/, "", proc)
      }
      printf "%s|%s|%s|%s|%s|%s\n", proto, state, addr, port, proc, pid
    }
  ')"

  while IFS='|' read -r proto state addr port proc pid; do
    [ -n "$proto" ] && [ -n "$port" ] || continue
    if _safety_is_loopback_addr "$addr"; then
      continue
    fi

    bind_scope="$(_safety_classify_bind_addr "$addr" "$vpn_ips")"
    if [ "$bind_scope" = "loopback" ]; then
      continue
    fi

    unit="$(_safety_resolve_proc_context "$proc" "$pid" "$proto" "$port")"
    if [ -n "$unit" ] && [ "$proc" = "unknown" ]; then
      proc="$unit"
    fi

    # 1. Multicast & link-local addresses (mDNS, SSDP, WS-Discovery) are never exposed TCP servers
    if [ "$bind_scope" = "multicast_or_linklocal" ]; then
      add_suppressed_finding "multicast-or-linklocal" "${proc} (${proto}/${port})" "Multicast/link-local discovery socket (${addr}); not a public service"
      suppressed_count=$((suppressed_count + 1))
      continue
    fi

    # 2. Ephemeral UDP sockets (>= 32768) from browsers/WebRTC/discovery clients
    if [ "$proto" = "udp" ] && [ "$port" -ge 32768 ]; then
      add_suppressed_finding "ephemeral-udp" "${proc} (udp/${port})" "Ephemeral UDP socket (port >= 32768); blocking random UDP ports breaks apps/WebRTC"
      suppressed_count=$((suppressed_count + 1))
      continue
    fi

    # 3. Known benign OS / LAN discovery / encrypted VPN tunnel UDP ports
    if [ "$proto" = "udp" ]; then
      case "$port" in
        5353)
          add_suppressed_finding "benign-discovery" "${proc} (udp/5353)" "mDNS/Avahi local network discovery; blocking breaks local device resolution"
          suppressed_count=$((suppressed_count + 1))
          continue
          ;;
        3702)
          add_suppressed_finding "benign-discovery" "${proc} (udp/3702)" "WS-Discovery (wsdd) for LAN file share visibility"
          suppressed_count=$((suppressed_count + 1))
          continue
          ;;
        41641|51820)
          add_suppressed_finding "vpn-transport" "${proc} (udp/${port})" "Encrypted VPN mesh transport (Tailscale/WireGuard); blocking breaks VPN connectivity"
          suppressed_count=$((suppressed_count + 1))
          continue
          ;;
        67|68|123|137|138|546|547)
          add_suppressed_finding "os-network-infra" "${proc} (udp/${port})" "Standard OS networking daemon (DHCP/NTP/NetBIOS)"
          suppressed_count=$((suppressed_count + 1))
          continue
          ;;
      esac
    fi

    # 4. Listeners bound EXCLUSIVELY to a private VPN / tailnet interface (RFC 6598 CGNAT, tailscale0, wg*)
    if [ "$bind_scope" = "tailnet" ]; then
      key="tailnet:${proto}:${port}:${proc}"
      case "$seen" in
        *"|${key}|"*) continue ;;
      esac
      seen="${seen}${key}|"
      add_suppressed_finding "tailnet-only" "${proc} (${proto}/${port})" "Bound exclusively to authenticated private VPN/tailnet interface (not LAN/public)"
      suppressed_count=$((suppressed_count + 1))
      continue
    fi

    key="${proto}:${port}:${proc}"
    case "$seen" in
      *"|${key}|"*) continue ;;
    esac
    seen="${seen}${key}|"

    # 5. User allowlist check
    allow_key_short="port:${proto}:${port}"
    allow_key_proc="port:${proto}:${port}:${unit:-$proc}"
    if safety_allowlist_has "$allow_key_short" || safety_allowlist_has "$allow_key_proc"; then
      add_suppressed_finding "allowlisted-port" "${proc} (${proto}/${port})" "Trusted by local safety allowlist"
      suppressed_count=$((suppressed_count + 1))
      continue
    fi

    # 6. Protected remote-access daemon: SSH (tcp/22) — NEVER suggest sudo ufw deny 22/tcp!
    if [ "$proto" = "tcp" ] && [ "$port" -eq 22 ]; then
      add_suppressed_finding "protected-remote-access" "${proc} (tcp/22)" "SSH remote access daemon; Safety Coach never recommends blocking port 22 to prevent lockout (SSH config audited separately)"
      suppressed_count=$((suppressed_count + 1))
      continue
    fi

    # 7. Protected LAN file sharing: Samba (tcp/445 & tcp/139) — consolidate and NEVER suggest blind ufw deny as [1]!
    if [ "$proto" = "tcp" ] && { [ "$port" -eq 445 ] || [ "$port" -eq 139 ]; }; then
      if safety_allowlist_has "port:tcp:445" || safety_allowlist_has "port:tcp:139"; then
        add_suppressed_finding "allowlisted-port" "smbd (${proto}/${port})" "Trusted by local safety allowlist (Samba LAN file sharing)"
        suppressed_count=$((suppressed_count + 1))
        continue
      fi
      if [ "$samba_reported" -eq 0 ]; then
        samba_reported=1
        samba_ports="tcp/445, tcp/139"
        wildcard_exposed=$((wildcard_exposed + 1))
        found=$((found + 1))
        bind_desc="$(_safety_describe_bind_addr "$addr" "$bind_scope")"
        add_security_finding \
          "LAN FILE SHARING" \
          "WARN" \
          "smbd (${samba_ports} on ${bind_desc})" \
          "PORT-TCP-SMB" \
          "Samba file sharing (ports 445/139) is listening on ${bind_desc}. Firewall check: ${fw_note}. Safety Coach will not suggest a blind firewall block because that breaks LAN Windows/Mac file sharing." \
          "Inspect active Samba shares with testparm, or press [a] to allowlist port:tcp:445 if LAN file sharing is intentional. Restrict interfaces in /etc/samba/smb.conf if you only want tailnet/LAN access." \
          "ss -tulnpH sport = :445" \
          "testparm -s" \
          "lockout_risk" \
          "port:tcp:445" \
          "bind=${bind_scope}; unit=smbd"
      else
        add_suppressed_finding "consolidated-samba" "smbd (${proto}/${port})" "Grouped under PORT-TCP-SMB finding"
        suppressed_count=$((suppressed_count + 1))
      fi
      continue
    fi

    found=$((found + 1))
    bind_desc="$(_safety_describe_bind_addr "$addr" "$bind_scope")"
    proto_up="$(printf '%s' "$proto" | tr '[:lower:]' '[:upper:]')"
    proc_disp="$proc"
    if [ -n "$unit" ] && [ "$unit" != "$proc" ]; then
      proc_disp="${proc} [${unit}]"
    fi
    if [ "$bind_scope" = "wildcard_v4" ] || [ "$bind_scope" = "wildcard_v6" ] || [ "$bind_scope" = "public" ]; then
      wildcard_exposed=$((wildcard_exposed + 1))
    fi

    alt_cmd="ss -tulnpH sport = :${port}"
    if [ -n "$unit" ] && [ -z "${UPDATE_ALL_PORTS_MOCK_FILE:-}" ] && command -v systemctl >/dev/null 2>&1; then
      if systemctl --user status "${unit}.service" >/dev/null 2>&1; then
        alt_cmd="systemctl --user status ${unit}.service"
      fi
    fi

    # 8. AI Agent / Local LLM / MCP endpoint exposed on non-loopback non-tailnet interface!
    if _safety_is_ai_service_listener "$proc" "$unit" "$port"; then
      fw_remedy_desc="Rebind '${proc_disp}' to 127.0.0.1 or your private tailnet IP so LAN devices and browser DNS-rebinding cannot reach this local AI service. Do not blindly block with ufw while firewall is inactive."
      fw_remedy_cmd="$alt_cmd"
      add_security_finding \
        "AI EXPOSED ENDPOINT" \
        "HIGH" \
        "${proc_disp} (${proto}/${port} on ${bind_desc})" \
        "AI-EXPOSED-${proto_up}-${port}" \
        "Local AI service '${proc_disp}' is listening on ${bind_desc} port ${port}/${proto} (not localhost or tailnet-only). Firewall check: ${fw_note}. Exposed local AI/agent ports are a high-value LAN and DNS-rebinding attack surface." \
        "$fw_remedy_desc" \
        "$fw_remedy_cmd" \
        "ss -tulnpH sport = :${port}" \
        "config_rebind" \
        "$allow_key_short" \
        "bind=${bind_scope}; proc=${proc}; unit=${unit:-none}; fw=${_ua_fw_state}"
      continue
    fi

    # 9. General non-loopback exposed listener (respect firewall active vs inactive!)
    if [ "$_ua_fw_state" = "inactive" ]; then
      fw_remedy_desc="Firewall is inactive, so ufw deny would have no immediate effect and could create surprise rules later. Inspect '${proc_disp}' and rebind it to 127.0.0.1 or a private VPN interface."
      fw_remedy_cmd="$alt_cmd"
      add_security_finding \
        "EXPOSED PORT" \
        "WARN" \
        "${proc_disp} (${proto}/${port} on ${bind_desc})" \
        "PORT-${proto_up}-${port}" \
        "Process '${proc_disp}' is listening on ${bind_desc} port ${port}/${proto} instead of localhost-only. Firewall check: ${fw_note}." \
        "$fw_remedy_desc" \
        "$fw_remedy_cmd" \
        "ss -tulnpH sport = :${port}" \
        "config_rebind" \
        "$allow_key_short" \
        "bind=${bind_scope}; proc=${proc}; unit=${unit:-none}; fw=${_ua_fw_state}"
    elif [ "$use_firewalld" -eq 1 ]; then
      fw_remedy_desc="Rebind '${proc_disp}' to 127.0.0.1 in its config if only local access is needed, or close port ${port}/${proto} in firewalld and reload."
      fw_remedy_cmd="sudo firewall-cmd --permanent --remove-port=${port}/${proto} && sudo firewall-cmd --reload"
      add_security_finding \
        "EXPOSED PORT" \
        "WARN" \
        "${proc_disp} (${proto}/${port} on ${bind_desc})" \
        "PORT-${proto_up}-${port}" \
        "Process '${proc_disp}' is listening on ${bind_desc} port ${port}/${proto} instead of localhost-only. Firewall check: ${fw_note}." \
        "$fw_remedy_desc" \
        "$fw_remedy_cmd" \
        "ss -tulnpH sport = :${port}" \
        "destructive" \
        "$allow_key_short" \
        "bind=${bind_scope}; proc=${proc}; unit=${unit:-none}; fw=${_ua_fw_state}"
    else
      fw_remedy_desc="Rebind '${proc_disp}' to 127.0.0.1 in its config if only local access is needed, or deny inbound traffic via firewall."
      fw_remedy_cmd="sudo ufw deny ${port}/${proto}"
      add_security_finding \
        "EXPOSED PORT" \
        "WARN" \
        "${proc_disp} (${proto}/${port} on ${bind_desc})" \
        "PORT-${proto_up}-${port}" \
        "Process '${proc_disp}' is listening on ${bind_desc} port ${port}/${proto} instead of localhost-only. Firewall check: ${fw_note}." \
        "$fw_remedy_desc" \
        "$fw_remedy_cmd" \
        "ss -tulnpH sport = :${port}" \
        "destructive" \
        "$allow_key_short" \
        "bind=${bind_scope}; proc=${proc}; unit=${unit:-none}; fw=${_ua_fw_state}"
    fi
  done <<< "$parsed"

  # 10. Consolidated firewall-inactive advisory when wildcard/public services are running
  if [ "$_ua_fw_state" = "inactive" ] && [ "$wildcard_exposed" -gt 0 ]; then
    found=$((found + 1))
    if [ "$use_firewalld" -eq 1 ]; then
      add_security_finding \
        "FIREWALL" \
        "WARN" \
        "firewalld (${fw_note})" \
        "FIREWALL-INACTIVE" \
        "Host firewall is inactive while ${wildcard_exposed} non-loopback service(s) listen on all interfaces. Any device on your Wi-Fi/LAN can reach wildcard-bound ports." \
        "Review listening services first; if you enable firewalld later, make sure SSH and VPN rules are allowed before locking down inbound traffic." \
        "sudo firewall-cmd --list-all" \
        "ss -tulnpH" \
        "safe_inspect" \
        "" \
        "fw_state=inactive; wildcard_exposed=${wildcard_exposed}"
    else
      add_security_finding \
        "FIREWALL" \
        "WARN" \
        "ufw (${fw_note})" \
        "FIREWALL-INACTIVE" \
        "Host firewall is inactive while ${wildcard_exposed} non-loopback service(s) listen on all interfaces. Any device on your Wi-Fi/LAN can reach wildcard-bound ports." \
        "Inspect ufw rules first; before ever enabling ufw, explicitly allow SSH (e.g. from LAN/tailnet) and your tailscale0 interface so you do not lock yourself out." \
        "sudo ufw status verbose" \
        "ss -tulnpH" \
        "safe_inspect" \
        "" \
        "fw_state=inactive; wildcard_exposed=${wildcard_exposed}"
    fi
  fi

  if [ "$found" -eq 0 ]; then
    track "safety coach: open ports" 0 "" "" "no actionable exposed listeners (${suppressed_count} safe/tailnet/ephemeral filtered; ${fw_note})"
  else
    track "safety coach: open ports" 0 "" "" "detected ${found} actionable listener/firewall finding(s) (${suppressed_count} safe/tailnet/ephemeral filtered; ${fw_note})"
  fi
}

run_safety_coach_scan() {
  if declare -F tui_set_phase >/dev/null 2>&1; then
    tui_set_phase "SAFETY"
  fi
  banner "SAFETY"
  section "safety coach scan"
  if declare -F tool_card >/dev/null 2>&1; then
    tool_card "safety" "safety coach" "read-only audit" "OSV + smart ports + AI surfaces + routine checks"
  fi

  if command -v brew >/dev/null 2>&1 && [ "${_ua_brew_preflight_shown:-0}" != 1 ]; then
    _ua_last_status="OK"
    if declare -F tui_step_begin >/dev/null 2>&1; then
      tui_step_begin "safety-brew" "brew tap trust"
    fi
    show_brew_tap_trust_preflight
    if declare -F tui_step_end >/dev/null 2>&1; then
      tui_step_end "safety-brew" "${_ua_last_status:-OK}"
    fi
  fi

  _ua_last_status="OK"
  if declare -F tui_step_begin >/dev/null 2>&1; then
    tui_step_begin "safety-osv" "safety coach: OSV package scan"
  fi
  scan_osv_packages
  if declare -F tui_step_end >/dev/null 2>&1; then
    tui_step_end "safety-osv" "${_ua_last_status:-OK}"
  fi

  _ua_last_status="OK"
  if declare -F tui_step_begin >/dev/null 2>&1; then
    tui_step_begin "safety-ports" "safety coach: open ports"
  fi
  scan_public_ports
  if declare -F tui_step_end >/dev/null 2>&1; then
    tui_step_end "safety-ports" "${_ua_last_status:-OK}"
  fi

  if declare -F scan_ai_attack_surfaces >/dev/null 2>&1; then
    _ua_last_status="OK"
    if declare -F tui_step_begin >/dev/null 2>&1; then
      tui_step_begin "safety-ai" "safety coach: AI attack surfaces"
    fi
    scan_ai_attack_surfaces
    if declare -F tui_step_end >/dev/null 2>&1; then
      tui_step_end "safety-ai" "${_ua_last_status:-OK}"
    fi
  fi

  if declare -F scan_routine_security >/dev/null 2>&1; then
    _ua_last_status="OK"
    if declare -F tui_step_begin >/dev/null 2>&1; then
      tui_step_begin "safety-routine" "safety coach: routine hygiene"
    fi
    scan_routine_security
    if declare -F tui_step_end >/dev/null 2>&1; then
      tui_step_end "safety-routine" "${_ua_last_status:-OK}"
    fi
  fi
}

_safety_exec_single_remedy_cmd() {
  local cmd="$1" tok
  local -a parts=()
  [ -n "$cmd" ] || return 1
  IFS=' ' read -r -a parts <<< "$cmd"
  [ "${#parts[@]}" -gt 0 ] || return 1

  for tok in "${parts[@]}"; do
    case "$tok" in
      *';'*|*'|'*|*'&'*|*'$'*|*'`'*|*'<'*|*'>'*)
        printf '  %b%s%b Refusing unsafe command token: %s\n' "${C_BAD:-}" "$G_FAIL" "${C_RESET:-}" "$tok"
        return 1
        ;;
    esac
  done

  if [ "${parts[0]}" = "sudo" ]; then
    sudo_cmd "${parts[@]:1}"
  else
    run_cmd "${parts[@]}"
  fi
}

_safety_exec_remedy_cmd() {
  local cmd="$1" left right
  [ -n "$cmd" ] || return 1
  case "$cmd" in
    *" && "*)
      left="${cmd%% && *}"
      right="${cmd#* && }"
      _safety_exec_single_remedy_cmd "$left" && _safety_exec_single_remedy_cmd "$right"
      ;;
    *)
      _safety_exec_single_remedy_cmd "$cmd"
      ;;
  esac
}

run_safety_coach_remedy() {
  local total="${#_ua_sec_kind[@]}" suppressed_total="${#_ua_sec_suppressed_cat[@]}"
  local i sev kind target vid summary rdesc rcmd acmd risk allow_key
  local badge_color interactive=0 choice confirm_dest

  if [ "${UPDATE_ALL_SAFETY_LOG_FLAG:-0}" = 1 ] && declare -F export_safety_log >/dev/null 2>&1; then
    export_safety_log "${UPDATE_ALL_SAFETY_LOG_PATH:-}"
  fi

  if [ "$total" -eq 0 ]; then
    printf '  %b%s%b %bSafety Coach:%b No malicious packages, critical advisories, exposed AI surfaces, or risky open ports detected.' \
      "${C_OK:-}" "$G_SAFETY" "${C_RESET:-}" "${C_HEADER:-}" "${C_RESET:-}"
    if [ "$suppressed_total" -gt 0 ]; then
      printf ' (%d benign/tailnet/allowlisted items filtered)' "$suppressed_total"
    fi
    printf '\n'
    if [ "${_ua_safety_log_exported:-0}" = 1 ] && [ -n "${_ua_safety_log_json_path:-}" ]; then
      printf '  %b%s%b AI safety log saved: %s\n' "${C_PATH:-}" "$G_ARROW" "${C_RESET:-}" "$_ua_safety_log_json_path"
      [ -n "${_ua_safety_log_md_path:-}" ] && printf '  %b%s%b Human/AI brief:     %s\n' "${C_PATH:-}" "$G_ARROW" "${C_RESET:-}" "$_ua_safety_log_md_path"
    fi
    printf '\n'
    return 0
  fi

  if [ -t 0 ] && [ -t 1 ] && [ "${UPDATE_ALL_DRY_RUN:-0}" = 0 ] && [ "${UPDATE_ALL_NONINTERACTIVE:-0}" != 1 ]; then
    interactive=1
  fi

  printf '\n'
  if [ "${_ua_utf8:-1}" -eq 0 ]; then
    printf '  %b+------------------------------------------------------------------------------+%b\n' "${C_ORANGE:-}" "${C_RESET:-}"
    printf '  %b|%b %b%s SAFETY COACH -- ISSUES FOUND (%d)%b\n' \
      "${C_ORANGE:-}" "${C_RESET:-}" "${C_BAD:-${C_ORANGE:-}}" "$G_SAFETY" "$total" "${C_RESET:-}"
    printf '  %b|%b %bGuided review: nothing is deleted or blocked automatically, even with --all.%b\n' \
      "${C_ORANGE:-}" "${C_RESET:-}" "${C_PURPOSE:-}" "${C_RESET:-}"
    if [ "$suppressed_total" -gt 0 ]; then
      printf '  %b|%b %bSmart filter: %d benign tailnet/discovery/ephemeral/allowlisted items skipped.%b\n' \
        "${C_ORANGE:-}" "${C_RESET:-}" "${C_TIP:-}" "$suppressed_total" "${C_RESET:-}"
    fi
    printf '  %b+------------------------------------------------------------------------------+%b\n\n' "${C_ORANGE:-}" "${C_RESET:-}"
  else
    printf '  %b╭──────────────────────────────────────────────────────────────────────────────╮%b\n' "${C_ORANGE:-}" "${C_RESET:-}"
    printf '  %b│%b %b%s SAFETY COACH — ISSUES FOUND (%d)%b\n' \
      "${C_ORANGE:-}" "${C_RESET:-}" "${C_BAD:-${C_ORANGE:-}}" "$G_SAFETY" "$total" "${C_RESET:-}"
    printf '  %b│%b %bGuided review: nothing is deleted or blocked automatically, even with --all.%b\n' \
      "${C_ORANGE:-}" "${C_RESET:-}" "${C_PURPOSE:-}" "${C_RESET:-}"
    if [ "$suppressed_total" -gt 0 ]; then
      printf '  %b│%b %bSmart filter: %d benign tailnet/discovery/ephemeral/allowlisted items skipped.%b\n' \
        "${C_ORANGE:-}" "${C_RESET:-}" "${C_TIP:-}" "$suppressed_total" "${C_RESET:-}"
    fi
    printf '  %b╰──────────────────────────────────────────────────────────────────────────────╯%b\n\n' "${C_ORANGE:-}" "${C_RESET:-}"
  fi

  for ((i = 0; i < total; i++)); do
    sev="${_ua_sec_sev[$i]}"
    kind="${_ua_sec_kind[$i]}"
    target="${_ua_sec_target[$i]}"
    vid="${_ua_sec_id[$i]}"
    summary="${_ua_sec_summary[$i]}"
    rdesc="${_ua_sec_remedy_desc[$i]}"
    rcmd="${_ua_sec_remedy_cmd[$i]}"
    acmd="${_ua_sec_alt_cmd[$i]}"
    risk="${_ua_sec_risk[$i]:-advisory}"
    allow_key="${_ua_sec_allow_key[$i]:-}"

    case "$sev" in
      CRITICAL|HIGH) badge_color="${C_BAD:-}" ;;
      *)             badge_color="${C_WARN:-}" ;;
    esac

    printf '  %b[%d/%d]%b %b%s · %s%b  %b%s%b  %b(%s)%b\n' \
      "${C_FRAME:-}" "$((i + 1))" "$total" "${C_RESET:-}" \
      "$badge_color" "$sev" "$kind" "${C_RESET:-}" \
      "${C_HEADER:-}" "$target" "${C_RESET:-}" \
      "${C_TIP:-}" "$vid" "${C_RESET:-}"
    printf '     %bWhat this means:%b %s\n' "${C_LABEL:-}" "${C_RESET:-}" "$summary"
    printf '     %bRecommended fix:%b %s\n' "${C_LABEL:-}" "${C_RESET:-}" "$rdesc"
    if [ -n "$rcmd" ]; then
      printf '     %bCommand:%b         %b$ %s%b\n' "${C_LABEL:-}" "${C_RESET:-}" "${C_CMD:-}" "$rcmd" "${C_RESET:-}"
    fi
    if [ -n "$acmd" ]; then
      printf '     %bAlternate:%b       %b$ %s%b\n' "${C_LABEL:-}" "${C_RESET:-}" "${C_TIP:-}" "$acmd" "${C_RESET:-}"
    fi

    if [ "$interactive" -eq 1 ]; then
      printf '\n     %b[1]%b Run recommended  %b·%b  %b[2]%b Alternate / inspect  %b·%b  %b[3]%b Skip' \
        "${C_CMD:-}" "${C_RESET:-}" "${C_FRAME:-}" "${C_RESET:-}" \
        "${C_CMD:-}" "${C_RESET:-}" "${C_FRAME:-}" "${C_RESET:-}" \
        "${C_CMD:-}" "${C_RESET:-}"
      if [ -n "$allow_key" ] && [ "$sev" != "CRITICAL" ]; then
        printf '  %b·%b  %b[a]%b Allowlist' "${C_FRAME:-}" "${C_RESET:-}" "${C_CMD:-}" "${C_RESET:-}"
      fi
      printf '  %b·%b  %b[l]%b Export AI safety log  %b·%b  %b[q]%b Exit\n' \
        "${C_FRAME:-}" "${C_RESET:-}" "${C_CMD:-}" "${C_RESET:-}" \
        "${C_FRAME:-}" "${C_RESET:-}" "${C_CMD:-}" "${C_RESET:-}"
      if [ -n "$allow_key" ] && [ "$sev" != "CRITICAL" ]; then
        printf '     %bChoice [1/2/3/a/l/q]:%b ' "${C_WARN:-}" "${C_RESET:-}"
      else
        printf '     %bChoice [1/2/3/l/q]:%b ' "${C_WARN:-}" "${C_RESET:-}"
      fi
      IFS= read -r choice || break
      case "$choice" in
        1)
          if [ -n "$rcmd" ]; then
            if [ "$risk" = "destructive" ] || [ "$risk" = "lockout_risk" ]; then
              printf '     %bConfirm running [%s] (y/N):%b ' "${C_WARN:-}" "$rcmd" "${C_RESET:-}"
              IFS= read -r confirm_dest || confirm_dest="n"
              case "$confirm_dest" in
                y|Y|yes|YES) ;;
                *)
                  printf '     %b%s Cancelled; nothing changed.%b\n\n' "${C_TIP:-}" "$G_SKIP" "${C_RESET:-}"
                  continue
                  ;;
              esac
            fi
            if _safety_exec_remedy_cmd "$rcmd"; then
              printf '     %b%s Remedy completed:%b %s\n' "${C_OK:-}" "$G_OK" "${C_RESET:-}" "$rcmd"
            else
              printf '     %b%s Remedy returned non-zero exit:%b %s\n' "${C_BAD:-}" "$G_FAIL" "${C_RESET:-}" "$rcmd"
            fi
          else
            printf '     %b%s No automated command available for this finding.%b\n' "${C_TIP:-}" "$G_SKIP" "${C_RESET:-}"
          fi
          ;;
        2)
          if [ -n "$acmd" ]; then
            if _safety_exec_remedy_cmd "$acmd"; then
              printf '     %b%s Alternate action completed:%b %s\n' "${C_OK:-}" "$G_OK" "${C_RESET:-}" "$acmd"
            else
              printf '     %b%s Alternate action returned non-zero exit:%b %s\n' "${C_BAD:-}" "$G_FAIL" "${C_RESET:-}" "$acmd"
            fi
          else
            printf '     %b%s No alternate command available for this finding.%b\n' "${C_TIP:-}" "$G_SKIP" "${C_RESET:-}"
          fi
          ;;
        a|A)
          if [ -n "$allow_key" ] && [ "$sev" != "CRITICAL" ]; then
            if safety_allowlist_add "$allow_key"; then
              printf '     %b%s Allowlisted %s in %s%b\n' "${C_OK:-}" "$G_OK" "$allow_key" "$UPDATE_ALL_SAFETY_ALLOWLIST_FILE" "${C_RESET:-}"
            else
              printf '     %b%s Could not save allowlist entry %s.%b\n' "${C_BAD:-}" "$G_FAIL" "$allow_key" "${C_RESET:-}"
            fi
          else
            printf '     %b%s This finding cannot be allowlisted for safety reasons.%b\n' "${C_WARN:-}" "$G_WARN" "${C_RESET:-}"
          fi
          ;;
        l|L)
          if declare -F export_safety_log >/dev/null 2>&1; then
            export_safety_log "${UPDATE_ALL_SAFETY_LOG_PATH:-}"
            printf '     %b%s Full AI safety log exported:%b\n' "${C_OK:-}" "$G_OK" "${C_RESET:-}"
            printf '        JSON: %s\n' "$_ua_safety_log_json_path"
            printf '        Brief: %s\n' "$_ua_safety_log_md_path"
            printf '        Tip: ask your AI agent to review %s (or call update_all_read_latest_safety_log via MCP).\n' "$_ua_safety_log_md_path"
          else
            printf '     %b%s Safety log exporter module not loaded.%b\n' "${C_WARN:-}" "$G_WARN" "${C_RESET:-}"
          fi
          ;;
        q|Q)
          printf '     %b%s Exiting Safety Coach walkthrough. Remaining findings stay listed above.%b\n\n' "${C_TIP:-}" "$G_SKIP" "${C_RESET:-}"
          break
          ;;
        *)
          printf '     %b%s Skipped for now.%b\n' "${C_TIP:-}" "$G_SKIP" "${C_RESET:-}"
          ;;
      esac
    fi
    printf '\n'
  done

  if [ "$interactive" -eq 1 ] && [ "${_ua_safety_log_exported:-0}" -eq 0 ] && declare -F export_safety_log >/dev/null 2>&1; then
    printf '  %b%s Export full AI safety log (JSON + Markdown brief) for an AI agent to review? [y/N]:%b ' \
      "${C_HEADER:-}" "$G_SAFETY" "${C_RESET:-}"
    IFS= read -r choice || choice="n"
    case "$choice" in
      y|Y|yes|YES|l|L)
        export_safety_log "${UPDATE_ALL_SAFETY_LOG_PATH:-}"
        printf '  %b%s Full AI safety log saved:%b\n' "${C_OK:-}" "$G_OK" "${C_RESET:-}"
        printf '     JSON:  %s\n' "$_ua_safety_log_json_path"
        printf '     Brief: %s\n' "$_ua_safety_log_md_path"
        printf '     Agent: ask your AI assistant to review %s\n\n' "$_ua_safety_log_md_path"
        ;;
      *)
        printf '  %b%s Tip: run "update-all --safety-only --safety-log" anytime to generate an AI safety log.%b\n\n' \
          "${C_TIP:-}" "$G_SKIP" "${C_RESET:-}"
        ;;
    esac
  elif [ "$interactive" -eq 0 ]; then
    if [ "${_ua_safety_log_exported:-0}" = 1 ] && [ -n "${_ua_safety_log_json_path:-}" ]; then
      printf '  %b%s%b Full AI safety log saved: %s (and %s)\n' \
        "${C_OK:-}" "$G_SAFETY" "${C_RESET:-}" "$_ua_safety_log_json_path" "$_ua_safety_log_md_path"
    fi
    printf '  %b%s%b Non-interactive / preview mode: no remediation commands were executed.\n\n' \
      "${C_TIP:-}" "$G_SAFETY" "${C_RESET:-}"
  fi
}

# shellcheck shell=bash
# Source in an interactive Bash session to enable the confirmed Quit tab action.
update-all() {
  local status=0
  UPDATE_ALL_SHELL_INTEGRATION=1 command update-all "$@" || status=$?
  if [ "$status" = 90 ] && [[ $- == *i* ]] && [ -t 0 ] && [ -t 1 ]; then
    exit 0
  fi
  return "$status"
}

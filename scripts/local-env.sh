# Sourced only when launching a local browser. The file is data, not shell code.
# Do not export other settings from .env.local or pass the key to a build step.
load_openbrowser_local_key() {
  [ -z "${GOOGLE_API_KEY+x}" ] && [ -f .env.local ] || return 0
  local line pattern
  pattern='^[[:space:]]*GOOGLE_API_KEY[[:space:]]*=[[:space:]]*([[:alnum:]_-]+)[[:space:]]*(#.*)?$'
  while IFS= read -r line || [ -n "$line" ]; do
    if [[ "$line" =~ $pattern ]]; then
      export GOOGLE_API_KEY="${BASH_REMATCH[1]}"
    fi
  done < .env.local
}
load_openbrowser_local_key

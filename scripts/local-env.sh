# Only read the Google key. Treat .env.local as data, never as shell code.
# Release packaging must explicitly opt in to embedding this project key.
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

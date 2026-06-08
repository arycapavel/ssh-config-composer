# shellcheck shell=bash
# Shared helpers for ssh-config-build: manifest reading, fragment
# path resolution, and the block merge that produces the final file.

die() {
  printf 'ssh-config-build: %s\n' "$1" >&2
  exit "${2:-2}"
}

# toml_output_value FILE KEY -> value of KEY inside the [output] table
toml_output_value() {
  local file="$1"
  local want="$2"
  awk -v want="$want" '
    function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    /^[ \t]*#/ { next }
    /^[ \t]*\[/ {
      in_output = (trim($0) == "[output]")
      next
    }
    {
      if (!in_output) next
      line = trim($0)
      if (line == "") next
      eq = index(line, "=")
      if (eq == 0) next
      if (trim(substr(line, 1, eq - 1)) != want) next
      value = trim(substr(line, eq + 1))
      sub(/[ \t]+#.*$/, "", value)
      gsub(/^"|"$/, "", value)
      print value
      exit
    }
  ' "$file"
}

# toml_fragments FILE -> "name|path" per [[fragment]] table, in order
toml_fragments() {
  local file="$1"
  awk '
    function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    function flush() {
      if (in_fragment && name != "" && path != "") {
        printf "%s|%s\n", name, path
      }
      name = ""
      path = ""
    }
    /^[ \t]*#/ { next }
    /^[ \t]*\[\[fragment\]\]/ { flush(); in_fragment = 1; next }
    /^[ \t]*\[/ { flush(); in_fragment = 0; next }
    {
      if (!in_fragment) next
      line = trim($0)
      if (line == "") next
      eq = index(line, "=")
      if (eq == 0) next
      key = trim(substr(line, 1, eq - 1))
      value = trim(substr(line, eq + 1))
      sub(/[ \t]+#.*$/, "", value)
      gsub(/^"|"$/, "", value)
      if (key == "name") name = value
      else if (key == "path") path = value
    }
    END { flush() }
  ' "$file"
}

# resolve_path BASE PATH -> path a fragment entry points at
resolve_path() {
  local base="$1"
  local path="$2"
  case "$path" in
    /*) printf '%s\n' "$path" ;;
    *) printf '%s/%s\n' "$base" "$path" ;;
  esac
}

# render_config HEADER FRAGMENT... -> merged config on stdout
render_config() {
  local header="$1"
  shift
  if [ "$#" -eq 0 ]; then
    return 0
  fi
  awk -v header="$header" '
    BEGIN { RS = ""; FS = "\n" }
    {
      body = ""
      head = ""
      total = split($0, parts, "\n")
      for (i = 1; i <= total; i++) {
        line = parts[i]
        gsub(/^[ \t]+|[ \t]+$/, "", line)
        if (line == "" || substr(line, 1, 1) == "#") continue
        body = (body == "" ? line : body "\n" line)
        if (head == "") head = line
      }
      if (body == "") next
      if (head ~ /^Host[ \t]/) {
        fields = split(head, patterns, /[ \t]+/)
        fresh = 0
        for (i = 2; i <= fields; i++) {
          if (!(patterns[i] in owned)) fresh = 1
        }
        if (!fresh) next
        for (i = 2; i <= fields; i++) owned[patterns[i]] = 1
      } else if (body in emitted) {
        next
      }
      emitted[body] = 1
      blocks[++count] = body
    }
    END {
      if (header != "") printf "# %s\n\n", header
      for (i = 1; i <= count; i++) printf "%s\n\n", blocks[i]
    }
  ' "$@"
}

# count_hosts -> number of Host blocks on stdin
count_hosts() {
  grep -c '^Host[[:space:]]' || true
}


alias ll='ls -l'
alias la='ls -A'
alias lla='ls -lA'
alias l='ls -CF'
alias reload='. ~/.bashrc'

function setpass() {
  local pass1 pass2

  read -s -p "Enter session password: " pass1
  echo
  read -s -p "Confirm session password: " pass2
  echo

  if [[ "$pass1" != "$pass2" ]]; then
    echo "Error: Passwords do not match. Password not set." >&2
    return 1
  fi

  export password="$pass1"
  echo "Password successfully stored in \$password for this session."
}
export -f setpass

function enc() {
  local input
  if [[ -t 0 ]]; then
    input="$1"
  else
    input="$(cat)"
  fi
  printf '%s\n' "$input" | openssl enc -aes-256-cbc -pbkdf2 -a -A -pass fd:3 -nosalt 3<<<"${password:=}" | tr '/+' '_-'
  echo
}
export -f enc

function dec() {
  local input
  if [[ -t 0 ]]; then
    input="$1"
  else
    input="$(cat)"
  fi
  local output
  output="$(printf '%s\n' "$input" | tr '_-' '/+' | openssl enc -d -aes-256-cbc -pbkdf2 -a -A -pass fd:3 -nosalt 2>/dev/null 3<<<"${password:=}")"
  if [[ $? -eq 0 ]]; then
    printf '%s\n' "$output"
  else
    echo -n "Error"
    return -1
  fi
}
export -f dec

SECRETS_FILE="${SECRETS_FILE:-$HOME/.secrets.env.enc}"
function addsecret() {
    # ensure password is set for this session
  if [[ -z "${password:-}" ]]; then
    setpass || return 1
  fi
  local key="$1" value="$2" blob
  [[ -n "$key" && -n "$value" ]] || { echo "Usage: addsecret KEY VALUE" >&2; return 1; }
  blob="$(enc "$value")" || return 1
  # remove old entry if present, append new
  if [[ -f "$SECRETS_FILE" ]]; then
    grep -v "^$key " "$SECRETS_FILE" > "$SECRETS_FILE.tmp" || true
    mv "$SECRETS_FILE.tmp" "$SECRETS_FILE"
  fi
  printf '%s %s\n' "$key" "$blob" >> "$SECRETS_FILE"
  chmod 600 "$SECRETS_FILE"
  echo "Stored $key."
}
export -f addsecret

function loadsecrets() {
    [[ -s "$SECRETS_FILE" ]] || { echo "No secrets file: $SECRETS_FILE" >&2; return 1; }
    # ensure password is set for this session
    if [[ -z "${password:-}" ]]; then
        setpass || return 1
    fi
    local key blob val failed=0
    while read -r key blob; do
        [[ -z "$key" || "$key" == \#* ]] && continue
        val="$(dec "$blob")"
        if [[ "$val" == "Error" ]]; then
            echo "Failed to decrypt: $key (wrong password?)" >&2
            failed=1
            continue
        fi
        export "$key=$val"
    done < "$SECRETS_FILE"
    (( failed )) && return 1
    echo "Loaded secrets from $SECRETS_FILE."
}
export -f loadsecrets

function rmsecret() {
    grep -v "^$1 " "$SECRETS_FILE" > "$SECRETS_FILE.tmp" && mv "$SECRETS_FILE.tmp" "$SECRETS_FILE"
}
export -f rmsecret

function lssecrets() { awk '{print $1}' "$SECRETS_FILE"; }
export -f lssecrets

function lsdec() {
  for element in ./*; do
    local basepath="${element##*/}"
    local extension=".${basepath##*.}"
    if [[ -d "$basepath" ]]; then
      extension=""
    fi
    local name="${basepath%.*}"
    printf "%-50s <- %s\n" "$(dec "$name")$extension" "$basepath"
  done
}
export -f lsdec

function encfn() {
  local basedir="$(dirname $1)"
  local basepath="$(basename $1)"
  local extension=""
  if [[ "$basepath" == *.* && "$basepath" != .* ]]; then
    extension=".${basepath##*.}"
  fi
  local name="${basepath%.*}"
  local newname
  newname="$(enc "$name")"

  if [[ $? -eq 0 ]]; then
    mv -v "$1" "$basedir/$newname$extension"
  else
    echo -n "Error"
  fi
}
export -f encfn

function decfn() {
  local basedir="$(dirname $1)"
  local basepath="$(basename $1)"
  local extension=""
  if [[ "$basepath" == *.* && "$basepath" != .* ]]; then
    extension=".${basepath##*.}"
  fi
  local name="${basepath%.*}"
  local newname
  newname="$(dec "$name")"

  if [[ $? -eq 0 ]]; then
    mv -v "$1" "$basedir/$newname$extension"
  else
    echo -n "Error"
  fi
}
export -f decfn

function utfdump() {
  local input
  if [[ -t 0 ]]; then
    input="$1"
  else
    input="$(cat)"
  fi
  local stream
  stream=$(printf "%s" "$input" | iconv -f UTF-8 -t UTF-32BE)
  if command -v hexyl >/dev/null 2>&1; then
    printf "%s" "$stream" | hexyl -p -g 8 | sed 's/^ *0*/U+/'
  elif command -v xxd >/dev/null 2>&1; then
    printf "%s" "$stream" | xxd -p -c 4 | sed 's/^0*/U+/'
  elif command -v hexdump >/dev/null 2>&1; then
    printf "%s" "$stream" | hexdump -v -e '1/4 "%08x\n"' | sed 's/^0*/U+/'
  else
    echo "utfdump: error: none of hexyl, xxd, or hexdump found" >&2
    return 1
  fi
}
export -f utfdump

if command -v wezterm &> /dev/null; then
  alias icat="wezterm imgcat"
fi

if command -v nvim &> /dev/null; then
  alias snvim="sudo -E nvim"
fi

if command -v eza &> /dev/null; then
  alias ls='eza --icons --group-directories-first'
  alias ll='eza -lh --icons --group-directories-first'
  alias la='eza -a --icons --group-directories-first'
  alias tree='eza --tree'
  alias itree='eza --tree --icons'
  alias l='eza -F'
fi

if command -v bat &> /dev/null; then
  alias cat='bat'
fi

if command -v zoxide &> /dev/null; then
  eval "$(zoxide init bash)"
  alias cd='z'
fi

if command -v rnr &>/dev/null; then
  alias rn='rnr regex'
fi

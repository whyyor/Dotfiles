#!/bin/zsh
# Fill a Vaultwarden login with rbw (programs.rbw in nix/modules/home.nix), in any app (karabiner/bw_fill_rule.json):
#   hyper+;  bw-fill.sh        pick a login, fill username (+ password when it's on the same page), copy the 2FA code
#   hyper+'  bw-fill.sh password   password only (second step of two-step logins, odd forms)
#   hyper+\  bw-fill.sh submit     like hyper+; and press Enter after the password
# Modelled on Quickwarden (github.com/JaysonFrost/quickwarden): rank every login for the page or window,
# pick, refocus, release modifiers, type. Unlike it, never types unless a single-line field has focus.
# rbw's agent keeps the vault unlocked in memory (lock: rbw lock, or after lock_timeout); the list carries no
# secrets, only the picked login's are fetched.
set -u
# Karabiner kills a running shell_command when any other one starts (documented), which cut saves/deletes off
# mid-way: re-run in a session of our own and return to Karabiner at once
if [[ -z ${BW_FILL_DETACHED:-} ]]; then
  BW_FILL_DETACHED=1 /usr/bin/perl -MPOSIX -e 'setsid(); exec @ARGV' /bin/zsh "$0" "$@" \
    </dev/null >/dev/null 2>>"$HOME/Library/Logs/bw-fill.stderr.log" &!
  exit 0
fi
export PATH="/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:/opt/homebrew/bin:/usr/bin:/bin"
MODE=${1:-auto}
HERE=${0:A:h}
FILL_DELAY=0.25
# steps only, never secrets: tail ~/Library/Logs/bw-fill.log when something doesn't happen
LOG=$HOME/Library/Logs/bw-fill.log
log() { print -r -- "$(date +%T) [$MODE] $*" >>"$LOG"; }
log "start"

# terminal-notifier shows up in Notification settings; osascript notifications from Karabiner's helper don't
# Bitwarden.app (scripts/bw-notifier.sh) is terminal-notifier with the Bitwarden icon; in the background so a
# pending permission prompt never holds up a fill
BW_NOTIFIER=$HOME/.local/share/bw-fill/Bitwarden.app/Contents/MacOS/terminal-notifier
notify() {
  if [[ -x $BW_NOTIFIER ]]; then "$BW_NOTIFIER" -title Bitwarden -message "$1" -group bw-fill >/dev/null 2>&1 &!
  elif command -v terminal-notifier >/dev/null; then terminal-notifier -title Bitwarden -message "$1" -group bw-fill >/dev/null 2>&1 &!
  else osascript -e "display notification \"${1//\"/}\" with title \"Bitwarden\"" >/dev/null 2>&1; fi
}
fail() { log "fail: $1"; notify "$1"; exit 1; }
# script-level on purpose: a zsh trap set inside a function fires when that function returns
trap '[[ -n ${BW_SESSION:-} ]] && bw lock >/dev/null 2>&1' EXIT
# clipboard as concealed (clipboard managers skip it), cleared after 30s unless something else was copied since
copy_concealed() {
  BW_TEXT=$1 osascript -l JavaScript >/dev/null <<'JS'
ObjC.import("AppKit");
const pb = $.NSPasteboard.generalPasteboard;
pb.clearContents;
pb.setStringForType($.NSProcessInfo.processInfo.environment.objectForKey("BW_TEXT"), "public.utf8-plain-text");
pb.setStringForType($(""), "org.nspasteboard.ConcealedType");
JS
  local secret=$1
  ( sleep 30; [[ $(pbpaste) == "$secret" ]] && pbcopy </dev/null ) &!
}
enter() { osascript -e 'tell application "System Events" to key code 36' >/dev/null; }
# text goes through the environment, never the command line
type_text() { BW_TEXT="$1" osascript -e 'tell application "System Events" to keystroke (system attribute "BW_TEXT")' >/dev/null; }

# --- vault: start loading now while we look at the screen; rbw lists names, users and URLs, never secrets ---
exec {VAULT}< <(rbw list --raw 2>&1; print "\nexit:$?")

# --- where we are: frontmost app, window title and the focused field, in one go -------------------------
# focused field: password, text or none. Multi-line areas (terminals, editors) count as none: a login is never
# wanted there, and in Helium bare letters are Surfingkeys commands
field_kind_script='
on fieldKind(theProc)
	tell application "System Events" to tell theProc
		set f to value of attribute "AXFocusedUIElement"
		set r to value of attribute "AXRole" of f
		try
			set s to value of attribute "AXSubrole" of f
		on error
			set s to ""
		end try
	end tell
	if s is "AXSecureTextField" then return "password"
	if r is in {"AXTextField", "AXComboBox"} then return "text"
	return "none"
end fieldKind'
IFS=$'\n' read -r -d '' APP TITLE FIELD < <(osascript 2>/dev/null - <<AS
$field_kind_script
tell application "System Events"
	set p to first application process whose frontmost is true
	set t to ""
	try
		set t to name of front window of p
	end try
end tell
set k to "none"
try
	set k to fieldKind(p)
end try
return (name of p) & linefeed & t & linefeed & k
AS
) || true
field_kind() {
  APP="$APP" osascript 2>/dev/null - <<AS
$field_kind_script
try
	tell application "System Events" to set p to process (system attribute "APP")
	return fieldKind(p)
end try
return "none"
AS
}
log "app=$APP field=${FIELD:-none}"
# no single-line field focused: nothing gets typed, Enter copies the password instead
[[ ${FIELD:-none} == none && $MODE != password ]] && MODE=copy
[[ ${FIELD:-none} == none && $MODE == password ]] && { notify "Click the password field first"; exit 0; }

case $APP in
  Helium|"Google Chrome"|Arc|"Brave Browser"|"Microsoft Edge"|Vivaldi|Chromium|Opera)
    PAGE=$(osascript -e "tell application \"$APP\" to get URL of active tab of front window" 2>/dev/null) ;;
  Safari) PAGE=$(osascript -e 'tell application "Safari" to get URL of front document' 2>/dev/null) ;;
  *) PAGE="" ;;
esac
[[ $PAGE == http* ]] || PAGE=""

# --- unlocked? rbw's agent unlocks with its own prompt (pinentry-mac) --------------------------------
items=$(cat <&$VAULT); exec {VAULT}<&-
code=${items##*exit:}; items=${items%$'\n'exit:*}
log "vault exit=$code"
if [[ $code != 0 ]]; then
  if ! rbw unlocked >/dev/null 2>&1; then
    rbw unlock 2>/tmp/rbw-fill.err || fail "Unlock failed: $(tail -1 /tmp/rbw-fill.err)"
    # the prompt took focus from the field; don't type now, let the next press fill with focus untouched
    notify "Unlocked · press the shortcut again"; exit 0
  fi
  fail "rbw: ${items##*$'\n'}"
fi

# --- writes go through the official bw CLI: rbw 1.15 can't write to Vaultwarden ≥1.37.1 (doy/rbw#385) --------
# bw has no agent: unlock with the master password per save, lock again on exit. Secrets travel in the
# environment (never argv, an editor or a file); bw keeps the old password in the login's history itself
bw_unlock() {
  local mp
  log "master password prompt"
  mp=$("$HOME/.local/bin/pick" -s -p "Master password · saves with bw") || { log "master password cancelled"; exit 0; }
  [[ -n $mp ]] || exit 0
  log "bw unlocking"
  export BW_SESSION=$(BW_MP=$mp bw unlock --passwordenv BW_MP --raw 2>"$LOG.err"); unset mp
  [[ -n $BW_SESSION ]] || fail "bw unlock failed: $(tail -1 "$LOG.err")"
  bw sync >/dev/null 2>&1
}
# after a write: rbw picks it up so the picker shows it right away; type into a focused password field
bw_done() {
  rbw sync >/dev/null 2>&1 &
  sleep $FILL_DELAY
  [[ -n ${BW_NEWPASS:-} && $(field_kind) == password ]] && type_text "$BW_NEWPASS"
  unset BW_NEWPASS
  notify "$1"
  exit 0
}

# --- ⌘N in the picker: save a new login (name, username, your password or a random one) ------------------
save_login() {
  local P=$HOME/.local/bin/pick site
  site=${${PAGE#*://}%%/*}; site=${site#www.}
  export BW_NAME BW_USER BW_URI BW_NEWPASS
  BW_URI=${PAGE:+${PAGE%%://*}://${${PAGE#*://}%%/*}}
  BW_NAME=$("$P" -i -p "Name" -v "${site:-$APP}") || exit 0
  [[ -n $BW_NAME ]] || exit 0
  BW_USER=$("$P" -i -p "Username" -v "$suggest_user") || exit 0
  BW_NEWPASS=$("$P" -s -p "Password · ⌘V paste · ⌘R random") || exit 0
  [[ -n $BW_NEWPASS ]] || BW_NEWPASS=$(rbw generate 24)
  bw_unlock
  jq -n '{type: 1, name: env.BW_NAME, notes: null, favorite: false, folderId: null, organizationId: null,
          login: {username: (if env.BW_USER == "" then null else env.BW_USER end), password: env.BW_NEWPASS,
                  uris: [env.BW_URI | select(. != "") | {uri: ., match: null}]}}' \
    | bw encode | bw create item >/dev/null 2>"$LOG.err" \
    || { unset BW_NEWPASS; fail "Not saved: $(tail -1 "$LOG.err")"; }
  log "saved a new login"
  bw_done "Saved $BW_NAME"
}

# --- ⌘E in the picker: new password for the selected login (yours or random) -------------------------------
change_password() {
  local id=$1 name
  name=$(rbw get --raw "$id" 2>/dev/null | jq -r '.name')
  export BW_NEWPASS
  BW_NEWPASS=$("$HOME/.local/bin/pick" -s -p "New password for $name · ⌘V paste · ⌘R random") || exit 0
  [[ -n $BW_NEWPASS ]] || BW_NEWPASS=$(rbw generate 24)
  bw_unlock
  bw get item "$id" 2>"$LOG.err" | jq '.login.password = env.BW_NEWPASS' \
    | bw encode | bw edit item "$id" >>"$LOG.err" 2>&1 \
    || { unset BW_NEWPASS; fail "Not updated: $(tail -1 "$LOG.err")"; }
  log "updated a password"
  bw_done "Updated $name · old password kept in its history"
}

# --- ⌘D in the picker: move the selected login to the trash (restore from the web vault for 30 days) -------
delete_login() {
  local id=$1 label ok
  label=$(rbw get --raw "$id" 2>/dev/null | jq -r '.name + (if .data.username then " (" + .data.username + ")" else "" end)')
  log "delete: confirm prompt"
  ok=$("$HOME/.local/bin/pick" -i -p "Delete $label? · type y") || { log "delete: confirm cancelled"; exit 0; }
  [[ $ok == [yY] ]] || { log "delete: not confirmed"; exit 0; }
  bw_unlock
  log "bw deleting"
  bw delete item "$id" >"$LOG.err" 2>&1 && [[ ! -s $LOG.err ]] || fail "Not deleted: $(tail -1 "$LOG.err")"
  log "trashed a login"
  bw_done "Moved $label to trash"
}

# --- pick: rank every login for this page or window (bw-rank.py), best first -------------------------
ranked=$(BW_PAGE="$PAGE" BW_TITLE="$TITLE" BW_APP="$APP" python3 "$HERE/bw-rank.py" <<<"$items")
[[ -n $ranked ]] || fail "No logins in the vault"
# only the logins that match this page or window; the whole vault only when nothing matches
matches=$(grep -v '^0	' <<<"$ranked")   # score 0 = no match
[[ -n $matches ]] && ranked=$matches
# new logins default to the best match's username, else the account email
best=${${matches%%$'\n'*}#*	}; best=${best%%	*}
suggest_user=$(jq -r --arg id "$best" '.[] | select(.id == $id) | .user // ""' <<<"$items" 2>/dev/null)
[[ -n $suggest_user ]] || suggest_user=$(jq -r '.email // ""' "$HOME/Library/Application Support/rbw/config.json" 2>/dev/null)

# always pick (best match on top, ● = saved for this site) so you see what's about to be typed
where=${${PAGE#*://}%%/*}
log "page=${PAGE:+${${PAGE#*://}%%/*}} listed=$(wc -l <<<"$ranked" | tr -d ' ')"
# scripts/pick.swift: monokai, brings itself to the front (choose opened behind Helium); choose as a fallback
if [[ -x $HOME/.local/bin/pick ]]; then
  pkill -f "$HOME/.local/bin/pick" 2>/dev/null   # one picker at a time, even after repeated presses
  title="Login${where:+ for $where}"; [[ $MODE == copy ]] && title="Copy password${where:+ · $where}"
  pick=$(cut -f3 <<<"$ranked" | "$HOME/.local/bin/pick" -p "$title"); rc=$?
  log "picker exit=$rc"
  (( rc == 3 )) && save_login
  (( rc == 4 )) && change_password "$(sed -n "$((pick + 1))p" <<<"$ranked" | cut -f2)"
  (( rc == 5 )) && { MODE=copy; rc=0; }
  (( rc == 6 )) && delete_login "$(sed -n "$((pick + 1))p" <<<"$ranked" | cut -f2)"
  (( rc == 0 )) || exit 0
else
  pick=$(cut -f3 <<<"$ranked" | choose -i -p "Login${where:+ for $where}") || exit 0
fi
[[ -z $pick || $pick == -1 ]] && exit 0
id=$(sed -n "$((pick + 1))p" <<<"$ranked" | cut -f2)
log "picked row $pick"
unset items
item=$(rbw get --raw "$id" 2>&1) || fail "rbw: ${item##*$'\n'}"

# --- fill: refocus, let go of the hotkey's modifiers, type -------------------------------------------
APP="$APP" osascript >/dev/null 2>&1 <<'AS'
tell application "System Events"
	set frontmost of process (system attribute "APP") to true
	key up {control, option, shift, command}
end tell
AS
sleep $FILL_DELAY

# text goes through the environment, never the command line

user=$(jq -r '.data.username // ""' <<<"$item")
pass=$(jq -r '.data.password // ""' <<<"$item")
if [[ $MODE == copy ]]; then
  [[ -n $pass ]] || { unset user pass; fail "No password saved for this login"; }
  copy_concealed "$pass"; unset user pass
  log "copied a password"
  notify "Password copied · clears in 30s"
  exit 0
fi
kind=$(field_kind); log "fill into field=$kind"
case "$MODE:$kind" in
  *:none) unset user pass; fail "Click a login field first" ;;
  password:*|auto:password) type_text "$pass" ;;
  submit:password) type_text "$pass"; enter ;;
  auto:text|submit:text)
    if [[ -z $user ]]; then type_text "$pass"
    else
      type_text "$user"
      # one-step forms: Tab lands on the password field; two-step forms (Apple, Google): it doesn't, so stop
      osascript -e 'tell application "System Events" to key code 48' >/dev/null; sleep 0.15
      if [[ $(field_kind) == password ]]; then
        type_text "$pass"
        [[ $MODE == submit ]] && enter
      elif [[ $MODE == submit ]]; then enter   # two-step: submit the username, then hyper+' on the next step
      else notify "Username filled · on the password step press hyper+'"; fi
    fi ;;
esac
unset user pass

# --- 2FA: copy the code too ------------------------------------------------------------------------------
if [[ $MODE != password && $(jq -r '.data.totp // ""' <<<"$item") != "" ]]; then
  code=$(rbw code "$id" 2>/dev/null)
  [[ -n $code ]] && { copy_concealed "$code"; notify "2FA code copied"; }
fi

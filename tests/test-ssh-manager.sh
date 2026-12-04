#!/bin/bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
source public/ssh
ROOT=$(mktemp -d); trap 'rm -rf "$ROOT"' EXIT
n=0
ok(){ n=$((n+1)); printf 'PASS %02d %s\n' "$n" "$1"; }
eq(){ [[ $1 == "$2" ]] || { printf 'expected <%s>, got <%s>\n' "$2" "$1" >&2; exit 1; }; }
fixture(){
    local dir; dir=$(mktemp -d "$ROOT/case.XXXXXX")
    MAIN=$dir/sshd_config; MANAGED=$dir/sshd_config.d/00-ssh-manager-ports.conf; AUTH=$dir/authorized_keys; SOCKET=$dir/socket.conf
    WORK=$dir/work; BACKUP=$dir/backup; mkdir -p "$WORK" "$BACKUP" "${MANAGED%/*}"
    declare -gA SEEN=() PORTMAP=() PLAN=() SAVED=(); declare -ga FILES=() SOURCES=() ORDER=()
    CONFIG_CHANGED=0; SOCK=0
    printf 'Include %s/*.conf\n#Port 22\nPasswordAuthentication yes\n' "${MANAGED%/*}" > "$MAIN"
}
plan(){ scan; port_plan "$1"; }
commit_plan(){ local f; for f in "${!PLAN[@]}"; do cp "${PLAN[$f]}" "$f"; done; }
reject(){ if ( "$@" ) >"$ROOT/rejected" 2>&1; then echo 'expected failure' >&2; exit 1; fi; }
eq "$(parse_ports '22，21445, 00022')" $'22\n21445'; eq "$(parse_ports '  ')" ''; eq "$(parse_ports '1,65535')" $'1\n65535'; ok 'Chinese/English comma, duplicates, boundaries and blank'
for p in 0 65536 '22,,44' '22,' '-1' '22 44' foo '，'; do reject parse_ports "$p"; done; ok 'reject invalid ports'
fixture; plan 21444; eq "$DEST" "$MAIN"; eq "${#PLAN[@]}" 1; commit_plan; grep -Fxq 'Port 21444' "$MAIN"; [[ ! -e $MANAGED ]]; ok 'implicit default port, no new file'
fixture; printf 'Port 21444\nPasswordAuthentication no\n' > "$MAIN"; plan $'21444\n21445'; eq "$DEST" "$MAIN"; commit_plan; eq "$(cat "$MAIN")" $'Port 21444\nPort 21445\nPasswordAuthentication no'; plan $'21444\n21445'; write_plan; eq "$CONFIG_CHANGED" 0; ok 'Debian 11 single file, multi-port and idempotence'
fixture; printf 'Port 22\n' >> "$MAIN"; sub=${MANAGED%/*}/00-ly-ssh.conf; printf 'Port 21445\nPermitRootLogin prohibit-password\n' > "$sub"; plan 21445; eq "$DEST" "$MANAGED"; commit_plan; grep -Fxq '# SSH Manager: Port 22' "$MAIN"; grep -Fxq '# SSH Manager: Port 21445' "$sub"; grep -Fxq 'PermitRootLogin prohibit-password' "$sub"; eq "$(cat "$MANAGED")" "$MARK"$'\nPort 21445'; plan $'21444\n21445'; eq "$DEST" "$MANAGED"; eq "${#PLAN[@]}" 1; commit_plan; plan $'21444\n21445'; write_plan; eq "$CONFIG_CHANGED" 0; ok 'Debian 13 consolidate, repeat, preserve other directives'
printf 'Port 22\n' >> "$MAIN"; plan 21445; eq "$DEST" "$MANAGED"; eq "${#PLAN[@]}" 2; commit_plan; ok 'new external conflict reuses managed file'
fixture; sub=${MANAGED%/*}/00-ly-ssh.conf; printf 'Port 21445\n' > "$sub"; plan 21444; eq "$DEST" "$sub"; eq "${#PLAN[@]}" 1; ok 'sole included source directly updated'
fixture; printf 'Port 22\n' > "${MANAGED%/*}/old.bak"; plan 21444; eq "$DEST" "$MAIN"; ok 'unloaded backup ignored'
fixture; sub=${MANAGED%/*}/a.conf; other=${MAIN%/*}/nested; printf 'pOrT=21445\n' > "$other"; printf 'Include %s\n' "$other" > "$sub"; plan 21444; eq "$DEST" "$other"; commit_plan; eq "$(cat "$other")" 'Port 21444'; ok 'recursive Include, mixed case and equals'
fixture; printf 'Port 22\nListenAddress 127.0.0.1:22\n' > "$MAIN"; reject plan 21444; ok 'explicit ListenAddress refused'
fixture; printf 'Port 22\nMatch LocalPort 22\n PasswordAuthentication yes\n' > "$MAIN"; reject plan 21444; ok 'Match refused'
fixture; printf 'Include %s\n' "$MAIN" >> "$MAIN"; reject scan; ok 'recursive duplicate refused'
fixture; printf 'Port 22\n' >> "$MAIN"; printf 'Port 21445\nPasswordAuthentication no\n' > "$MANAGED"; reject plan 21444; ok 'foreign managed filename refused'
fixture; auth_plan; commit_plan; before=$(cat "$MAIN"); auth_plan; eq "$(cat "${PLAN[$MAIN]}")" "$before"; grep -Fxq 'ChallengeResponseAuthentication no' "$MAIN"; ok 'auth block idempotence'
ask(){ REPLY=''; }; yes test y; if yes test n; then exit 1; fi; ok 'default yes and default no'
validate_auth $'pubkeyauthentication yes\npasswordauthentication no\npermitrootlogin without-password\nchallengeresponseauthentication no\nauthenticationmethods publickey'; validate_auth $'pubkeyauthentication yes\npasswordauthentication no\npermitrootlogin prohibit-password\nkbdinteractiveauthentication no\nauthenticationmethods publickey'; reject validate_auth $'passwordauthentication yes'; ok 'old/new OpenSSH authentication output'
fixture; p=${MAIN%/*}/original; q=${MAIN%/*}/new; printf old > "$p"; chmod 640 "$p"; printf new > "$WORK/input"; tx_write "$p" "$WORK/input"; tx_write "$q" "$WORK/input"; printf newer > "$WORK/input"; tx_write "$p" "$WORK/input"; eq "${#ORDER[@]}" 2; restore; eq "$(cat "$p")" old; eq "$(stat -c %a "$p")" 640; [[ ! -e $q ]]; ok 'transaction restores old content/mode and deletes newly created files'
fixture; CALLS=$ROOT/calls; : > "$CALLS"; SSHD=mock_sshd; mock_sshd(){ echo "sshd $*" >> "$CALLS"; }; active(){ return 0; }; systemctl(){ echo "systemctl $*" >> "$CALLS"; }; socket_ports(){ printf '21445\n'; }; apply 1 21445; eq "$(cat "$CALLS")" $'sshd -t\nsystemctl reload ssh.service'; ok 'Debian/Ubuntu traditional service reload'
SOCK=1; : > "$CALLS"; apply 1 21445; eq "$(cat "$CALLS")" $'sshd -t\nsystemctl daemon-reload\nsystemctl stop ssh.service ssh.socket\nsystemctl start ssh.socket'; ok 'Ubuntu socket mode call order'
: > "$CALLS"; reject apply 1 21444; eq "$(cat "$CALLS")" $'sshd -t\nsystemctl daemon-reload'; ok 'socket mismatch fails before listener stop'
: > "$CALLS"; apply 0; eq "$(cat "$CALLS")" $'sshd -t\nsystemctl reload ssh.service'; ok 'socket auth-only no socket restart'
unset -f socket_ports; source public/ssh; prop(){ echo '[::]:21445 (Stream) [::]:22 (Stream)'; }; eq "$(socket_ports)" $'22\n21445'; ok 'socket multi-port parsing'
prop(){ echo '/run/custom.sock (Stream)'; }; reject socket_ports; ok 'non-TCP socket rejected'
prop(){ echo '[::]:21445 (Stream)'; }; ss(){ printf '%s\n' 'LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=10,fd=3))' 'LISTEN 0 128 [::]:21445 [::]:* users:(("systemd",pid=1,fd=4))' 'LISTEN 0 128 0.0.0.0:80 0.0.0.0:* users:(("nginx",pid=5,fd=6))'; }; SOCK=1; eq "$(actual)" $'22\n21445'; SOCK=0; eq "$(actual)" 22; ok 'actual listeners: sshd/socket only'
# Verify no-op logic: no plan/write/reload for blank ports with already-correct auth.
fixture; before=$(cat "$MAIN"); target=$(parse_ports ''); [[ -z $target ]]; eq "$(cat "$MAIN")" "$before"; eq "${#ORDER[@]}" 0; ok 'empty port input is no mutation in parser'
# ANSI only for a terminal; formatting is fixed and reset after each message.
[[ $(TERM=xterm paint 1 32 'plain') == plain ]]; ok 'redirected output has no ANSI'
( color_enabled(){ return 0; }; eq "$(paint 1 '1;36' 'prompt')" $'\033[1;36mprompt\033[0m'; eq "$(paint 2 31 'error' 2>&1)" $'\033[31merror\033[0m' ); ok 'ANSI colors and reset sequences'
printf 'All %s tests passed.\n' "$n"

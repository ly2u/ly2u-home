#!/bin/bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
ROOT=$(mktemp -d); trap 'rm -rf "$ROOT"' EXIT
SCRIPT=$PWD/public/ssh
export SCRIPT
case_run(){
    local name=$1 expected=$2; shift 2
    local f=$ROOT/$name; mkdir -p "$f/sshd_config.d" "$f/keys"
    printf 'Include %s/sshd_config.d/*.conf\nPort 22\nPasswordAuthentication yes\n' "$f" > "$f/sshd_config"
    printf 'ssh-ed25519 OLD old\n' > "$f/keys/authorized_keys"
    printf '22\n' > "$f/live"; : > "$f/calls"
    if [[ $name == multi || $name == cancel ]]; then printf 'Port 21445\nX11Forwarding no\n' > "$f/sshd_config.d/original.conf"; printf '22\n21445\n' > "$f/live"; fi
    cp -a "$f/sshd_config" "$f/original"; cp -a "$f/keys/authorized_keys" "$f/original.key"
    printf '%s\n' "$@" > "$f/answers"
    cat > "$f/mock-sshd" <<'MOCK'
#!/bin/bash
[[ $1 == -t ]] || exit 2
if [[ $MOCK_CASE == syntax ]] && grep -q '^Port 21444$' "$FIXTURE/sshd_config"; then exit 1; fi
exit 0
MOCK
    chmod +x "$f/mock-sshd"
    local rc=0
    FIXTURE="$f" MOCK_CASE="$name" bash -s > "$f/output" 2>&1 <<'MOCK' || rc=$?
source "$SCRIPT"
MAIN=$FIXTURE/sshd_config; MANAGED=$FIXTURE/sshd_config.d/00-ssh-manager-ports.conf; AUTH=$FIXTURE/keys/authorized_keys; SOCKET=$FIXTURE/socket.conf
SSHD=$FIXTURE/mock-sshd; SSH_DEFAULT=$FIXTURE/default; LOCK=$FIXTURE/lock; RUNDIR=$FIXTURE/run; BACKUP_BASE=$FIXTURE
export FIXTURE MOCK_CASE
require_root(){ :; }; open_terminal(){ exec 8<"$FIXTURE/answers"; }; chown(){ :; }
ask(){ printf 'PROMPT: %s\n' "$1"; IFS= read -r REPLY <&8 || fail 'mock input exhausted'; trim "$REPLY"; }
ssh-keygen(){ local line; IFS= read -r line; [[ $line != *INVALID* ]] || return 1; printf '256 SHA256:mock %s (ED25519)\n' "$line"; }
curl(){ case $MOCK_CASE in multikey|badchoice) printf '%s\n' 'ssh-ed25519 OTHER other' 'ssh-ed25519 INVALID invalid' 'ssh-ed25519 NEW ly2u';; fetchfail) return 1;; nokeys) echo 'not a key';; *) echo 'ssh-ed25519 NEW ly2u';; esac; }
prop(){ case $2 in ExecStart) echo 'argv[]=/usr/sbin/sshd -D $SSHD_OPTS ;';; Environment|EnvironmentFiles) :;; *) return 1;; esac; }
active(){ [[ $1 == ssh.service ]]; }
effective(){
    scan
    local p ports; ports=$(for p in "${PORTMAP[@]}"; do printf '%s\n' "$p"; done | sort -nu); ports=${ports:-22}; printf '%s\n' "$ports" | awk '{print "port " $0}'
    echo 'authorizedkeysfile .ssh/authorized_keys .ssh/authorized_keys2'
    if grep -q '^# BEGIN SSH MANAGER AUTH$' "$MAIN"; then printf '%s\n' 'pubkeyauthentication yes' 'permitrootlogin without-password' 'passwordauthentication no' 'kbdinteractiveauthentication no' 'authenticationmethods publickey'; else printf '%s\n' 'pubkeyauthentication yes' 'permitrootlogin yes' 'passwordauthentication yes' 'kbdinteractiveauthentication yes' 'authenticationmethods any'; fi
}
ss(){ while IFS= read -r p; do echo "LISTEN 0 128 0.0.0.0:$p 0.0.0.0:* users:((\"sshd\",pid=10,fd=3))"; done < "$FIXTURE/live"; }
systemctl(){ echo "$*" >> "$FIXTURE/calls"; case $1 in reload|start) if [[ $MOCK_CASE == reloadfail && ! -e $FIXTURE/failed ]]; then touch "$FIXTURE/failed"; return 1; fi; effective | ports_of > "$FIXTURE/live";; *) return 1;; esac; }
main ly2u
MOCK
    if [[ $expected == pass && $rc != 0 || $expected == fail && $rc == 0 ]]; then cat "$f/output" >&2; echo "unexpected exit for $name: $rc" >&2; exit 1; fi
    case $name in
        keyonly|multikey|badchoice) cmp "$f/original" "$f/sshd_config"; [[ ! -s $f/calls ]]; grep -Fxq 'ssh-ed25519 NEW ly2u' "$f/keys/authorized_keys"; grep -Fxq 'ssh-ed25519 OLD old' "$f/keys/authorized_keys";;
        defaultauth) grep -Fxq 'PasswordAuthentication no' "$f/sshd_config"; [[ $(cat "$f/live") == 22 && $(cat "$f/calls") == 'reload ssh.service' ]];;
        multi) [[ $(cat "$f/live") == $'21444\n21445' ]]; grep -Fxq '# SSH Manager: Port 22' "$f/sshd_config"; grep -Fxq '# SSH Manager: Port 21445' "$f/sshd_config.d/original.conf"; grep -Fxq 'X11Forwarding no' "$f/sshd_config.d/original.conf"; [[ $(cat "$f/sshd_config.d/00-ssh-manager-ports.conf") == $'# Managed by SSH Manager v2\nPort 21444\nPort 21445' ]]; [[ $(cat "$f/calls") == $'reload ssh.service\nreload ssh.service' ]];;
        fetchfail|nokeys) cmp "$f/original" "$f/sshd_config"; cmp "$f/original.key" "$f/keys/authorized_keys"; [[ ! -s $f/calls ]]; ! grep -q '请输入新端口' "$f/output";;
        cancel|syntax|reloadfail) cmp "$f/original" "$f/sshd_config"; cmp "$f/original.key" "$f/keys/authorized_keys"; [[ ! -e $f/sshd_config.d/00-ssh-manager-ports.conf ]]; if [[ $name == cancel ]]; then [[ $(cat "$f/live") == $'22\n21445' ]]; grep -Fxq 'Port 21445' "$f/sshd_config.d/original.conf"; else [[ $(cat "$f/live") == 22 ]]; fi; grep -q '已恢复原配置' "$f/output";;
    esac
    if [[ $name == multikey || $name == badchoice ]]; then
        awk '/PROMPT: 请选择公钥序号/{if(!key)key=NR} /PROMPT: 请输入新端口/{port=NR} /PROMPT: 是否禁用 SSH 密码登录/{auth=NR} END{exit !(key && key<port && port<auth)}' "$f/output"
        grep -Fq '发现 2 个有效公钥' "$f/output"
        grep -Fq '已选择公钥 [2]' "$f/output"
        ! grep -q 'ssh-ed25519 OTHER' "$f/keys/authorized_keys"
        if [[ $name == badchoice ]]; then grep -q '序号无效' "$f/output"; fi
    elif [[ $name == keyonly ]]; then
        awk '/仅有一个有效公钥，自动选择/{key=NR} /PROMPT: 请输入新端口/{port=NR} END{exit !(key && key<port)}' "$f/output"
    fi
    printf 'PASS workflow %s\n' "$name"
}
case_run keyonly pass '' n y y n
case_run defaultauth pass '' '' y y n
case_run multi pass '21444，21445' n '' y y y n
case_run cancel fail '21444，21445' n '' y n
case_run syntax fail '21444' n y
case_run reloadfail fail '21444' n y
case_run multikey pass 2 '' n y y n
case_run badchoice pass 3 0 abc 2 '' n y y n
case_run fetchfail fail ''
case_run nokeys fail ''
printf 'All 10 workflow tests passed (mocked SSH/systemd).\n'

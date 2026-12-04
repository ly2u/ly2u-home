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
curl(){
    local url=${!#}
    printf '%s\n' "$url" >> "$FIXTURE/fetches"
    case $url in
        https://github.com/ly2u.keys)
            case $MOCK_CASE in
                multikey|badchoice) printf '%s\n' 'ssh-ed25519 OTHER other' 'ssh-ed25519 INVALID invalid' 'ssh-ed25519 NEW ly2u';;
                fetchfail|fallback|fallbackmulti|fallbackreject|manual|manualinvalid|manualreject|fallbackredirect|fallbackinvalid) return 28;;
                nokeys|directinvalid) echo 'not a key';;
                directredirect) printf 'ssh-ed25519 NEW ly2u\n302'; return 0;;
                *) echo 'ssh-ed25519 NEW ly2u';;
            esac;;
        https://ly2u.com/keys/ly2u)
            case $MOCK_CASE in
                fallback|fallbackreject|directinvalid|directredirect) echo 'ssh-ed25519 NEW ly2u';;
                fallbackmulti) printf '%s\n' 'ssh-ed25519 OTHER other' 'ssh-ed25519 NEW ly2u';;
                fallbackinvalid|nokeys) echo 'ssh-ed25519 INVALID invalid';;
                fallbackredirect) printf 'ssh-ed25519 NEW ly2u\n302'; return 0;;
                *) return 28;;
            esac;;
        *) return 99;;
    esac
    printf '\n200'
}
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
if [[ $MOCK_CASE == baduser ]]; then main "../evil"; else main ly2u; fi
MOCK
    if [[ $expected == pass && $rc != 0 || $expected == fail && $rc == 0 ]]; then cat "$f/output" >&2; echo "unexpected exit for $name: $rc" >&2; exit 1; fi
    case $name in
        keyonly|multikey|badchoice|fallback|fallbackmulti|manual|manualinvalid|directinvalid|directredirect) cmp "$f/original" "$f/sshd_config"; [[ ! -s $f/calls ]]; grep -Fxq 'ssh-ed25519 NEW ly2u' "$f/keys/authorized_keys"; grep -Fxq 'ssh-ed25519 OLD old' "$f/keys/authorized_keys";;
        defaultauth) grep -Fxq 'PasswordAuthentication no' "$f/sshd_config"; [[ $(cat "$f/live") == 22 && $(cat "$f/calls") == 'reload ssh.service' ]];;
        multi) [[ $(cat "$f/live") == $'21444\n21445' ]]; grep -Fxq '# SSH Manager: Port 22' "$f/sshd_config"; grep -Fxq '# SSH Manager: Port 21445' "$f/sshd_config.d/original.conf"; grep -Fxq 'X11Forwarding no' "$f/sshd_config.d/original.conf"; [[ $(cat "$f/sshd_config.d/00-ssh-manager-ports.conf") == $'# Managed by SSH Manager v2\nPort 21444\nPort 21445' ]]; [[ $(cat "$f/calls") == $'reload ssh.service\nreload ssh.service' ]];;
        fetchfail|nokeys|fallbackreject|manualreject|fallbackredirect|fallbackinvalid|baduser) cmp "$f/original" "$f/sshd_config"; cmp "$f/original.key" "$f/keys/authorized_keys"; [[ ! -s $f/calls ]]; ! grep -q '请输入新端口' "$f/output";;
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
    grep -Fq '请勿关闭当前 SSH 窗口' "$f/output"
    case $name in
        keyonly|multikey|badchoice|defaultauth|multi|cancel|syntax|reloadfail) [[ $(cat "$f/fetches") == 'https://github.com/ly2u.keys' ]];;
        baduser) [[ ! -e $f/fetches ]];;
        *) [[ $(cat "$f/fetches") == $'https://github.com/ly2u.keys\nhttps://ly2u.com/keys/ly2u' ]];;
    esac
    case $name in
        fallback|fallbackmulti|directinvalid|directredirect) grep -Fq 'Cloudflare 备用接口获取成功' "$f/output"; grep -Fq '已核对并信任该公钥指纹' "$f/output";;
        manual|manualinvalid) grep -Fq '公钥获取方式：手动输入' "$f/output"; grep -Fq '已核对并信任该公钥指纹' "$f/output";;
        fallbackreject|manualreject) grep -Fq '未确认公钥指纹，已取消' "$f/output";;
        fallbackredirect|fallbackinvalid|fetchfail|nokeys) grep -Fq '未获取到有效公钥，已取消' "$f/output";;
    esac
    if [[ $name == fallbackmulti ]]; then grep -Fq '已选择公钥 [2]' "$f/output"; ! grep -q 'ssh-ed25519 OTHER' "$f/keys/authorized_keys"; fi
    if [[ $name == manualinvalid ]]; then grep -Fq '公钥格式无效' "$f/output"; fi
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
case_run fallback pass y '' n y y n
case_run fallbackmulti pass 2 y '' n y y n
case_run fallbackreject fail ''
case_run manual pass 'ssh-ed25519 NEW ly2u' y '' n y y n
case_run manualinvalid pass 'not a key' 'ssh-ed25519 NEW ly2u' y '' n y y n
case_run manualreject fail 'ssh-ed25519 NEW ly2u' n
case_run fallbackredirect fail ''
case_run fallbackinvalid fail ''
case_run directinvalid pass y '' n y y n
case_run directredirect pass y '' n y y n
case_run baduser fail ''
printf 'All 21 workflow tests passed (mocked SSH/systemd).\n' 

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
    mkdir "$f/ssh-manager-backup.user"; echo untouched > "$f/ssh-manager-backup.user/data"
    if [[ $name == multi || $name == cancel ]]; then printf 'Port 21445\nX11Forwarding no\n' > "$f/sshd_config.d/original.conf"; printf '22\n21445\n' > "$f/live"; fi
    if [[ $name == duplicate ]]; then printf 'ssh-ed25519 NEW ly2u\n' >> "$f/keys/authorized_keys"; fi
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
mktemp(){ local result; result=$(command mktemp "$@") || return; if [[ $result == "$FIXTURE"/ly2u-ssh-manager.* ]]; then printf '%s\n' "$result" >> "$FIXTURE/backup-paths"; fi; printf '%s\n' "$result"; }
require_root(){ :; }; open_terminal(){ exec 8<"$FIXTURE/answers"; }; chown(){ :; }
ask(){ [[ $# == 1 ]] || fail 'unexpected prompt timeout'; printf 'PROMPT: %s\n' "$1"; IFS= read -r REPLY <&8 || fail 'mock input exhausted'; trim "$REPLY"; }
ssh-keygen(){ local line; IFS= read -r line; [[ $line != *INVALID* ]] || return 1; printf '256 SHA256:mock %s (ED25519)\n' "$line"; }
curl(){
    local url=${!#}
    printf '%s\n' "$url" >> "$FIXTURE/fetches"
    case $url in
        https://github.com/ly2u.keys)
            case $MOCK_CASE in
                multikey|badchoice) printf '%s\n' 'ssh-ed25519 OTHER other' 'ssh-ed25519 INVALID invalid' 'ssh-ed25519 NEW ly2u';;
                fetchfail|fallback|fallbackmulti|fallbackreject|fallbackreplace|manual|manualinvalid|manualreject|fallbackredirect|fallbackinvalid) return 28;;
                nokeys|directinvalid) echo 'not a key';;
                directredirect) printf 'ssh-ed25519 NEW ly2u\n302'; return 0;;
                *) echo 'ssh-ed25519 NEW ly2u';;
            esac;;
        https://ly2u.com/keys/ly2u)
            case $MOCK_CASE in
                fallback|fallbackreject|fallbackreplace|directinvalid|directredirect) echo 'ssh-ed25519 NEW ly2u';;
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
systemctl(){ if [[ $MOCK_CASE == rollbackfail ]]; then return 1; fi; echo "$*" >> "$FIXTURE/calls"; case $1 in reload|start) if [[ $MOCK_CASE == reloadfail && ! -e $FIXTURE/failed ]]; then touch "$FIXTURE/failed"; return 1; fi; effective | ports_of > "$FIXTURE/live";; *) return 1;; esac; }
if [[ $MOCK_CASE == baduser ]]; then main "../evil"; else main ly2u; fi
MOCK
    if [[ $expected == pass && $rc != 0 || $expected == fail && $rc == 0 ]]; then cat "$f/output" >&2; echo "unexpected exit for $name: $rc" >&2; exit 1; fi
    case $name in
        keyonly|multikey|badchoice|fallback|fallbackmulti|manual|manualinvalid|directinvalid|directredirect|duplicate|sameport|badmode) cmp "$f/original" "$f/sshd_config"; [[ ! -s $f/calls ]]; grep -Fxq 'ssh-ed25519 NEW ly2u' "$f/keys/authorized_keys"; grep -Fxq 'ssh-ed25519 OLD old' "$f/keys/authorized_keys";;
        replace|fallbackreplace) cmp "$f/original" "$f/sshd_config"; [[ ! -s $f/calls && $(cat "$f/keys/authorized_keys") == 'ssh-ed25519 NEW ly2u' ]];;
        addport) [[ $(cat "$f/live") == $'22\n21444' && $(cat "$f/calls") == 'reload ssh.service' ]];;
        defaultauth) grep -Fxq 'PasswordAuthentication no' "$f/sshd_config"; [[ $(cat "$f/live") == 22 && $(cat "$f/calls") == 'reload ssh.service' ]];;
        multi) [[ $(cat "$f/live") == $'21444\n21445' ]]; grep -Fxq '# SSH Manager: Port 22' "$f/sshd_config"; grep -Fxq '# SSH Manager: Port 21445' "$f/sshd_config.d/original.conf"; grep -Fxq 'X11Forwarding no' "$f/sshd_config.d/original.conf"; [[ $(cat "$f/sshd_config.d/00-ssh-manager-ports.conf") == $'# Managed by SSH Manager v2\nPort 21444\nPort 21445' ]]; [[ $(cat "$f/calls") == $'reload ssh.service\nreload ssh.service' ]];;
        rollbackfail) cmp "$f/original" "$f/sshd_config"; cmp "$f/original.key" "$f/keys/authorized_keys"; grep -Fq '回滚未完全成功' "$f/output";;
        fetchfail|nokeys|fallbackreject|manualreject|fallbackredirect|fallbackinvalid|baduser) cmp "$f/original" "$f/sshd_config"; cmp "$f/original.key" "$f/keys/authorized_keys"; [[ ! -s $f/calls ]]; if grep -q '请输入新端口' "$f/output"; then exit 1; fi;;
        cancel|syntax|reloadfail|replacecancel|replaceportcancel) cmp "$f/original" "$f/sshd_config"; cmp "$f/original.key" "$f/keys/authorized_keys"; [[ ! -e $f/sshd_config.d/00-ssh-manager-ports.conf ]]; if [[ $name == cancel ]]; then [[ $(cat "$f/live") == $'22\n21445' ]]; grep -Fxq 'Port 21445' "$f/sshd_config.d/original.conf"; else [[ $(cat "$f/live") == 22 ]]; fi; grep -q '已恢复原配置' "$f/output";;
    esac
    if [[ $name == multikey || $name == badchoice ]]; then
        awk '/PROMPT: 请选择公钥序号/{if(!key)key=NR} /PROMPT: 请输入新端口/{port=NR} /PROMPT: 是否禁用 SSH 密码登录/{auth=NR} END{exit !(key && key<port && port<auth)}' "$f/output"
        grep -Fq '发现 2 个有效公钥' "$f/output"
        grep -Fq '已选择公钥 [2]' "$f/output"
        if grep -q 'ssh-ed25519 OTHER' "$f/keys/authorized_keys"; then exit 1; fi
        if [[ $name == badchoice ]]; then grep -q '序号无效' "$f/output"; fi
    elif [[ $name == keyonly ]]; then
        awk '/仅有一个有效公钥，自动选择/{key=NR} /PROMPT: 请输入新端口/{port=NR} END{exit !(key && key<port)}' "$f/output"
    fi
    grep -Fq '请勿关闭当前 SSH 窗口' "$f/output"
    if [[ $expected == pass ]]; then
        [[ $(grep -c 'PROMPT: 新窗口登录是否正常' "$f/output") == 1 ]]
        if [[ $name == multi ]]; then [[ $(grep -c 'PROMPT: 所有目标端口均已' "$f/output") == 1 ]]; elif grep -q 'PROMPT: 所有目标端口均已' "$f/output"; then echo "unexpected extra port confirmation: $name" >&2; exit 1; fi
        if grep -Eq 'PROMPT: (已用新公钥|替换后登录|是否仅保留)' "$f/output"; then echo "unexpected legacy confirmation: $name" >&2; exit 1; fi
        grep -Fq 'ssh-ed25519 NEW ly2u' "$f/output"
    fi
    if [[ $name == duplicate ]]; then cmp "$f/original.key" "$f/keys/authorized_keys"; fi
    if [[ $name == badmode ]]; then grep -Fq '请输入 1 或 2' "$f/output"; fi
    if [[ $name == replacecancel || $name == replaceportcancel ]]; then grep -Fxq 'ssh-ed25519 OLD old' "$f/keys/authorized_keys"; fi
    case $name in
        keyonly|multikey|badchoice|defaultauth|multi|cancel|syntax|reloadfail|rollbackfail|replace|replacecancel|replaceportcancel|duplicate|sameport|badmode|addport) [[ $(cat "$f/fetches") == 'https://github.com/ly2u.keys' ]];;
        baduser) [[ ! -e $f/fetches ]];;
        *) [[ $(cat "$f/fetches") == $'https://github.com/ly2u.keys\nhttps://ly2u.com/keys/ly2u' ]];;
    esac
    case $name in
        fallback|fallbackmulti|fallbackreplace|directinvalid|directredirect) grep -Fq 'Cloudflare 备用接口获取成功' "$f/output"; grep -Fq '确认公钥可信后请选择' "$f/output";;
        manual|manualinvalid) grep -Fq '请输入 SSH 公钥' "$f/output"; grep -Fq '确认公钥可信后请选择' "$f/output";;
        fallbackreject|manualreject) grep -Fq '未确认公钥可信，已取消' "$f/output";;
        fallbackredirect|fallbackinvalid|fetchfail|nokeys) grep -Fq '未获取到有效公钥，已取消' "$f/output";;
    esac
    if [[ $name == fallbackmulti ]]; then grep -Fq '已选择公钥 [2]' "$f/output"; if grep -q 'ssh-ed25519 OTHER' "$f/keys/authorized_keys"; then exit 1; fi; fi
    if [[ $name == manualinvalid ]]; then grep -Fq '公钥格式无效' "$f/output"; fi
    [[ $(cat "$f/ssh-manager-backup.user/data") == untouched ]]
    if [[ $name == rollbackfail ]]; then
        b=$(cat "$f/backup-paths"); [[ -d $b && -s $b/manifest.tsv && $(stat -c %a "$b") == 700 ]]; grep -Fq "$b" "$f/output"
    else
        if compgen -G "$f/ly2u-ssh-manager.*" >/dev/null; then echo "unexpected retained backup: $name" >&2; exit 1; fi
    fi
    if [[ $name == duplicate ]]; then [[ ! -e $f/backup-paths ]]; fi
    if [[ $name == keyonly || $name == replacecancel ]]; then [[ -s $f/backup-paths ]]; fi
    if compgen -G "$f/ly2u-ssh-work.*" >/dev/null; then exit 1; fi
    printf 'PASS workflow %s\n' "$name"
}
case_run keyonly pass '' '' n ''
case_run defaultauth pass '' '' '' y
case_run multi pass '' '21444，21445' n '' '' ''
case_run cancel fail '' '21444，21445' n '' n
case_run syntax fail '' '21444' n
case_run reloadfail fail '' '21444' n
case_run multikey pass 2 '' '' n y
case_run badchoice pass 3 0 abc 2 '' '' n y
case_run fetchfail fail ''
case_run nokeys fail ''
case_run fallback pass 1 '' n y
case_run fallbackmulti pass 2 1 '' n y
case_run fallbackreject fail ''
case_run manual pass 'ssh-ed25519 NEW ly2u' 1 '' n y
case_run manualinvalid pass 'not a key' 'ssh-ed25519 NEW ly2u' 1 '' n y
case_run manualreject fail 'ssh-ed25519 NEW ly2u' ''
case_run fallbackredirect fail ''
case_run fallbackinvalid fail ''
case_run directinvalid pass 1 '' n y
case_run directredirect pass 1 '' n y
case_run baduser fail ''
case_run replace pass 2 '' n ''
case_run replacecancel fail 2 '' '' n
case_run replaceportcancel fail 2 '21444' n n
case_run duplicate pass '' '' n y
case_run sameport pass '' 22 n y
case_run badmode pass 3 1 '' n y
case_run addport pass '' '22,21444' n y
case_run fallbackreplace pass 2 '' n y
case_run rollbackfail fail 2 '' '' n
printf 'All 30 workflow tests passed (mocked SSH/systemd).\n' 

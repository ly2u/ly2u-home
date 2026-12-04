# LY2U Home

个人主页与实用运维工具。Personal homepage and practical server administration tools.

- Homepage: https://ly2u.com/
- SSH Manager: https://ly2u.com/ssh

## SSH Manager v2.3.2 (testing)

适用于标准 Debian/Ubuntu OpenSSH systemd 环境。使用 Bash 和系统常用命令（OpenSSH、curl、iproute2/ss、systemctl、flock、awk、GNU coreutils 等），**不需要 Python、Node.js 或其他语言运行时**，不会自动安装软件包。

先显示完整 GitHub 公钥并选择（单个有效公钥自动选择），然后选择新增并保留其他公钥（默认）或仅保留选定公钥，再设置端口和认证策略。两个模式只管理 root 的标准 `authorized_keys` 文件，不清除其他用户或其他授权文件。优先请求 GitHub 官方接口，连接失败、HTTP 非 200 或没有有效公钥时尝试 `https://ly2u.com/keys/<username>`；两个接口均未取得有效公钥时允许手动输入单条 SSH 公钥（回车取消）。备用接口及手动输入须先核对完整可信公钥，再明确选择管理方式（回车取消），无需另行确认指纹。备用接口并不独立证明公钥归属，不接受私钥。支持多端口、中英文逗号、默认禁用密码及键盘交互认证、配置备份及回滚。端口输入留空不会修改端口配置；单一 Port 来源直接更新，多来源经确认后统一管理。复杂自定义配置会被拒绝。选择保留现有认证策略时不会改变密码认证配置。

> **兼容性与安全提示：** 本脚本仅基于作者已有环境进行测试，不保证其他系统版本、网络环境或自定义 SSH 配置均能正常运行。请自行评估风险，建议先在测试服务器上验证。
>
> **修改 SSH 配置后，请勿关闭当前 SSH 窗口。务必另开一个新窗口，使用选定私钥及目标端口测试实际登录，确认完全正常后再关闭原窗口。** 执行前检查防火墙、保留原有授权密钥并准备云平台救援控制台。备份及自动回滚依赖脚本进程，不能保证在所有故障情况下恢复连接。

脚本自动备份、检查配置和监听状态，通常只需最后另开窗口验证一次登录；如果需要移除旧监听端口，则保留新旧端口过渡测试。登录确认回车默认正常，输入 n 回滚，不设等待超时；终端关闭或异常退出时仍尝试回滚。仅在实际修改文件时创建 `/var/tmp/ly2u-ssh-manager.XXXXXX` 临时备份（权限 700）；成功完成或成功回滚后删除本次备份，回滚失败时保留并提示路径。不会清理旧版本备份或用户其他文件。系统临时文件清理策略可能删除遗留备份，不能作为长期备份。终端支持 ANSI 彩色提示（设置 `NO_COLOR=1` 或重定向时无颜色）。新版的全部发行版及网络组合未经过实机验证。

下载并审查脚本后执行：

```bash
curl -fsSL https://ly2u.com/ssh -o /tmp/ssh-manager.sh && bash /tmp/ssh-manager.sh ly2u
```

也支持 `bash <(curl -fsSL https://ly2u.com/ssh) ly2u`，但完整下载后审查更安全。

## Cloudflare Pages

连接本仓库，生产分支 `main`，框架预设 None，根目录留空，构建命令 `bash scripts/check.sh`，构建输出目录 `public`。测试通过才发布。静态资源仅从 `public` 目录部署；`functions/keys/[username].js` 提供公钥备用接口，`public/_routes.json` 将函数调用限定在 `/keys/*`。无需额外 API Token 或独立 Worker。接口仅 GET、固定 GitHub 上游、拒绝重定向、限制响应体、禁止缓存且不转发用户凭据。Cloudflare Functions 可能受套餐调用限额约束。

本地验证（Linux/WSL）：`bash scripts/check.sh`。27 项 Bash 配置/函数测试、30 项模拟 SSH 工作流测试及 13 项 Node.js 备用接口测试。Node.js 仅用于构建期接口测试，VPS 无需安装。测试不操作真实 SSH 服务，接口测试模拟上游网络，不能替代各发行版实机连接及 Cloudflare 线上验证。

## Files

- `public/index.html`: homepage
- `public/ssh`: SSH Manager source and distribution endpoint
- `functions/keys/[username].js`: restricted GitHub public-key relay
- `public/_routes.json`: invoke Functions only for `/keys/*`
- `public/_headers`: endpoint response headers
- `public/404.html`: explicit missing-resource response
- `tests/`: isolated Bash regression and simulated workflow tests
- `scripts/check.sh`: build validation

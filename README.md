# LY2U Home

个人主页与实用运维工具。Personal homepage and practical server administration tools.

- Homepage: https://ly2u.com/
- SSH Manager: https://ly2u.com/ssh

## SSH Manager v2.1.1 (testing)

适用于标准 Debian/Ubuntu OpenSSH systemd 环境。使用 Bash 和系统常用命令（OpenSSH、curl、iproute2/ss、systemctl、flock、awk、GNU coreutils 等），**不需要 Python、Node.js 或其他语言运行时**，不会自动安装软件包。

先获取并选择 GitHub 公钥（单个有效公钥自动选择），再设置端口和认证策略。支持多端口、中英文逗号、默认禁用密码及键盘交互认证、配置备份及回滚。端口输入留空不会修改端口配置；单一 Port 来源直接更新，多来源经确认后统一管理。复杂自定义配置会被拒绝。选择保留现有认证策略时不会改变密码认证配置。

执行前确保新公钥能够登录 root、云防火墙放行目标端口，并具备控制台救援通道。脚本先追加新密钥，保留当前连接并按提示从另一个窗口使用新私钥实测登录。自动回滚依赖脚本进程，不能替代救援控制台。

下载并审查脚本后执行：

```bash
curl -fsSL https://ly2u.com/ssh -o /tmp/ssh-manager.sh && bash /tmp/ssh-manager.sh ly2u
```

也支持 `bash <(curl -fsSL https://ly2u.com/ssh) ly2u`，但完整下载后审查更安全。

## Cloudflare Pages

连接本仓库，生产分支 `main`，框架预设 None，根目录留空，构建命令 `bash scripts/check.sh`，构建输出目录 `public`。测试通过才发布。仅 public 目录对外部署。无需额外 API Token 用于原生 Git 集成。

本地验证（Linux/WSL）：`bash scripts/check.sh`。全部检查均为 Bash；25 项配置/函数测试和 10 项模拟流程测试覆盖端口解析、单/多文件修改、服务调用、回滚等。测试不操作真实 SSH 服务，不能替代 Debian/Ubuntu 实机连接验证。

## Files

- `public/index.html`: homepage
- `public/ssh`: SSH Manager source and distribution endpoint
- `public/_headers`: endpoint response headers
- `public/404.html`: explicit missing-resource response
- `tests/`: isolated Bash regression and simulated workflow tests
- `scripts/check.sh`: build validation

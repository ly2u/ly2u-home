# LY2U Home

个人主页与实用运维工具。Personal homepage and practical server administration tools.

- Homepage: https://ly2u.com/
- SSH Manager: https://ly2u.com/ssh (after deployment)

## SSH Manager v2.0 (testing)

适用于标准 Debian/Ubuntu OpenSSH systemd 环境，需 root、Bash、Python 3、curl、ss 和 OpenSSH 工具。复杂配置会被拒绝。支持 GitHub 公钥选择、多端口、中英文逗号、默认禁用密码登录、备份及回滚。保留当前连接并实际测试新连接，确保有控制台救援通道。自动回滚依赖脚本进程，不能替代救援控制台。16 项隔离/模拟测试不代表已完成各发行版实机测试。

下载并审查脚本后执行：

```bash
curl -fsSL https://ly2u.com/ssh -o /tmp/ssh-manager.sh && bash /tmp/ssh-manager.sh ly2u
```

也支持 `bash <(curl -fsSL https://ly2u.com/ssh) ly2u`，但完整下载后审查更安全。

## Cloudflare Pages

连接本仓库，生产分支 `main`，框架预设 None，根目录留空，构建命令 `bash scripts/check.sh`，构建输出目录 `public`。测试通过才发布。仅 public 目录对外部署。若现有 Direct Upload 项目无法连接 Git，请保留现有站点，另行配置部署方式。无需额外 API Token 用于原生 Git 集成。

本地验证（Linux/WSL）：`bash scripts/check.sh`。Python 3 无第三方依赖。

## Files

- `public/index.html`: recovered original homepage
- `public/ssh`: SSH Manager source and distribution endpoint
- `public/_headers`: endpoint response headers
- `public/404.html`: explicit missing-resource response
- `tests/`: isolated regression tests
- `scripts/check.sh`: build validation

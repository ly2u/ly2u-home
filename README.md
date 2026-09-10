# LY · to you

纯 HTML/CSS 个人主页，正式域名 `https://ly2u.com/`，不依赖前端框架或第三方字体服务。

## 本地

Node.js 22 或更高版本，无 npm 第三方依赖：

```sh
npm run dev
npm run build
```

预览地址 http://127.0.0.1:4310/ ，构建目录 `dist/`。

## Cloudflare Pages

创建 Git 集成的 Pages 项目，选择本仓库：

- 生产分支：`main`
- 框架：None
- 构建命令：`npm run build`
- 输出目录：`dist`
- 环境变量：`NODE_VERSION=22`

在 Pages 项目的 Custom domains 中添加 `ly2u.com`，由 Cloudflare 设置需要的 DNS。已获允许替换原域名停放页记录；操作前确认仅针对停放页相关记录，保留邮箱和其他无关记录。以后推送 main 自动上线。

GitHub Actions 也会独立构建并保留可下载产物。首次 Pages 发布和自定义域名生效之前，不能将本地构建当成已上线。

## 修改

改文字：`public/index.html`。改外观：`public/style.css`。新页面需要在 `scripts/build.mjs` 加入复制列表。博客是独立站点 `blog.ly2u.com`；待博客正式发布后跨站链接才可访问。

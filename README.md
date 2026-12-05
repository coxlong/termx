# TermX

TermX 是一个 Android SSH 客户端，支持密码和私钥登录、多标签终端，以及连接服务器上的 tmux 持久会话。

## 安装

打开 [GitHub Releases](https://github.com/coxlong/termx/releases/latest)，下载 `TermX-v*.apk` 并在 Android 手机上打开安装。每个正式版都附有 `.sha256` 文件，可用于校验下载的 APK。

## 连接第一台主机

1. 打开 TermX，点「添加主机」。输入服务器地址、SSH 端口（默认 `22`）和用户名，选择密码或 SSH 私钥认证。
2. 保存并打开该主机。首次连接时，先通过服务器控制台或管理员核对主机指纹，再确认信任。
3. 如需断线后继续使用原来的会话，请先确认服务器已安装 tmux，再启用主机配置中的「默认开启 tmux」。

临时登录可以用「快速连接」。

## 反馈问题

请在 [GitHub Issues](https://github.com/coxlong/termx/issues) 提交问题，附上「设置 → 应用版本」中的版本号、Android 版本、复现步骤和错误提示。分享截图或日志前，请移除密码、私钥和服务器等敏感信息。

# Velun

简体中文 · [English](README.en.md)

**为 Mac 打造的私人影音播放器。** Velun 的海报墙、剧集详情和播放操作受到 Infuse 启发。如果你喜欢 Infuse 的浏览和续播体验，想用一款开源的 macOS 应用管理本地或 NAS 片库，可以试试 Velun。这是独立项目，与 Infuse 和 Firecore 无关联。

## 界面截图

![Velun 海报墙，展示 Blender 开放电影的真实海报](docs/screenshots/library.jpg)

![Velun 影片详情，展示 Tears of Steel 的剧照和续播按钮](docs/screenshots/details.jpg)

[封面与剧照来源及许可](docs/screenshots/CREDITS.md)

## 功能

- **本地与 NAS 片库** · 添加本地文件夹、SMB、WebDAV 或 Alist，也支持连接 Jellyfin、Emby 和 Plex。
- **海报墙与剧集** · 查看海报和演职员信息、收藏、按季选集、保存观看进度和续播。
- **多格式播放** · 使用 AVFoundation 和 libmpv，支持 MKV、音轨与字幕选择、HDR10 / HLG、Dolby Vision Profile 5 原文件播放，以及兼容片源的 AirPlay。

## 下载与构建

打开 [GitHub Releases](https://github.com/superzhang/Velun/releases)，查看相应版本的下载内容和系统要求。目前的构建面向 Apple Silicon，应用包最低要求 macOS 27.2。

从源码运行需要 Xcode 和 Homebrew：

```sh
brew install mpv ffmpeg rclone meson ninja
bash scripts/build-mpv.sh
export LUMA_MPV_PREFIX="$PWD/.build/velun-mpv"
swift run
swift test
```

使用 `LUMA_ADHOC_SIGNING=1 ./scripts/build-app.sh` 生成预览应用包。Ad hoc 签名无需开发者账号或签名证书，因此没有签名证书到期的问题。GitHub 下载的版本首次打开时，macOS 可能要求在「系统设置 → 隐私与安全性」为 Velun 选择「仍要打开」。换版本时系统也可能要求重新授权钥匙串访问。 [Apple 的打开方式](https://support.apple.com/zh-cn/102445)

若本机已有签名证书，可用 `./scripts/build-app.sh` 保持稳定的签名身份，多张证书可用 `LUMA_SIGNING_IDENTITY` 指定。应用包默认生成在上一级目录，名为 `Velun.app`。

发布签名可使用 `LUMA_DISTRIBUTION_SIGNING=1 ./scripts/build-app.sh`，需要安装 Developer ID Application 证书。若同时设置 `LUMA_NOTARY_PROFILE` 为已存入钥匙串的 `notarytool` 配置名，脚本会向 Apple 提交公证并将票据附加到应用。

## 配置 TMDB 海报

播放视频无需 TMDB。要自动匹配海报和影片信息，请用自己的 TMDB 账户申请凭据。项目和发布包均不提供预置凭据。

1. 登录 TMDB，在 [账户的 API 设置](https://www.themoviedb.org/settings/api) 申请 API 凭据。
2. 复制 **API Read Access Token（读取访问令牌）**。Velun 的输入框接受这个令牌。
3. 在 Velun 打开 **偏好设置 → TMDB → 海报与影片信息 → 读取访问令牌**，粘贴后点击 **保存令牌**。随后可开启自动匹配，或点击「为未匹配视频查找海报」。

令牌仅存入本机 macOS 钥匙串。申请与认证说明见 [TMDB 官方文档](https://developer.themoviedb.org/docs/authentication-application)。

## 许可证

Velun 源码采用 [GPL-3.0-or-later](LICENSE)。依赖、TMDB 数据和图标的来源与许可见 [THIRD_PARTY.md](THIRD_PARTY.md)。

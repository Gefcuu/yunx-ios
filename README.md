<div align="center">

<img src="assets/icon/app_icon.png" width="96" height="96" alt="云析 YunX iOS 图标" />

# 云析 · YunX（iOS 移植版）

**网盘 / 视频分享链接解析、在线预览与高速下载 —— 支持 iOS 15.0+ / iOS 18 自签安装**

[![Release](https://img.shields.io/github/v/release/cfbrgb/yunx-ios?label=iOS%20Release&color=0A84FF)](https://github.com/cfbrgb/yunx-ios/releases/latest)
![iOS](https://img.shields.io/badge/iOS-15.0%2B%20%7C%20iOS%2018-000000?logo=apple)
![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter)
![License](https://img.shields.io/badge/license-AGPL--3.0-blue)

**[前往 Releases 下载最新 `.ipa` 安装包](https://github.com/cfbrgb/yunx-ios/releases/latest)**

</div>

***

## 项目简介

本仓库是开源项目 **云析（YunX）** 的 **iOS 移植维护版**（维护者：**告白**），基于上游 Flutter 重写工程 [CYQawa/yunx_flutter](https://github.com/CYQawa/yunx_flutter) 完成 iOS 平台深度适配、原生桥接与 GitHub Actions 云端自动出包。

- **当前版本**：`v1.0.1`（Build `2`）
- **支持系统**：iOS 15.0 及以上（已针对 **iOS 18** 真机实测适配）
- **开源协议**：GNU AGPL-3.0（完全免费、无广告、不采集隐私数据）

---

## 下载与安装（自签）

1. 打开本仓库的 **[Releases 页面](https://github.com/cfbrgb/yunx-ios/releases/latest)**，下载最新的未签名安装包 **`YunX-iOS-1.0.1-unsigned.ipa`**。
2. 使用你常用的 iOS 签名工具导入并安装到手机：
   - 电脑端：Sideloadly / AltStore / SideStore / 爱思助手等
   - 手机端：轻松签 / 全能签 / Feather / TrollStore（若设备支持）等
3. 首次安装后若使用个人证书，请在 iPhone 的 **「设置 → 通用 → VPN 与设备管理」** 中信任证书。

---

## 核心功能

- **10 大网盘分享解析与高速下载**：夸克、UC、迅雷、百度、139、123 云盘、115、光鸭、蓝奏云、蓝奏云优享版；支持提取码识别与剪贴板自动识别。
  - 已针对迅雷网盘修复游客 / 网页登录场景下的 `captcha_invalid`（「验证码无效」）问题，支持匿名浏览与子目录进入。
- **7 大视频平台解析与播放**：抖音、快手、微博、AcFun、哔哩哔哩、小红书、Pixiv；支持视频直链、图集原图、AcFun HLS 与批量下载。
- **多账号与网页登录**：支持 iOS 原生 `WKWebView` 网页登录（含 `HttpOnly` Cookie 捕获）、手动 Cookie 与 Token 登录，支持多账号切换。
- **个人网盘管理**：目录浏览、缩略图、新建文件夹、重命名、移动、删除、取直链、上传、转存与创建分享（按平台能力）。
- **内置 Gopeed 高速下载内核**：通过 `gomobile` 将 [Gopeed](https://github.com/GopeedLab/gopeed) 编译为 iOS `Libgopeed.xcframework` 静态集成，支持多线程分片下载与断点续传。
- **内置在线播放器**：基于 `media_kit` / `libmpv`，自动携带与下载一致的 `Referer` / `User-Agent` / `Cookie`，支持倍速、音量、全屏与 HLS。
- **跨平台认证加密备份**：采用 `PBKDF2-HMAC-SHA256 + AES-256-GCM` 加密导出 `.yunx` 备份文件，可在 iOS、Android、Windows 间互相导入恢复。
- **解析历史与书签**：自动保存最近 200 条解析记录，支持搜索、筛选与书签收藏。

---

## iOS 专属适配与使用说明

- **下载文件查看位置**：已开启 `UIFileSharingEnabled` 与 `LSSupportsOpeningDocumentsInPlace`，下载完成的文件默认保存在系统 **「文件」App → 我的 iPhone → 云析 → Downloads**；也可在 App 下载页直接点击调起 iOS 系统分享/保存面板。
- **图片保存至相册**：支持在「支持开发者」等页面将图片直接保存到 iOS 系统相册。
- **防息屏与后台提示**：下载任务运行时应用会自动保持屏幕常亮以防系统休眠中断；受 iOS 沙盒后台机制限制，下载大文件时建议保持应用在前台。
- **URL Scheme 唤起**：支持 `yunx://resolve?url=...` 协议唤起解析。

---

## 云端自动构建（GitHub Actions）

本仓库内置了完整的 macOS 云端构建工作流 [`.github/workflows/build-ios.yml`](.github/workflows/build-ios.yml)，无需本地 Mac 即可产出未签名 `.ipa`：

1. 自动拉取 `GopeedLab/gopeed` 源码，禁用 `NativeMode` 后通过 `gomobile bind` 编译并缓存 `Libgopeed.xcframework`；
2. 运行 [`ios_port/setup_ios.sh`](ios_port/setup_ios.sh) 生成 iOS 工程、注入 Swift 原生桥接 [`YunxIosBridgePlugin.swift`](ios_port/YunxIosBridge/Classes/YunxIosBridgePlugin.swift)、配置 `Info.plist` 并自动生成全套 AppIcon；
3. 执行 `flutter analyze`、`pod install` 与 `flutter build ios --release --no-codesign`；
4. 打包为未签名 `YunX-iOS-<version>-unsigned.ipa`，同时上传至 Actions Artifacts 并自动发布到 GitHub Releases。

---

## WebDAV 同步（本 fork 新增）

设置页新增「云同步 → WebDAV 同步」：

- 配置一个 WebDAV 目录地址（HTTPS）、用户名和密码
- 设置一个至少 8 位的**同步密码**；两台设备填写相同的目录和同步密码
- 上传的是现有 `.yunx` 认证备份格式的 **AES-GCM 密文**，WebDAV 服务器只能看到密文
- 同步时先读取远程备份，按账号 `updatedAt` 合并，再上传本地合并后的快照
- 开启「自动同步」后，在应用启动、回到前台和账号变化时自动同步
- 账号删除不会自动传播到另一台设备；目前是“新增/更新取较新时间”的合并策略

WebDAV 密码和同步密码保存在应用私有数据中（与现有网盘凭证的存储位置一致），不会上传到 WebDAV。请使用 HTTPS，并给同步密码设置足够强度。

---

## 应用信息

| 项 | 值 |
|---|---|
| 应用名称 | 云析（YunX） |
| Bundle ID | `com.yunx.flutter` |
| 当前版本 | `v1.0.1`（Build `2`） |
| 最低 iOS 版本 | `iOS 15.0`（推荐 iOS 18） |
| 维护者 | 告白（[@cfbrgb](https://github.com/cfbrgb)） |

---

## 开源协议与致谢

本项目沿用上游 **GNU AGPL-3.0** 开源协议，详见 [LICENSE](LICENSE)。如果你二次修改或分发本项目，请同样遵守 AGPL-3.0 协议开放源代码。

> 云析永远免费开源。如果你是在任何渠道付费买到的，请立即退款。

### 致谢与第三方组件

- **[CYQawa/YunX](https://github.com/CYQawa/YunX)** / **[CYQawa/yunx_flutter](https://github.com/CYQawa/yunx_flutter)** —— 上游原版项目与 Flutter 重写工程，AGPL-3.0。
- **[Gopeed](https://github.com/GopeedLab/gopeed)** —— 高速下载内核，GPL-3.0。
- **[media_kit](https://github.com/media-kit/media-kit)** —— 跨平台音视频播放库（`libmpv` / `FFmpeg`），MIT。

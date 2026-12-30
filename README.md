# 远眺 · Yuantiao

远眺是一款轻量的 macOS 菜单栏休息提醒工具。默认每 20 分钟，所有屏幕一起变暗，提醒你望向约 6 米（20 英尺）外的地方，持续 20 秒。

## 安装与更新

支持 macOS 14 及以上版本，兼容 Apple 芯片与 Intel。下载[最新版本的 Yuantiao-macos.zip](https://github.com/XinchaoGou/Yuantiao/releases/latest/download/Yuantiao-macos.zip)，解压后将「远眺」移到「应用程序」。当前使用本地签名，未经 Apple 公证。也可以按下文自行编译。

从 v1.7.0 开始，点击菜单栏眼睛图标，选择「检查更新…」。默认启动时及每 24 小时自动检查一次，点击「自动检查更新」可关闭。找到新版后可以查看说明、下载更新，再点击「安装并重启」。选择「稍后」会保留当前版本。安装时需要应用所在目录的写入权限。

更新来自本项目的 GitHub Releases。远眺会在解压前验证独立的 Ed25519 签名，并核对应用标识、版本和 macOS 代码签名。更新不会清除个人设置。

## 使用

点击菜单栏的眼睛图标，选择「立即休息 20 秒」即可预览。休息结束后，遮罩会自动消失。

| 操作 | 效果 |
| --- | --- |
| 按 Esc、双击任一屏幕的遮罩，或点击「跳过」 | 所有屏幕同时退出休息，开始下一个计时周期 |
| 点击「5 分钟后提醒」 | 暂时关闭遮罩，5 分钟后再提醒 |
| 拖动「遮挡程度」滑块 | 在 0% 到 100% 之间调节背景深浅，默认 88% |
| 设置「休息间隔」 | 选择 1、10、15、20、25、30、45 或 60 分钟 |
| 点击「跳过下次休息」 | 在当前倒计时上加一个完整间隔，之后自动恢复正常提醒 |
| 配置「白名单」 | 每次到点时，若有勾选的应用仍在运行，直接跳过本次休息，重新计时 |

白名单按应用进程判断，后台运行也算。休息中打开白名单应用会立即撤掉所有遮罩。退出所有白名单应用后，当前倒计时继续，到点正常提醒。

远眺支持多个桌面和扩展屏。休息期间接入或移除显示器，遮罩会随屏幕布局更新。屏幕休眠时自动暂停计时。

## 从源码构建

在 Mac 上安装 Xcode Command Line Tools（可运行 `xcode-select --install`），下载并解压本仓库，或使用 Git 克隆。进入项目目录后运行：

```sh
bash build.sh
open build/远眺.app
```

脚本使用 Swift 和 macOS 系统框架，在本机编译并进行临时签名，无需第三方依赖。可以将生成的 `build/远眺.app` 拖到「应用程序」文件夹。更新前请从菜单栏退出旧版。

## 隐私

休息间隔、遮挡程度和白名单仅保存在本机。远眺在本地检查正在运行的应用以判断是否暂停计时，不上传应用列表或屏幕内容。检查更新和下载时会连接 GitHub，关闭自动检查后仍可手动检查。

## 发布版本（维护者）

1. 修改 `Resources/Info.plist` 的版本号和构建号，运行 `bash package.sh`。签名工具需要本机的独立发布私钥，私钥不随仓库分发。
2. 在仓库根目录运行以下测试。发布后可在最后一行追加 `--live` 验证线上安装包。
3. 提交并推送源码，创建对应的 `v主版本.次版本.修订号` 标签。在该标签的正式 GitHub Release 中同时上传 `build/Yuantiao-macos.zip` 和 `build/Yuantiao-macos.zip.sig`，设为 Latest。

```sh
swiftc Sources/Release.swift Sources/Installer.swift Tests/UpdateTests.swift -o build/tests
build/tests "$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
```

从包含 `publish.sh` 的版本起，也可在推送源码和版本标签后，运行 `bash publish.sh /路径/版本说明.md`。脚本在本机签名，仅将安装包、签名和版本说明放到独立的 `distribution` 分支。GitHub Actions 在 Linux 上验证签名和版本，随后创建正式 Release。首次 v1.7.0 使用同一发布工作流。

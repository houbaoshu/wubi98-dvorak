# 98 五笔 + 德沃夏克（Rime）

[![安装测试](https://github.com/houbaoshu/wubi98-dvorak/actions/workflows/install-test.yml/badge.svg)](https://github.com/houbaoshu/wubi98-dvorak/actions/workflows/install-test.yml)

98 五笔 + Dvorak 的 Rime 配置，支持 macOS（鼠须管）、Linux（ibus-rime）和 Windows（小狼毫）。

## 安装

### Mac

```sh
curl -fsSL https://raw.githubusercontent.com/houbaoshu/wubi98-dvorak/main/install.sh | bash
```

装完在 系统设置 → 键盘 → 文字输入 → 输入法“编辑…” 里，简体中文下添加“鼠须管”；键盘布局保持“Dvorak”。

### Linux（Debian 13）

```sh
sudo apt install --no-install-recommends ibus-rime librime-plugin-lua librime-bin libopencc-data rsync fonts-noto-cjk git curl
curl -fsSL https://raw.githubusercontent.com/houbaoshu/wubi98-dvorak/main/install.sh | bash
```

装完在 设置 → 键盘 → 输入源 里加“中文（Rime）”（放在“英语（Dvorak）”后面），注销重新登录一次。

再次运行同一行 curl 命令就是更新。

### Windows（小狼毫）

在平时打字的 Windows 账户中打开普通 PowerShell，粘贴下面一行即可安装或更新。首次缺少小狼毫时，脚本会下载官方 0.17.4 安装包、校验 SHA-256，并由 Windows 弹出管理员授权提示。已有小狼毫时直接更新配置。[小狼毫官方发布页](https://github.com/rime/weasel/releases/tag/0.17.4)

```powershell
$src = if ($env:WUBI98_DVORAK_SOURCE) { $env:WUBI98_DVORAK_SOURCE } else { 'houbaoshu/wubi98-dvorak/main' }; & ([scriptblock]::Create((irm "https://raw.githubusercontent.com/$src/install.ps1"))) -Source $src
```

脚本会调用小狼毫重新部署，核对本次构建时间和编译后的键位配置。看到 `Weasel deployment verified` 后，用 Win+空格选中小狼毫。在「含词」方案下按美式键盘的物理键 `aaab` 应上屏「㐂」。轻按右 Shift 切到英文，物理键 `asdf` 应输出 `aoeu`。

若已用管理员账户复制过配置，可在本仓库根目录的普通 PowerShell 中运行 `powershell -NoProfile -ExecutionPolicy Bypass -File .\windows\deploy.ps1` 单独部署。当前桌面账户需要对小狼毫用户目录及已有的 `build` 文件拥有修改权限。如果部署进程崩溃，可在 Windows「事件查看器 → Windows 日志 → 应用程序」中查看 `WeaselDeployer.exe` 的错误。

默认按小狼毫收到美式 QWERTY 字符配置。若安装前在小狼毫英文模式按物理 `asdf` 就已输出 `aoeu`（例如使用硬件 Dvorak 布局），在命令末尾加 `-InputLayout Dvorak`。Moonlight 远程使用时也可用这四个键判断。快捷键沿用 Windows 原有键位。

脚本使用小狼毫设置的用户目录，默认是 `%APPDATA%\Rime`。被替换的配置保存在用户目录内的 `backups` 子目录中，个人词库和同步数据会保留。要先试装到其他目录，可下载本仓库，在仓库根目录运行 `powershell -NoProfile -ExecutionPolicy Bypass -File .\windows\install.ps1 -Target "D:\临时目录\Rime"`，这一步只复制文件。

若拆分字根显示为方框，从 98WB 字体包的 `fonts` 目录安装六个 `98WB-*.otf` 字体。[98WB 字体包](https://github.com/yanhuacuo/98wubi-unicode/releases/download/v1.0.0/Ubuntu-22.04-LTS.tar.xz)

## 使用

- 右 Shift：切中英文
- ``Ctrl+` ``：方案菜单（单字 / 超集 / 繁简）
- `z`：拼音反查
- `/`：符号输入
- `date` 日期、`time` 时间、`day` 星期、`luna` 农历、`term` 节气

## 来源

码表来自 yanhuacuo，方案配置来自 98 五笔资源库（http://www.98wubi.com ，https://github.com/98wb ），98WB 字体（https://github.com/yanhuacuo/98wubi-unicode ）版权归原作者，本仓库不含字体文件。

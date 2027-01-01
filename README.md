# Squirrel macOS Native (`v0.1.0`)

面向 Apple Silicon (`arm64`) macOS 的 **[鼠须管（Squirrel）1.1.2](https://github.com/rime/squirrel)** 轻量原生化定制补丁、构建脚本与独立预览工具。

项目原则：**只做好 macOS 原生外观，保持纯粹**——不绑定特定输入方案（不强制雾凇拼音）、不改输入习惯、不碰个人词库、尽量兼容官方已有配置。

---

## 核心特性

- **横排胶囊候选栏**。单行外框高 `29 pt`，选中框高 `24 pt`，两端为半圆。序号和候选词一起排版。单个候选超宽时会换行，各行保留半圆选区，点击任一行都能选中同一项。
- **按宽度分组**。候选栏根据屏幕和文字宽度分组显示，每组最宽 `500 pt`。沿用输入方案的候选顺序和序号，支持翻页键和滚轮。
- **中英文切换提示**。鼠须管不再额外弹出 `ascii_mode` 的「中」或「A」。系统切换输入源时仍可显示 macOS 提示。仅在 Rime 内用 Shift 切换模式时，可能没有系统提示。繁简、全半角等通知沿用原配置。
- **可配置的显式开关**：支持 `style/native_capsule`、`style/native_translucency`、`style/follow_system_accent`（全局与单配色均支持），并在自定义配色中支持 `accent` 关键字。
- **微透明毛玻璃 + 系统强调色**：胶囊模式下启用底层 `.popover` 材质 `NSVisualEffectView`，配合微透明底色与实时解析的 `NSColor.controlAccentColor`（系统强调色按线性 sRGB 计算对比度，目标至少 4.5:1。自定义固定配色尊重手动设置的文字颜色）。
- **可选的菜单栏 / 光标浮标双图标分流**：默认不改系统偏好；按需启用后可消除光标蓝色浮标“套白框”问题，且启用前会自动备份原有系统偏好以供精确还原。
- **关闭 Sparkle 自动更新**：在 `Info.plist` 与 `SquirrelApplicationDelegate` 同时禁用后台自动更新检查，防止官方更新意外覆写定制包。仅点击菜单中的“检查更新”时才请求 GitHub 的 `rime/squirrel` 最新发布信息。比较的是官方基线版本，查看发布页需另行点击，不会自动下载或安装。
- **独立免配置预览器（`CapsulePreview.app`）**：完全内置模拟词表与测试配置，**不读取本机 `~/Library/Rime` 或个人词库**，支持实时切换 5/7/9 词、浅/深色与三项开关。
- **发布前隐私与合规校验**：编译自动剥离本机路径前缀（`-file-prefix-map`），`scripts/verify-release.sh` 自动扫描签名、路径泄露、个人词库与许可证文件。

---

## 效果预览

### 候选栏对比

![候选栏对比](docs/images/candidate-comparison.png)

### 胶囊渲染实测（浅色 / 深色）

| 浅色模式 | 深色模式（跟随系统强调色） |
| --- | --- |
| ![浅色胶囊](docs/images/capsule-light.png) | ![深色胶囊](docs/images/capsule-dark.png) |

### 输入 github 时如何翻页

以下两图由独立预览器使用同一组 7 个示例词生成。实际候选内容和每组能放下的数量取决于输入方案、词库和屏幕宽度。

**第一组**显示序号 1–4。按下一页键或向下滚动，继续查看同一页剩余候选。

![GitHub 第一组，从 GitHub 到 GitHub Copilot](docs/images/github-light-1.png)

**第二组**沿用序号 5–7。按 `6` 就能选中 GitHub Codespaces。

![GitHub 第二组，序号 6 与 GitHub Codespaces 同行](docs/images/github-light-2.png)

预览器中用 `-` 和 `=` 前后翻页。安装后使用当前输入方案的翻页键，详见[翻页与快捷键](#翻页与快捷键)。

### 菜单栏与光标图标

两枚「中」均由 [Zhong.h](icons/Zhong.h) 用五个圆角矩形绘制，不提取系统字体轮廓。菜单栏使用圆角镂空徽标，光标提示使用独立的「中」字。下图使用打包后的矢量模板模拟浅色、深色菜单栏和蓝色光标提示，实际着色由 macOS 决定。

![几何版菜单栏和光标图标预览](docs/images/geometry-icons.png)

### 可选：光标下方输入法图标分流效果

下图为早期版本的分流对照和实机截图，用于说明白框差异。新版图形见上方预览。

| 效果对照 | 实测效果 |
| --- | --- |
| ![光标图标对照](docs/images/cursor-icon-comparison.png) | ![光标图标实测](docs/images/cursor-icon-live.png) |

---

## 目录结构

```text
.
├── VERSION                          # 定制版独立版本号 (0.1.0，基线 Squirrel 1.1.2)
├── patches/
│   └── NativeCapsule.patch          # 基于 Squirrel 1.1.2 的纯文本源码补丁（11 个文件）
├── icons/
│   ├── Zhong.h                      # 两枚图标共用的几何绘制代码
│   ├── MenuIcon.m                   # 菜单栏圆角模板「中」生成源码
│   └── Plain.m                      # 光标浮标独立「中」生成源码
├── preview/
│   ├── Preview.swift                # 独立预览器与多配置自动化测试（5/7/9 词、竖排、开关）
│   └── Preview.plist
├── scripts/
│   ├── build.sh                     # 临时目录安全构建 + 自动化测试 + 隐私扫描
│   ├── compiler.sh                  # clang++ 桥接、Swift 编译与路径前缀剥离 (-file-prefix-map)
│   ├── split-icons.sh               # 双图标资源注入脚本
│   ├── verify-release.sh            # 发行包签名、隐私路径、词库隔离与合规扫描
│   ├── install.sh                   # 校验安装包并备份当前版本
│   ├── restore.sh                   # 恢复最近、官方或指定备份
│   ├── deploy.sh                    # 备份演练、分阶段替换与失败回退
│   ├── session.swift                # 当前用户的进程和输入源检查
│   ├── cursor-preference.swift       # 仅备份和还原 AppleLanguages
│   └── cursor-icon.sh               # 可选光标图标分流开关（备份/精确还原原偏好）
├── tests/                          # 隔离部署及光标偏好回归测试
├── licenses/                       # 第三方许可原文、来源和 SHA256 校验清单
├── config/
│   └── squirrel.custom.example.yaml # 推荐配置示例
├── .github/ISSUE_TEMPLATE/          # 问题反馈与功能建议
├── .github/workflows/build.yml      # GitHub Actions 干净环境构建与校验 CI
├── docs/images/                     # 效果对比图
├── THIRD_PARTY_NOTICES.md           # GPL-3.0 修改声明、第三方依赖与图标生成说明
├── CHANGELOG.md
└── LICENSE                          # GNU General Public License v3.0
```

> 仓库不提交上游依赖包、预编译二进制 `.zip` 或预生成 `.pdf` 图标，图标在用户本机编译时由 `icons/*.m` 和 `icons/Zhong.h` 现场生成。

---

## 从源码构建

### 环境要求

- 仅构建 Apple Silicon (`arm64`) 版本，不支持 Intel Mac 或 Rosetta 终端。应用和预览器的最低部署目标为 macOS 13.0。当前在 macOS 27.3.1 上完成离线构建和预览测试，未逐版验证 macOS 13 及以上系统的安装、输入和恢复。
- 定制版版本号为 `0.1.0`（`CFBundleShortVersionString`），保留上游 `1.1.2`（`CFBundleVersion`）用于基线检查。
- Apple Command Line Tools（`xcode-select --install`）与 `git`
- 使用官方 **鼠须管 1.1.2** 提供框架和资源。若本机未安装或已换成定制版，`--fetch` 会临时下载官方安装包并验证 SHA256，仅解包，不安装。显式指定的 `SQUIRREL_BASE` 验证失败时会直接中止。

### 构建命令

**方式一：自动拉取上游 1.1.2 源码并构建（推荐）**

```bash
bash scripts/build.sh --fetch
```

**方式二：同时产出独立预览器压缩包**

```bash
bash scripts/build.sh --fetch --with-preview
```

**方式三：使用本地源码目录或离线源码包**

```bash
SQUIRREL_SRC=/path/to/squirrel bash scripts/build.sh
# 或
SOURCES_DIR=/path/to/tarballs bash scripts/build.sh
```

源码按 `SQUIRREL_SRC`、`SOURCES_DIR`、`--fetch` 的顺序选择。本地源码须为与 [锁定提交](scripts/upstream.sh) 一致的干净 Git 工作树，含 librime 和 Sparkle 子模块。只导出已提交的文件。离线包须逐项匹配 [离线摘要](scripts/upstream.sha256)。离线构建还需指定官方应用或在默认目录保留官方版本。

基础应用会先复制到临时目录，排除安装时生成的三个缓存项，再验证开发者团队、应用标识、arm64 代码目录摘要和完整签名。不会修改原应用。

常用环境变量：`SQUIRREL_BASE`（默认 `/Library/Input Methods/Squirrel.app`）、`OUT_DIR`（默认 `./dist`，构建全程在系统临时目录完成，**绝不清空或删除 `OUT_DIR` 内已有目录**）。

构建完成后会在 `dist/` 输出：

- `Squirrel-Native-v0.1.0-arm64.zip` 与 `.sha256`
- `CapsulePreview-v0.1.0-arm64.zip` 与 `.sha256`（传入 `--with-preview` 时）
- `Build-v0.1.0-arm64.txt` 记录 macOS、SDK、编译器、上游提交、源码输入和成品摘要。发布时与 ZIP 一起保留。构建会规范化本地生成的 PDF 图标日期和文件标识。不同系统版本、工具链和 ZIP 时间戳仍可能影响结果，不能假定跨机器构建逐字节一致。

两个应用均附带 [第三方许可与来源](licenses/SOURCES.txt)。校验器检查各包内的许可证摘要，并扫描所有普通文件中的本机路径。仅当上游二进制的相对路径和 SHA256 均匹配时才允许保留其已有的编译路径。

---

## 安装、配置与恢复

### 1. 安装前检查

请先切换到系统输入法并结束正在编辑的内容。使用普通登录账户执行脚本，安装和恢复需要 Command Line Tools 以及管理员授权。应用位于系统共享目录，替换会影响所有账户，请先协调其他已登录用户退出鼠须管。脚本只请求当前账户下指定路径的鼠须管退出。

应用采用本地 ad-hoc 签名，未使用 Developer ID 签名，也未经 Apple 公证。建议自行构建。签名和校验和用于检查内容是否完整，无法单独证明发布者身份。遇到系统拦截请停止安装并核对来源，不要关闭系统安全保护。

保留 ZIP 旁的同名 `.zip.sha256` 文件。也可以直接传入自己构建的 `Squirrel.app` 目录。

```bash
bash scripts/install.sh dist/Squirrel-Native-v0.1.0-arm64.zip
```

脚本会将现有应用原样备份到 `~/.local/share/squirrel-native/backups/`，生成 SHA256 并试解压验证。安装与恢复都会在暂存副本中修正 Sparkle 框架的六个符号链接权限，并以普通用户身份验证签名。旧应用保留到目标程序和输入源都通过检查。检测到替换、启动或输入源检查失败时会尝试回退。首次安装没有旧应用，需在“系统设置 → 键盘”中添加输入源。安装后请切换输入法并试打“你好”，进程检查无法验证实际输入效果。

脚本通过 macOS 自带的 `lsof` 核对进程实际加载的可执行文件。若系统在替换期间重新启动旧程序，脚本会请求当前用户的旧进程退出。即使两版名称和版本号相同，加载文件不匹配也会触发回退。

安装和恢复脚本均不覆盖 `~/Library/Rime` 下的配置或个人词库。应用备份不包含该目录，建议另外备份个人数据。

### 2. Rime 外观配置

参考 [config/squirrel.custom.example.yaml](config/squirrel.custom.example.yaml)，在 `~/Library/Rime/squirrel.custom.yaml` 中配置：

```yaml
patch:
  "style/candidate_list_layout": linear
  "style/inline_preedit": true
  "style/show_paging": false
  "style/candidate_format": "[label] [candidate] [comment]"
  "style/native_capsule": true
  "style/native_translucency": true
  "style/follow_system_accent": true
  "style/color_scheme": native
  "style/color_scheme_dark": native
```

已有 `patch:` 时请合并字段，不要另建第二个 `patch:`。保存后在鼠须管菜单点击 **重新部署**。

| 开关 | 省略时的行为 | 设为 `false` 的效果 |
| --- | --- | --- |
| `native_capsule` | 开启，满足布局条件时使用胶囊 | 使用原版候选布局 |
| `native_translucency` | 开启胶囊毛玻璃及底色透明度调整 | 关闭胶囊毛玻璃，保留自定义底色自身的透明度 |
| `follow_system_accent` | `native` 跟随系统，其他方案沿用自身高亮设置 | `native` 使用固定蓝色，其他方案使用配色指定的高亮 |

全局值写在 `style/` 下，自定义配色中的 `preset_color_schemes/<配色名>/` 同名值优先。浅色和深色按当前生效的方案分别处理。`follow_system_accent: true` 会覆盖固定高亮；自定义高亮若直接写成 `accent` 或没有指定背景色，仍可使用系统强调色。要固定颜色，请同时设置 `false` 和具体颜色值。

仍显示传统布局时，检查是否横排、开启行内预编辑、关闭竖排文字和分页按钮，且 `candidate_format` 与上方完全一致（包括空格）。竖排、独立预编辑和状态消息沿用原有布局。关闭 `native_capsule` 后，横排候选的显示和翻页也交还原有逻辑。

### 翻页与快捷键

`menu/page_size` 决定 Rime 每页提供多少个候选。横排胶囊会把一页中放不下的候选分组显示。向后翻到下一页时从首组开始，向前翻回上一页时从末组开始。每个 Rime 页内的序号保持不变，进入下一页后重新编号。

- 使用当前方案的 `key_binder/bindings` 直接映射和 `selector/linear/bindings`。例如，方案可以将 `minus`、`equal` 或 `comma`、`period` 分别映射到 `Page_Up`、`Page_Down`。不需要专门修改配置。
- 如果 `-`、`=` 已分配给其他命令，候选栏不会强制使用它们翻页。可用滚轮查看其余候选。
- 多键序列、预测条件和 Lua 自定义动作由输入方案处理，不保证逐组翻页。遇到异常时，请提供能复现问题的最少按键配置，勿上传个人词库。

### 3. 可选：启用/关闭光标独立图标（实验性，默认关闭）

简体中文环境下，如需让光标下方蓝色浮标显示无白框的纯白「中」，可按需运行：

```bash
# 查看当前状态
bash scripts/cursor-icon.sh status

# 启用（会先备份你原有的 CursorUIViewService 语言设置；需注销重登生效）
bash scripts/cursor-icon.sh enable

# 关闭并精确还原启用前的原有设置（需注销重登生效）
bash scripts/cursor-icon.sh disable
```

> 注意：该功能通过为 `com.apple.TextInputUI.xpc.CursorUIViewService` 设置 `zh-Hant-HK` 实现，其他支持香港繁体资源的输入法光标提示可能也会显示繁体；系统大版本更新后建议复查。

### 4. 恢复应用

以下三种方式任选其一。每次替换前都会备份现有应用，包括恢复操作。因此 `LATEST` 可能指向上一个定制版。

```bash
# 恢复最近一次替换前的版本
bash scripts/restore.sh

# 恢复最近一次自动识别的官方签名备份
bash scripts/restore.sh --original

# 指定某次备份，保留同目录的 SHA256SUMS.txt
bash scripts/restore.sh "/path/to/Squirrel-backup.zip"
```

如果找不到 `ORIGINAL` 记录，请指定可信的旧备份。脚本按文件名核对 SHA256，再在临时目录解压。若原始签名检查失败，仅移出临时副本中 `Contents/SharedSupport/` 下的 `build/`、`installation.yaml` 和 `user.yaml`，然后重新严格校验。校验仍失败时终止，原始 ZIP 保持不变。

如果当前应用的签名已损坏，脚本会将它的原始 ZIP 与摘要移入 `~/.local/share/squirrel-native/backups/quarantine/`，不改写 `LATEST` 和 `ORIGINAL`。普通安装会中止，此时请用上面的恢复命令选择健康备份。若恢复失败，脚本尝试放回原目录，但不会主动启动损坏的应用。隔离文件不能作为有效恢复源。

如脚本被强制中断或自动回退失败，请保留提示中的暂存目录、旧应用和备份。确认没有其他部署进程后再检查锁目录，必要时从可信的官方安装包重新安装。光标语言偏好独立管理，恢复应用后可运行 `bash scripts/cursor-icon.sh disable`。该操作只恢复 `AppleLanguages`，不会回写整个服务偏好。

## 本地回归测试

构建默认运行预览测试，包括开关与单配色覆盖、强调色对比度、分页、点击、混排和离线模拟官方更新响应。测试还会在临时目录中创建隔离方案，用内置 librime 验证 7＋7＋2 项连续翻页、反向返回、自定义绑定和数字选词。用 `--with-preview` 构建后可另行运行以下测试。部署测试用临时子进程验证文件改名后的识别结果，模拟鼠须管启停与管理员操作，覆盖链接权限、旧进程重启及回退。偏好测试使用随机测试域并在退出时清理。

```bash
bash tests/release.sh
bash tests/deploy.sh dist/Squirrel-Native-v0.1.0-arm64.zip
bash tests/cursor.sh
```

GitHub Actions 在解包前核对官方 1.1.2 安装包的固定 SHA256。更换上游版本时需要重新核实摘要及补丁。工作流仅生成构建产物，不创建 Release。

---

## 开源许可与合规说明

- 本项目基于 [rime/squirrel](https://github.com/rime/squirrel) `1.1.2` 修改，遵循 **GNU General Public License v3.0 (GPL-3.0)** 开源，详见 [LICENSE](LICENSE)。
- 关于修改声明、修改日期、第三方依赖许可、二进制对应源码及自绘图标的来源和许可，请务必阅读 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

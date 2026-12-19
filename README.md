# Terminator Catppuccin Mocha 一键迁移包

将本机的 Terminator 配色、快捷键、插件、GTK3 外观微调、`Maple Mono NF CN` 字体与纯 Bash 提示符美化完整迁移到其他 Ubuntu 电脑（支持 Ubuntu 16.04 / 18.04 / 20.04 / 22.04 / 24.04）。

![Terminator Catppuccin Mocha 效果预览](assets/preview.png)

## 包含内容
- `payload/config/terminator/config`：Catppuccin Mocha 配色、`Maple Mono NF CN 14` 字体、`copy_on_selection = True`、`Alt+1~0` 切标签页、`Ctrl+Shift+O/L` 分屏。
- `payload/config/terminator/plugins/catppuccin_dark_ui.py`：Terminator 专属暗色 GTK 界面与 `Gtk.HeaderBar` 标题栏插件。
- `payload/config/terminator/catppuccin_prompt.sh`：零额外进程开销的纯 Bash 提示符（始终显示 `user@host`，支持 Bash < 4.4 自动降级兼容）。
- `payload/config/gtk-3.0/gtk.css`：限定于 `.terminator-terminal-window` 的暗色 HeaderBar 标题栏、圆角阴影、内边距、1px 分割线、标签栏与搜索栏样式。
- `payload/fonts/MapleMono/`：`Maple Mono NF CN` 字体（Regular / Bold / Italic / BoldItalic）。

---

## 一键部署（推荐）

在目标 Ubuntu 电脑（支持 16.04 / 18.04 / 20.04 / 22.04 / 24.04）打开终端执行：

```bash
wget -qO install.sh https://raw.githubusercontent.com/dxs1224/terminator-catppuccin-bundle/main/install.sh && bash install.sh
```

或使用 `curl`：

```bash
curl -fsSL https://raw.githubusercontent.com/dxs1224/terminator-catppuccin-bundle/main/install.sh -o install.sh && bash install.sh
```

脚本会自动检测是否安装了 Terminator（未安装会提示是否通过 `apt-get` 安装），并对旧版 Ubuntu 16.04 自动做降级兼容。

---

## 其他用法

### 用法二：局域网内快速分发

在本机进入仓库目录运行：
```bash
bash serve.sh
```
然后在同一局域网的目标电脑执行终端打印出的命令（例如 `wget -qO install.sh http://<本机IP>:8090/install.sh && bash install.sh`）。

### 用法三：本地克隆 / 离线拷贝运行
```bash
git clone https://github.com/dxs1224/terminator-catppuccin-bundle.git
cd terminator-catppuccin-bundle
bash install.sh
```

## 常用选项
- 自动全选默认确认：`bash install.sh -y`
- 卸载/移除注入块与插件：`bash install.sh --uninstall`
- 修改 `payload/` 后重新打包压缩包：`bash build-bundle.sh`

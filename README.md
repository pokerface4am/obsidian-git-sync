# Obsidian + Git 同步：电脑、手机各粘一行命令

用 GitHub 私有仓库当中转站，让 Obsidian 的笔记在 Windows 电脑和安卓手机之间同步。可以选择加密，加密以后 GitHub 上只有密文。

## 电脑（Windows）

先装好 [Git](https://git-scm.com)，在 GitHub 建一个空的私有仓库 `my-notes`。打开笔记文件夹，空白处点右键，选 Open Git Bash here，粘贴，回车：

```bash
curl -fsSL https://raw.githubusercontent.com/pokerface4am/obsidian-git-sync/main/pc.sh -o /tmp/pc.sh && bash /tmp/pc.sh
```

| 末尾加上 | 用途 | 在哪里运行 |
|---|---|---|
| 不加 | 第一次上传，默认传到 `my-notes` | 笔记文件夹 |
| `encrypt` | 复制一份笔记，加密后传到新仓库，默认 `my-notes-secret` | 笔记文件夹 |
| `new 仓库名` | 换新电脑，把笔记取回来，加密的会一起解锁 | 想放笔记的文件夹 |

之后在 Obsidian 里装 [Git 插件](https://github.com/Vinzent03/obsidian-git)，用它的 Commit-and-sync 同步。

## 手机（安卓）

从 [F-Droid](https://f-droid.org) 装好 Termux 和 Termux:Widget（两个都要从 F-Droid 装）。打开 Termux，等出现 `$`，长按屏幕选 Paste，粘贴，回车：

```bash
curl -fsSL https://raw.githubusercontent.com/pokerface4am/obsidian-git-sync/main/phone.sh -o s.sh && bash s.sh
```

仓库不叫 `my-notes`，就把名字写在最后，比如 `bash s.sh my-notes-secret`。

中途失败了，处理好以后把同一行再粘一次就行。

## 电脑脚本做了什么

- **先检查，没通过就停下，什么都不改。** 文件夹对不对、是不是在网盘里、有没有套着别的 Git 仓库、有没有超过 100 MB 的文件或手机放不下的长文件名、GitHub 仓库是不是私有的、是不是空的。
- 建一个 Git 仓库并上传。`.gitignore` 只补缺的几行，不覆盖。插件和窗口布局不上传。
- 用户名、邮箱等设置只写进这一个仓库，不动你电脑上原来的 Git 设置。邮箱用 GitHub 的 noreply 地址。
- 在这个仓库里装一个 `pre-commit` 钩子：两边改了同一篇、Git 合不起来时，把另一台的版本另存一份；拦住超过 100 MB 的文件。
- `encrypt` 会下载 [git-crypt](https://github.com/AGWA/git-crypt) 官方 0.7.0 的 Windows 版，核对校验码以后放进 `C:\ProgramData\git-crypt`。上传之前逐个检查文件是不是密文，并先把密钥导出到旁边的 `notes.key`。

## 手机脚本做了什么

| 步骤 | 内容 |
|---|---|
| 1 | 申请存储权限 |
| 2 | 没装过 `git` 和 `gh` 的话：把 Termux 的下载源换成国内的，更新 Termux 的全部组件，再安装它们 |
| 3 | 用 GitHub 官方的命令行工具 `gh` 登录，并让 Git 用它来登录 GitHub。原来的 `~/.gitconfig` 会备份成 `~/.gitconfig.bak` |
| 4 | 把仓库下载到手机的 `Documents/仓库名`。加密过的，用 `Download` 里的 `notes.key` 解锁，成功后删掉 `Download` 里的这一份 |
| 5 | 写一个同步脚本 `~/.shortcuts/sync.sh`，给 Termux:Widget 当桌面按钮用。原来有同名的，会挪到 `~/sync.sh.bak` |
| 6 | 打开系统的「显示在其他应用的上层」设置页，由你自己打开开关 |

## 两边改了同一篇会怎样

- 没加密：改的不是同一处，自动合并；改了同一处，两个版本都会写进那篇笔记，打开删掉 `<<<<<<<`、`=======`、`>>>>>>>` 三行符号，再同步一次。
- 加密过的笔记，还有图片：两份都留下，另一台的版本存成「原名-另一台」。
- `.obsidian` 里的界面设置：手机上点同步以电脑的为准，电脑上同步以这台电脑的为准。
- 手机上一次少了 10 个以上的文件，会先问你是不是自己删的，不会直接同步到电脑。

## 安全上要知道的

- 手机登录以后，`gh` 能读写你 GitHub 上的**全部**仓库，登录信息存在 Termux 自己的文件夹里。手机丢了，或者不用了，到 [GitHub 设置](https://github.com/settings/applications)的 Authorized OAuth Apps 里撤销 GitHub CLI。
- 笔记放在手机的公共存储里，有「所有文件访问」权限的 App 都能读写它，包括里面的 Git 设置和解锁后的密钥。别给不信任的 App 这个权限。
- 加密的是内容，文件名、文件大小、修改时间和 `.obsidian` 里的设置 GitHub 都能看到。
- 命令打不开时，不要换成来路不明的加速镜像。

## 测试过的环境

Windows 11，Git 2.49，Obsidian 1.15.1，Obsidian Git 2.45.0；安卓 14 模拟器，F-Droid 版 Termux 0.118.3。国产手机系统没有逐个测过，设置项的名字可能不一样。

## 卸载

手机上删掉桌面按钮和 Termux，再到 GitHub 撤销 GitHub CLI 的授权。电脑上卸载 Git 插件，删掉笔记文件夹里隐藏的 `.git` 文件夹。笔记都不受影响。

## License

MIT

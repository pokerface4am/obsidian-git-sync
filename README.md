# Obsidian + Git 手机同步：一行命令装好

用 GitHub 私有仓库当中转站，让 Obsidian 的笔记在电脑和安卓手机之间同步。这里放的是手机那一半的安装脚本，电脑那一半见教程文章。

## 用之前

- 安卓手机，从 [F-Droid](https://f-droid.org) 装好 Termux 和 Termux:Widget（两个都要从 F-Droid 装）
- 笔记已经从电脑推到了你自己的 GitHub 私有仓库，仓库名是 `my-notes`
- 手机能打开 GitHub

## 安装

打开 Termux，等出现 `$`，长按屏幕选 Paste，粘贴这一行，回车：

```bash
curl -fsSL https://raw.githubusercontent.com/pokerface4am/obsidian-git-sync/main/phone.sh -o s.sh && bash s.sh
```

仓库不叫 `my-notes`，就把名字写在最后，比如 `bash s.sh my-notes-secret`。

中途失败了，处理好以后把同一行再粘一次，做完的步骤会跳过。

## 它做了什么

| 步骤 | 内容 |
|---|---|
| 1 | 申请存储权限 |
| 2 | 把 Termux 的下载源换成国内的，更新系统组件，安装 `git` 和 `gh` |
| 3 | 用 GitHub 官方的命令行工具 `gh` 登录。登录信息只存在你手机的 Termux 里 |
| 4 | 把仓库克隆到手机的 `Documents/仓库名` |
| 5 | 写一个同步脚本 `~/.shortcuts/sync.sh`，给 Termux:Widget 当桌面按钮用 |
| 6 | 打开系统的「显示在其他应用的上层」设置页，由你自己打开开关 |

提交记录里的邮箱用的是 GitHub 的 noreply 地址，不会写进你的真实邮箱。如果你在 Termux 里已经设过 `user.email`，它会沿用你原来的。

仓库用 [git-crypt](https://github.com/AGWA/git-crypt) 加密过的话，第 4 步之后会多一步解锁：它会找手机 `Download` 文件夹里的 `notes.key`，解锁成功后把 `Download` 里的这一份删掉。请在电脑上另外留好备份。

## 两边改了同一篇会怎样

- 没加密：改的不是同一处，自动合并；改了同一处，它会告诉你是哪一篇，打开删掉 `<<<<<<<`、`=======`、`>>>>>>>` 三行符号，再点一次同步。
- 加密过：两份都留下，另一台的版本存成「原名-另一台.md」。
- `.obsidian` 里的界面设置：以已经推上 GitHub 的那份为准。

## 测试过的环境

安卓 14 模拟器，F-Droid 版 Termux 0.118.3，Obsidian 1.15.1。国产手机系统没有逐个测过，设置项的名字可能不一样。

## 卸载

删掉桌面按钮和 Termux 就行。笔记在 `Documents` 里，不受影响。

## License

MIT

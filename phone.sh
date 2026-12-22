#!/data/data/com.termux/files/usr/bin/bash
# Obsidian + Git 手机同步，一次装好（安卓 Termux 用）
# 用法：bash phone.sh [仓库名]      仓库名不写就是 my-notes
# 可以重复运行。它只新建文件夹和同步脚本，不会删除或覆盖你的笔记。

main() {
  REPO="${1:-my-notes}"
  SD=/storage/emulated/0
  DIR="$SD/Documents/$REPO"

  say() { printf '\n\033[1;36m== %s\033[0m\n' "$1"; }
  die() { printf '\n\033[1;31m没装完：%s\033[0m\n处理好以后，把同一行命令再粘一次就行，已经做完的步骤会跳过。\n' "$1"; exit 1; }

  [ -d /data/data/com.termux ] || die "这个脚本只能在安卓手机的 Termux 里运行"

  say "1/6 存储权限"
  can_write() { mkdir -p "$SD/Documents" 2>/dev/null && ls "$SD/Documents" >/dev/null 2>&1; }
  if ! can_write; then
    echo "屏幕上会弹出一个框，请点「允许」"
    echo y | termux-setup-storage >/dev/null
    for i in $(seq 90); do
      can_write && break
      if [ "$i" = 20 ]; then   # 点过「不允许」以后，系统不会再弹框
        echo "没看到弹框的话：在打开的设置页里点「权限」→「文件」→「允许」，再回到这里"
        am start -a android.settings.APPLICATION_DETAILS_SETTINGS -d package:com.termux >/dev/null 2>&1
      fi
      sleep 1
    done
  fi
  can_write || die "没拿到存储权限。到手机设置里，给 Termux 打开文件权限"
  echo "好了"

  say "2/6 安装 Git（要下载几十 MB，等它自己跑完）"
  if ! command -v git >/dev/null || ! command -v gh >/dev/null; then
    # 用国内的下载源；都连不上再换回全部下载源
    M="$PREFIX/etc/termux/mirrors"
    KEEP="-o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"
    export DEBIAN_FRONTEND=noninteractive
    for source in "$M/chinese_mainland" "$M"; do
      ln -sfn "$source" "$PREFIX/etc/termux/chosen_mirrors"
      pkg upgrade -y $KEEP </dev/null && pkg install -y $KEEP git gh </dev/null && break
    done
  fi
  command -v git >/dev/null && command -v gh >/dev/null || die "下载失败，多半是网络问题"
  echo "好了"

  say "3/6 登录 GitHub"
  if ! gh auth status -h github.com >/dev/null 2>&1; then
    gh auth setup-git -h github.com --force
    echo "下面会出现一个 8 位验证码（像 AB12-CD34 这样），先记下来。"
    echo "再按回车，会打开浏览器，登录 GitHub 后把验证码填进去。"
    echo "填完回到这里，它会自己继续。（出现 Failed to copy 不用管）"
    echo
    gh auth login -h github.com -p https -w || die "GitHub 没登录成功"
  fi
  gh auth setup-git -h github.com
  read -r LOGIN ID < <(gh api user --jq '"\(.login) \(.id)"')
  [ -n "$ID" ] || die "连不上 GitHub"
  git config --global user.name >/dev/null || git config --global user.name "$LOGIN"
  git config --global user.email >/dev/null || git config --global user.email "$ID+$LOGIN@users.noreply.github.com"
  echo "已登录：$LOGIN"

  say "4/6 把笔记拉到手机"
  git config --global --get-all safe.directory | grep -qxF "$DIR" || git config --global --add safe.directory "$DIR"
  if [ -d "$DIR/.git" ]; then
    echo "手机上已经有了，跳过"
  else
    [ -z "$(ls -A "$DIR" 2>/dev/null)" ] || die "手机的 Documents 里已经有一个叫 $REPO 的文件夹，先把它改个名"
    gh repo view "$LOGIN/$REPO" --json name >/dev/null 2>&1 || die "$LOGIN 的 GitHub 上没找到 $REPO 这个仓库，先把电脑那边的步骤做完"
    git clone "https://github.com/$LOGIN/$REPO.git" "$DIR" || die "笔记没下载下来，多半是网络问题"
  fi

  # 加密过的仓库要先解锁
  if grep -qs 'filter=git-crypt' "$DIR/.gitattributes" && [ ! -e "$DIR/.git/git-crypt/keys/default" ]; then
    say "解锁加密的笔记"
    command -v git-crypt >/dev/null || pkg install -y git-crypt </dev/null || die "git-crypt 没装上，多半是网络问题"
    [ -z "$(git -C "$DIR" status --porcelain -uno)" ] || die "$REPO 里有没同步的改动，先不解锁，免得盖掉。把这个文件夹改个名，再运行一次"
    KEY="$SD/Download/notes.key"
    until [ -f "$KEY" ]; do
      echo "没找到密钥。把电脑上的 notes.key 拷到手机的 Download（下载）文件夹"
      read -r -p "拷好以后按回车（想先退出就按 CTRL 再按 C）"
    done
    if ! (cd "$DIR" && git-crypt unlock "$KEY"); then
      # 退回没解锁的样子，下次运行可以换一把密钥再试
      (cd "$DIR" && rm -rf .git/git-crypt && git config --remove-section filter.git-crypt
       git config --remove-section diff.git-crypt; git checkout -q -f HEAD -- .) 2>/dev/null
      die "这把密钥打不开 $REPO，看看是不是拷错了文件"
    fi
    rm -f "$KEY"
    echo "解锁成功，Download 里的密钥已经删掉。电脑上的那份要留好"
  fi

  say "5/6 写同步脚本"
  mkdir -p ~/.shortcuts
  { printf '#!/data/data/com.termux/files/usr/bin/bash\nDIR=%q\n' "$DIR"; sync_script; } > ~/.shortcuts/sync.sh
  chmod 700 ~/.shortcuts ~/.shortcuts/sync.sh
  echo "好了"

  say "6/6 弹窗权限"
  if [ -e ~/.obsidian-git-sync ]; then
    printf '之前开过了，跳过\n\n\033[1;32m装好了。\033[0m桌面上的按钮不用重新放，它现在同步的是 %s。\n' "$REPO"
    echo "还剩一件事：打开 Obsidian，切换到 Documents 里的 $REPO"
    return
  fi
  echo "最后一个开关：让同步结果能显示在屏幕上。"
  echo "按回车会打开设置页，找到 Termux，把开关打开，再返回。"
  read -r -p "按回车继续"
  am start -a android.settings.action.MANAGE_OVERLAY_PERMISSION -d package:com.termux >/dev/null 2>&1
  touch ~/.obsidian-git-sync

  printf '\n\033[1;32m装好了。\033[0m还剩两件事要自己点：\n'
  echo "1. 打开 Obsidian，选「使用现有仓库」，找到 Documents 里的 $REPO"
  echo "2. 长按桌面加小组件 Termux:Widget 里的 Termux shortcut，选 sync.sh"
}

# 下面这段原样写进 ~/.shortcuts/sync.sh，就是桌面上那个按钮
sync_script() {
  cat <<'EOF'
stop() { printf '\n%s按回车关闭' "$1"; read -r; exit 1; }
cd "$DIR" || stop "找不到笔记文件夹。"
locked=0; [ -d .git/git-crypt ] && locked=1
echo "正在同步，等出现「同步完成」再关……"

# 加密以后，空笔记会卡住同步，先补一个换行
[ $locked = 1 ] && find . -name '*.md' -empty -exec sh -c 'echo > "$1"' _ {} \;

git add -A
if [ -f .git/MERGE_HEAD ] || ! git diff --cached --quiet; then
  git commit -q -m "phone $(date '+%m-%d %H:%M')"
fi

if ! git pull --no-rebase --no-edit; then
  both=$(git -c core.quotepath=false diff --name-only --diff-filter=U)
  [ -n "$both" ] || stop "没拉下来，多半是没连上 GitHub。你写的内容已经存在手机里，网好了再点一次。"
  notes=
  while IFS= read -r f; do
    case "$f" in
      .obsidian/*) git checkout -q --theirs -- "$f" ;;   # 界面设置以电脑为准
      *) notes="$notes$f"$'\n'
         # 加密的笔记没法自动合并：另一台的版本另存一份，两份都留
         [ $locked = 1 ] && git cat-file -e ":3:$f" 2>/dev/null &&
           git cat-file blob ":3:$f" | git-crypt smudge > "${f%.*}-另一台.${f##*.}" ;;
    esac
  done <<< "$both"
  if [ -n "$notes" ] && [ $locked = 0 ]; then
    printf '\n两边改了同一处：\n%s' "$notes"
    stop "打开它，留下要的内容，删掉 <<<<<<< ======= >>>>>>> 这三行，再点一次同步。"
  fi
  git add -A && git commit -q -m "keep both"
  [ -n "$notes" ] && printf '\n两边改了同一篇，两份都留下了（多出来的叫「原名-另一台」）：\n%s' "$notes" && sleep 4
fi

git push -q || stop "没推上去。你写的内容已经存在手机里，网好了再点一次。"
echo; echo "同步完成"; sleep 2
EOF
}

main "$@"

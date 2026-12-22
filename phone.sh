#!/data/data/com.termux/files/usr/bin/bash
# Obsidian + Git 手机同步，一次装好（安卓 Termux 用）
# 用法：bash phone.sh [仓库名]      仓库名不写就是 my-notes
# 可以重复运行，不会删除或覆盖你的笔记。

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
    if [ -s ~/.gitconfig ] && [ ! -e ~/.gitconfig.bak ]; then
      cp ~/.gitconfig ~/.gitconfig.bak && echo "你原来的 Git 设置备份在 ~/.gitconfig.bak"
    fi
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
  echo "已登录：$LOGIN"

  say "4/6 把笔记拉到手机"
  TMP="$DIR.tmp"
  for d in "$DIR" "$TMP"; do
    git config --global --get-all safe.directory | grep -qxF "$d" || git config --global --add safe.directory "$d"
  done
  if [ -f "$DIR/.git/index" ]; then
    ! grep -qs 'filter=git-crypt' "$DIR/.gitattributes" || [ -e "$DIR/.git/git-crypt/keys/default" ] ||
      die "$REPO 还没解锁。把 Documents 里的这个文件夹改个名，再运行一次"
    echo "手机上已经有了，跳过"
  else
    [ -z "$(ls -A "$DIR" 2>/dev/null)" ] || die "手机的 Documents 里已经有一个叫 $REPO 的文件夹，先把它改个名"
    gh repo view "$LOGIN/$REPO" --json name >/dev/null 2>&1 || die "$LOGIN 的 GitHub 上没找到 $REPO 这个仓库。先把电脑那边的步骤做完；做完了还这样，就是网络断了，或者登录的不是电脑上那个账号"
    # 先下载到临时文件夹，下载、解锁都成功了才改成正式名字。中途断了，下次从头再来
    [ ! -e "$TMP" ] || [ -d "$TMP/.git" ] || die "手机的 Documents 里有一个叫 $REPO.tmp 的文件夹，先把它改个名"
    rm -rf "$TMP"
    git clone "https://github.com/$LOGIN/$REPO.git" "$TMP" ||
      die "笔记没下载完整。上面的英文里有 too long，是文件名太长（手机上大约 80 个汉字），在电脑上改短再同步；有 No space，是手机存储满了；都没有，多半是网络断了"
    if grep -qs 'filter=git-crypt' "$TMP/.gitattributes"; then
      say "解锁加密的笔记"
      command -v git-crypt >/dev/null || pkg install -y git-crypt </dev/null || die "git-crypt 没装上，多半是网络问题"
      KEY="$SD/Download/notes.key"
      until [ -f "$KEY" ]; do
        echo "没找到密钥。把电脑上的 notes.key 拷到手机的 Download（下载）文件夹"
        read -r -p "拷好以后按回车（想先退出就按 CTRL 再按 C）" || die "没有找到密钥"
      done
      (cd "$TMP" && git-crypt unlock "$KEY") || die "这把密钥打不开 $REPO，看看是不是拷错了文件"
    fi
    rmdir "$DIR" 2>/dev/null
    mv "$TMP" "$DIR" || die "没法建 $REPO 文件夹，看看手机存储是不是满了"
    [ -z "$KEY" ] || { rm -f "$KEY"; echo "解锁成功，Download 里的密钥已经删掉。电脑上的那份要留好"; }
  fi
  # 只写进这一个仓库，用 GitHub 给的隐私邮箱
  git -C "$DIR" config user.name "$LOGIN"
  git -C "$DIR" config user.email "$ID+$LOGIN@users.noreply.github.com"

  say "5/6 写同步脚本"
  mkdir -p ~/.shortcuts
  if [ -e ~/.shortcuts/sync.sh ] && ! grep -q 'obsidian-git-sync' ~/.shortcuts/sync.sh; then
    mv ~/.shortcuts/sync.sh ~/sync.sh.bak && echo "你原来的 sync.sh 挪到了 ~/sync.sh.bak"
  fi
  { printf '#!/data/data/com.termux/files/usr/bin/bash\n# obsidian-git-sync\nDIR=%q\n' "$DIR"; sync_script; } > ~/.shortcuts/sync.sh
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
SAFE="你写的内容都还在手机里，别删笔记文件夹，也别卸载 Termux。"
cd "$DIR" || stop "找不到笔记文件夹。"
[ -f .git/index ] || stop "笔记没有下载完整，先别在这里写东西。把安装那一行再粘一次。"
if command -v flock >/dev/null; then
  exec 9>>~/.obsidian-git-sync.lock
  flock -n 9 || stop "上一次同步还没结束，等那个窗口关掉再点。"
  rm -f .git/index.lock   # 没有别的同步在跑，这是上次中断留下的
fi
export GIT_TERMINAL_PROMPT=0
locked=0; [ -d .git/git-crypt ] && locked=1
[ $locked = 1 ] || ! grep -qs 'filter=git-crypt' .gitattributes || stop "这份笔记还没解锁，现在同步会把新写的内容原样传上去。把安装那一行再粘一次。"
echo "正在同步，等出现「同步完成」再关……"

# 把另一台的版本存成一份不重名的文件
keep() {
  local d=. b="${1##*/}" e= i= n
  case "$1" in */*) d="${1%/*}" ;; esac
  case "$b" in ?*.*) e=".${b##*.}"; b="${b%.*}" ;; esac
  n="$d/$b-另一台$e"
  while [ -e "$n" ]; do i=$((${i:-1} + 1)); n="$d/$b-另一台$i$e"; done
  git cat-file --filters --path="$1" ":3:$1" > "$n" && git add -- "$n" "$1" ||
    { rm -f "$n"; stop "另一台的版本没存下来，看看手机存储是不是满了。$SAFE"; }
}

# 处理冲突。$1=again 表示接着上次没弄完的
resolve() {
  local both f marks= pairs=
  both=$(git -c core.quotepath=false diff --name-only --diff-filter=U)
  [ -n "$both" ] || return 1
  while IFS= read -r f; do
    case "$f" in
      .obsidian/*) git checkout -q --theirs -- "$f" 2>/dev/null; continue ;;   # 界面设置以电脑为准
    esac
    if grep -q '^<<<<<<< ' "$f" 2>/dev/null; then marks="$marks$f"$'\n'
    elif [ "$1" = again ] && [ $locked = 0 ]; then :   # 上次的三行符号已经删掉了
    elif git cat-file -e ":2:$f" 2>/dev/null && git cat-file -e ":3:$f" 2>/dev/null; then
      keep "$f"; pairs="$pairs$f"$'\n'   # 加密的笔记、图片没法合并，两份都留
    fi
  done <<< "$both"
  [ -z "$pairs" ] || { printf '\n两边改了同一篇，两份都留下了（多出来的叫「原名-另一台」）：\n%s' "$pairs"; sleep 4; }
  [ -z "$marks" ] || { printf '\n两边改了同一处：\n%s' "$marks"
    stop "打开它，留下要的内容，删掉 <<<<<<< ======= >>>>>>> 这三行，再点一次同步。"; }
}
[ -f .git/MERGE_HEAD ] && resolve again

# 加密以后，空文件会卡住同步，先补一个换行
[ $locked = 1 ] && find . \( -path ./.git -o -path ./.obsidian \) -prune -o -type f -empty -exec sh -c 'echo >> "$1"' _ {} \;

# 超过 100 MB 的文件 GitHub 不收，存进去以后就再也推不上去了
big=$(find . \( -path ./.git -o -path ./.trash \) -prune -o -type f -size +102400k -print)
[ -z "$big" ] || stop "这个文件超过 100 MB，GitHub 不收。先把它移到笔记文件夹外面，再点一次：
$big
"

git add -A || stop "有文件存不进去，原因是上面的英文。$SAFE"
gone=$(git diff --cached --name-only --diff-filter=D | wc -l)
if [ "$gone" -gt 10 ]; then
  printf '\n这次会从电脑和 GitHub 上也删掉 %s 个文件。\n' "$gone"
  read -r -p "是你自己删的，就输入 y 再回车；不是，直接回车：" a
  [ "$a" = y ] || { git reset -q; stop "没有同步，电脑和 GitHub 上的都没动。"; }
fi
if [ -f .git/MERGE_HEAD ] || ! git diff --cached --quiet; then
  git commit -q -m "phone $(date '+%m-%d %H:%M')" 9>&- || stop "没存上，原因是上面的英文。$SAFE"
fi

if ! git pull --no-rebase --no-edit 9>&-; then
  resolve || stop "没拉下来，多半是没连上 GitHub，网好了再点一次。网没问题还这样，就把上面的英文截图去问。$SAFE"
  git add -A && git commit -q -m "keep both" 9>&- || stop "没存上，原因是上面的英文。$SAFE"
fi

git push -q || stop "没推上去，网好了再点一次。网没问题还这样，就把上面的英文截图去问。$SAFE"
echo; echo "同步完成"; sleep 2
EOF
}

main "$@"

#!/usr/bin/env bash
# Obsidian + Git 电脑端（Windows，在 Git Bash 里运行）
#   bash pc.sh                      第一次上传。在笔记文件夹里运行
#   bash pc.sh encrypt [新仓库名]    复制一份笔记，加密后传到新仓库。在笔记文件夹里运行
#   bash pc.sh new [仓库名]          换新电脑，把笔记取回来
# 先检查，再动手：检查没通过就停下，什么都不改。可以重复运行。
# 它不会修改或删除你的笔记，也不会改你电脑上已有的 Git 设置。

main() {
  export GIT_TERMINAL_PROMPT=0
  case "${1:-upload}" in
    upload) upload "${2:-my-notes}" ;;
    encrypt) encrypt "${2:-my-notes-secret}" ;;
    new) fetch_new "${2:-my-notes}" ;;
    *) die "不认识的参数：$1" ;;
  esac
}

say() { printf '\n\033[1;36m== %s\033[0m\n' "$1"; }
good() { printf '\n\033[1;32m%s\033[0m\n' "$1"; }
die() { printf '\n\033[1;31m停在这里了：%s\033[0m\n处理好以后，把同一行命令再粘一次就行。\n' "$1"; exit 1; }
ask() { read -r -p "$1" REPLY || die "没有收到输入"; }
win() { cygpath -w "$1"; }

# ---------- 检查 ----------

# 找到笔记文件夹最外面那一层，并确认它适合上传
check_vault() {
  local p="$PWD" d sub=""
  while [ ! -d "$p/.obsidian" ] && [ "$p" != / ]; do p=$(dirname "$p"); done
  if [ ! -d "$p/.obsidian" ]; then
    for d in */.obsidian/; do [ -d "$d" ] && sub="$sub「${d%/.obsidian/}」"; done
    [ -n "$sub" ] && die "这里不是笔记文件夹。笔记在下面这个文件夹里：$sub，进去以后再右键打开 Git Bash"
    die "这里不是笔记文件夹：$(win "$PWD")。打开能直接看到你那些笔记的文件夹，在里面右键打开 Git Bash"
  fi
  cd "$p" || die "打不开 $(win "$p")"
  [ "$PWD" != "$HOME" ] && [ "$(dirname "$PWD")" != / ] || die "这是整个用户文件夹或整个磁盘，不能全传上去。先把笔记放进单独的文件夹"
  check_place "$PWD"
  d=$(git -C .. rev-parse --show-toplevel 2>/dev/null)
  [ -z "$d" ] || die "上层的 $(win "$d") 已经是一个 Git 仓库，会互相干扰。如果是以前粘错地方留下的，删掉那里隐藏的 .git 文件夹；如果不是，把笔记挪到别处"
  d=$(find . -mindepth 2 -name .git -not -path './.git/*' | head -3)
  [ -z "$d" ] || die "笔记里面还套着别的 Git 仓库，里面的内容会传不上去：$d"
  d=$(find . -type f -size +99M -not -path './.git/*' -not -path './.trash/*' | head -5)
  [ -z "$d" ] || die "GitHub 不收超过 100 MB 的文件，先把它们挪出笔记文件夹：$d"
  d=$(find . -not -path './.git/*' -not -path './.trash/*' -printf '%f\t%P\n' | LC_ALL=C awk -F '\t' 'length($1) > 240 { print $2 }' | head -3)
  [ -z "$d" ] || die "这些名字太长，手机上放不下（大约 80 个汉字以内才行），先改短：$d"
  if [ -f .gitattributes ] && grep -q 'filter=git-crypt' .gitattributes && [ ! -e .git/git-crypt/keys/default ]; then
    die "这个文件夹里的笔记是加密的，还没解锁"
  fi
}

check_place() {
  local x; x=$(cygpath -m "$1")
  case "${x,,}" in
    *onedrive*|*icloud*|*dropbox*|*"google drive"*|*nutstore*|*坚果云*|*baidusync*)
      die "$(win "$1") 在网盘的同步文件夹里，Git 放在里面容易损坏。先把笔记文件夹挪到别处，比如 D 盘" ;;
  esac
}

show_vault() {
  local all notes
  all=$(find . -type f -not -path './.git/*' | wc -l); notes=$(find . -type f -name '*.md' -not -path './.git/*' | wc -l)
  echo "笔记文件夹：$(win "$PWD")"
  echo "里面一共 $((all)) 个文件，其中笔记 $((notes)) 篇，共 $(du -sh --exclude=.git . | cut -f1)"
}

# ---------- GitHub ----------

web() { curl -s -o /dev/null -m 25 -w '%{http_code}' "$1"; }

# 用户名：已经传过的从仓库地址里读，没有就问
github_user() {
  local code
  USER_=$(git config --local --get remote.origin.url 2>/dev/null | sed -n 's#^https://github\.com/\([A-Za-z0-9-]*\)/.*#\1#p')
  while [ -z "$USER_" ]; do
    ask "你的 GitHub 用户名（不是邮箱）："
    USER_=$(printf %s "$REPLY" | tr -d '[:space:]' | sed 's#^https\?://github\.com/##; s#/.*##; s#^@##')
    case "$USER_" in ''|*[!A-Za-z0-9-]*) echo "用户名里只有英文字母、数字和减号，再填一次"; USER_=; continue ;; esac
    code=$(web "https://github.com/$USER_")
    case "$code" in
      200) ;;
      404) echo "GitHub 上没有 $USER_ 这个用户，看看是不是打错了"; USER_= ;;
      *) die "连不上 GitHub。用代理软件的话，要打开 TUN 模式（有的叫虚拟网卡），只开系统代理不够" ;;
    esac
  done
}

# 仓库要是私有的、能打开的。REMOTE 是上面 main 的版本号，空仓库就是空的
github_repo() {
  URL="https://github.com/$USER_/$1.git"
  [ "$(web "https://github.com/$USER_/$1")" != 200 ] || die "$1 是公开仓库，谁都能看到。打开它的 Settings，拉到最底下改成 Private"
  echo "正在连接 github.com/$USER_/$1。第一次会弹出窗口让你登录 GitHub，点同意就行"
  local refs
  refs=$(git ls-remote "$URL") || die "打不开 $1 这个仓库。检查三件事：建好了没有，名字是不是 $1，登录的是不是 $USER_"
  REMOTE=$(printf '%s\n' "$refs" | sed -n 's#^\([0-9a-f]*\)[[:space:]]refs/heads/main$#\1#p')
  [ -z "$refs" ] || [ -n "$REMOTE" ] || REMOTE=other
}

# 只写进这一个仓库，不动电脑上别的 Git 设置。邮箱用 GitHub 给的隐私地址
repo_settings() {
  local id
  id=$(curl -sI -m 25 "https://github.com/$USER_.png" | sed -n 's#.*/u/\([0-9]*\).*#\1#p')
  git config user.name "$USER_"
  git config user.email "${id:+$id+}$USER_@users.noreply.github.com"
  git config core.autocrlf false
  git config core.quotepath false
  git config core.longpaths true
  git config core.hooksPath .git/hooks
  mkdir -p .git/hooks
  hook > .git/hooks/pre-commit
  chmod +x .git/hooks/pre-commit
}

# 窗口布局、插件不同步。已经有的 .gitignore 只补缺的，不覆盖
ignore_rules() {
  local line
  [ ! -s .gitignore ] || [ -z "$(tail -c1 .gitignore)" ] || echo >> .gitignore
  for line in '**/.obsidian*/workspace.json' '**/.obsidian*/workspace-mobile.json' '**/.obsidian*/community-plugins.json' '**/.obsidian*/plugins/' '.smart-env/' '.trash/'; do
    grep -qxF -- "$line" .gitignore 2>/dev/null || printf '%s\n' "$line" >> .gitignore
  done
}

new_repo() { git init -q && git symbolic-ref HEAD refs/heads/main && git config ogs.setup "$1"; }

add_all() { git add -A || die "有文件没加进去，多半正被别的程序占用。关掉那个程序"; }

send() {
  git diff --cached --quiet || git commit -q -m "$1" || die "没存成功，看上面的英文提示"
  if git remote get-url origin >/dev/null 2>&1; then git remote set-url origin "$URL"; else git remote add origin "$URL"; fi
  git push -q -u origin main || die "没传上去，多半是网络断了"
  [ "$(git ls-remote "$URL" refs/heads/main | cut -f1)" = "$(git rev-parse HEAD)" ] || die "GitHub 上的内容和电脑上的对不上"
}

# 仓库是空的，或者里面就是这个文件夹以前传的，才往下走
own_or_empty() {
  [ -z "$REMOTE" ] && return
  [ "$(git config --local ogs.setup 2>/dev/null)" ] && git cat-file -e "$REMOTE" 2>/dev/null && git merge-base --is-ancestor "$REMOTE" HEAD 2>/dev/null && return
  die "$1 里已经有别的内容。要是刚建的，说明建的时候多勾了选项，删掉重建，什么都不勾；要是以前传过笔记，就不用再传了，平时在 Obsidian 里同步就行"
}

# ---------- 第一次上传 ----------

upload() {
  say "1/3 检查笔记文件夹"
  check_vault
  if [ -e .git ] && [ -z "$(git config --local ogs.setup)" ]; then
    die "这个文件夹原来就在用 Git，再传一遍会和原来的设置冲突"
  fi
  show_vault

  say "2/3 检查 GitHub 仓库"
  github_user
  github_repo "$1"
  own_or_empty "$1"
  echo
  echo "这个文件夹里的内容，会以原文传到你的私有仓库 $1。"
  ask "没问题就按回车，不对就直接关掉窗口"

  say "3/3 上传"
  [ -e .git ] || new_repo plain || die "没建成 Git 仓库"
  repo_settings
  ignore_rules
  add_all
  send "第一次上传"
  good "传好了。打开 https://github.com/$USER_/$1 能看到你的笔记"
}

# ---------- 加密 ----------

GC_DIR=$(cygpath -u "${PROGRAMDATA:-C:\\ProgramData}")/git-crypt
GC="$GC_DIR/git-crypt.exe"
GC_SHA=8c54a3b583cd4fc1483c952480116a9c86f771b02d4403fc6d3627b26cf146e2

gc_ok() { [ -f "$GC" ] && [ "$(sha256sum < "$GC" | cut -c1-64)" = "$GC_SHA" ]; }

# 官方 0.7.0 的 Windows 版，下载后核对校验码
install_git_crypt() {
  if ! gc_ok; then
    echo "正在下载 git-crypt"
    mkdir -p "$GC_DIR" && curl -fsSL -m 120 https://github.com/AGWA/git-crypt/releases/download/0.7.0/git-crypt-0.7.0-x86_64.exe -o "$GC" || die "git-crypt 没下载下来，多半是网络问题"
    chmod +x "$GC"
    gc_ok || { rm -f "$GC"; die "下载到的 git-crypt 和官方的不一样，已经删掉。换个网络"; }
  fi
  "$GC" --version || die "git-crypt 打不开，看看是不是被杀毒软件拦了"
}

# 列出内容不是密文的文件（设置文件除外，空文件没有内容也不算）
not_encrypted() {
  local f
  LC_ALL=C git grep --cached -a -L -z -P '^\x00GITCRYPT\x00' -- . ':(exclude,glob)**/.gitattributes' ':(exclude,glob)**/.gitignore' ':(exclude,glob).obsidian/**' |
    while IFS= read -r -d '' f; do [ "$(git cat-file -s ":$f")" = 0 ] || printf '%s\n' "$f"; done
}

copy_vault() {
  local part="../$1.part"
  if [ -e "$part" ]; then
    [ -e "$part/.git/ogs-part" ] || die "旁边有一个叫 $1.part 的文件夹，先把它改名"
    rm -rf "$part"   # 上次复制到一半留下的
  fi
  mkdir "$part" && (cd "$part" && new_repo encrypt && touch .git/ogs-part) || die "没法在旁边新建文件夹"
  (set -o pipefail; tar --exclude=./.git -cf - . | tar -xf - -C "$part") || die "没复制完，看看磁盘是不是满了"
  [ "$(find . -type f -not -path './.git/*' | wc -l)" = "$(find "$part" -type f -not -path "$part/.git/*" | wc -l)" ] || die "复制出来的文件数对不上"
  mv "$part" "../$1" && rm "../$1/.git/ogs-part" || die "没法改名成 $1"
}

encrypt() {
  local new="$1" n bad
  say "1/5 检查笔记文件夹"
  check_vault
  [ "$(basename "$PWD")" != "$new" ] || die "你现在就在 $new 里面。到原来那个没加密的笔记文件夹里，再右键打开 Git Bash"
  if [ -e "../$new" ] && [ "$(git -C "../$new" config --local ogs.setup 2>/dev/null)" != encrypt ]; then
    die "旁边已经有一个叫 $new 的文件夹，先把它改名"
  fi
  [ -e "../$new" ] || [ ! -e ../notes.key ] || die "旁边已经有一个 notes.key，那是以前的密钥，先把它存到别处"
  while tasklist 2>/dev/null | grep -qi '^obsidian\.exe'; do ask "先把 Obsidian 关掉，再按回车"; done
  show_vault

  say "2/5 检查 GitHub 仓库"
  github_user
  if git remote get-url origin >/dev/null 2>&1; then
    git fetch -q origin main || die "连不上 GitHub"
    git merge-base --is-ancestor FETCH_HEAD HEAD || die "手机上有改动还没拉到这台电脑。先在 Obsidian 里按一次 Commit-and-sync"
  fi
  github_repo "$new"
  if [ -e "../$new" ]; then (cd "../$new" && own_or_empty "$new") || exit 1; else own_or_empty "$new"; fi

  if [ -n "$REMOTE" ]; then
    good "以前已经加密上传过了，不用再做一遍。"
    echo "平时在 Obsidian 里打开这个文件夹，按同步就行：$(win "$(cd "../$new" && pwd)")"
    return
  fi

  say "3/5 准备 git-crypt"
  install_git_crypt

  say "4/5 复制一份，加密"
  if [ -e "../$new" ]; then echo "上次复制的 $new 还在，接着用它"; else copy_vault "$new"; fi
  cd "../$new" || die "打不开 $new"
  repo_settings
  ignore_rules
  [ -e .git/git-crypt/keys/default ] || "$GC" init || die "没生成密钥"
  if ! grep -qxF '* filter=git-crypt diff=git-crypt' .gitattributes 2>/dev/null; then
    printf '%s\n' '* filter=git-crypt diff=git-crypt' '.gitattributes !filter !diff' '.gitignore !filter !diff' '.obsidian/** !filter !diff' >> .gitattributes
  fi
  find . \( -path ./.git -o -path ./.obsidian \) -prune -o -type f -empty -exec sh -c 'echo >> "$1"' _ {} \;
  n=$(find . -type f -not -path './.git/*' | wc -l)
  echo "正在加密 $((n)) 个文件，大约要 $((n / 600 + 1)) 分钟，没动静也别关窗口"
  git rev-parse -q --verify HEAD >/dev/null || rm -f .git/index   # 还没提交过就重新加一遍，免得留着没加密的
  add_all
  bad=$(not_encrypted) || die "没法检查加密结果"
  [ -z "$bad" ] || die "这些文件没加密成功，还没有上传：$bad"
  # 先把密钥存好，再上传
  "$GC" export-key .git/notes.key.tmp || die "没导出密钥"
  if [ -e ../notes.key ]; then
    cmp -s .git/notes.key.tmp ../notes.key || die "旁边的 notes.key 不是这个仓库的密钥，先把它存到别处"
  else
    cp .git/notes.key.tmp ../notes.key || die "没导出密钥"
  fi
  rm -f .git/notes.key.tmp

  say "5/5 上传"
  send "第一次加密上传"
  good "加密上传完成。每个文件都检查过，GitHub 上的笔记全是密文。"
  echo "密钥在这里：$(win "$(cd .. && pwd)/notes.key")"
  echo "现在就把它存两份，比如 U 盘和密码管理器。丢了密钥，GitHub 上那份谁也打不开。"
  echo "以后在 Obsidian 里打开这个文件夹写笔记：$(win "$PWD")"
}

# ---------- 换新电脑 ----------

fetch_new() {
  local repo="$1" locked
  say "1/2 检查"
  check_place "$PWD"
  [ -z "$(git rev-parse --show-toplevel 2>/dev/null)" ] || die "这里已经是一个 Git 仓库，换个文件夹再右键打开 Git Bash"
  [ ! -e "$repo" ] || die "这里已经有一个叫 $repo 的文件夹，先把它改名"
  echo "笔记会放到：$(win "$PWD")\\$repo"
  github_user
  github_repo "$repo"
  [ -n "$REMOTE" ] || die "$repo 是空的，还没有笔记"

  say "2/2 下载"
  local part="$repo.part"
  if [ -e "$part" ]; then
    [ "$(git -C "$part" config --local ogs.setup 2>/dev/null)" = part ] || die "这里有一个叫 $part 的文件夹，先把它改名"
    rm -rf "$part"   # 上次下载到一半留下的
  fi
  git clone -q -c ogs.setup=part -c core.autocrlf=false -c core.longpaths=true "$URL" "$part" || die "没下载完整，多半是网络断了，或者磁盘满了"
  cd "$part" || die "打不开 $part"
  repo_settings
  if grep -qs 'filter=git-crypt' .gitattributes; then
    install_git_crypt
    while [ ! -f ../notes.key ]; do ask "这些笔记是加密的。把 notes.key 放到 $(win "$(dirname "$PWD")")，再按回车"; done
    "$GC" unlock ../notes.key >/dev/null 2>&1
    # Windows 版遇到中文文件名会解锁到一半，重新取一遍文件就好。这个文件夹是刚下载的，还没人写过东西
    git ls-files -z | xargs -0 rm -f --
    git checkout -q -- . 2>/dev/null
    locked=$(LC_ALL=C git grep -a -l -P '^\x00GITCRYPT\x00' | head -1)
    if [ -n "$locked" ] || [ -n "$(git status --porcelain)" ]; then
      die "这把密钥打不开 $repo，看看是不是拿错了 notes.key"
    fi
    echo "已经解锁。确认 notes.key 在别处还有备份，再把这里的这份删掉"
  fi
  if [ -d .git/git-crypt ]; then git config ogs.setup encrypt; else git config ogs.setup plain; fi
  cd .. && mv "$part" "$repo" || die "没法改名成 $repo"
  good "笔记取回来了。在 Obsidian 里打开这个文件夹：$(win "$PWD/$repo")"
}

# ---------- 钩子 ----------

# 装进 .git/hooks/pre-commit。Obsidian 里按同步时，由 Git 自动运行
hook() {
  cat <<'EOF'
#!/usr/bin/env bash
# obsidian-git-sync：两边改了同一篇时，另一台的版本另存一份，不让它丢掉
crypt=0; [ -d "$(git rev-parse --git-dir)/git-crypt" ] && crypt=1
export GIT_LITERAL_PATHSPECS=1

# 超过 100 MB 的文件 GitHub 不收，提交进去以后就再也推不上去了
find . \( -path ./.git -o -path ./.trash \) -prune -o -type f -size +102400k -print0 | while IFS= read -r -d '' f; do
  git ls-files --error-unmatch -- "$f" >/dev/null 2>&1 || continue
  echo "这个文件超过 100 MB，GitHub 不收，先把它移到笔记文件夹外面，再同步一次：$f" >&2; exit 1
done || exit 1

# 加密以后，空文件会卡住下一次同步，补一个换行
if [ $crypt = 1 ]; then
  find . \( -path ./.git -o -path ./.obsidian \) -prune -o -type f -empty -print0 | while IFS= read -r -d '' f; do
    git ls-files --error-unmatch -- "$f" >/dev/null 2>&1 && echo >> "$f" && git add -- "$f"
  done
fi

other=$(git rev-parse -q --verify MERGE_HEAD) || exit 0
base=$(git merge-base HEAD "$other")
tmp=$(mktemp) || exit 1
trap 'rm -f "$tmp"' EXIT
id() { git rev-parse -q --verify "$1"; }
git diff --name-only --no-renames -z "$base" "$other" | while IFS= read -r -d '' f; do
  mine=$(id "HEAD:$f") && theirs=$(id "$other:$f") || continue
  [ "$mine" != "$theirs" ] && [ "$mine" != "$(id "$base:$f")" ] && [ "$(id ":$f")" != "$theirs" ] || continue
  case "$f" in
    .obsidian*/*)   # 界面设置：混进冲突符号会坏，用这台电脑的
      git cat-file blob ":$f" | grep -q '^<<<<<<< ' && git checkout -q HEAD -- "$f" ;;
    .gitattributes|.gitignore|*/.gitignore) ;;
    *)
      # 没加密的文字笔记，两份内容都已经在笔记里了；图片这类合不了的，和加密的一样另存
      [ $crypt = 1 ] || case "$(git diff --numstat "$base" "$other" -- "$f")" in -*) ;; *) continue ;; esac
      git cat-file --filters "$other:$f" > "$tmp" || exit 1
      d=.; b="${f##*/}"; e=""; i=""
      case "$f" in */*) d="${f%/*}" ;; esac
      case "$b" in ?*.*) e=".${b##*.}"; b="${b%.*}" ;; esac
      n="$d/$b-另一台$e"
      while [ -e "$n" ] && ! cmp -s "$tmp" "$n"; do i=$((${i:-1} + 1)); n="$d/$b-另一台$i$e"; done
      cp "$tmp" "$n" && git add -- "$n" || exit 1 ;;
  esac
done || { echo "没能保留另一台的版本，这次先不提交" >&2; exit 1; }
EOF
}

main "$@"

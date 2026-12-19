#!/bin/zsh
# Помощник DSH.app: запуск/остановка `dsh web` и окна Chrome в режиме приложения.
#   dsh-launcher.sh start   — поднять сервер (если не запущен), напечатать ссылку с токеном
#   dsh-launcher.sh window  — открыть окно DSH (отдельный профиль Chrome, без вкладок)
#   dsh-launcher.sh alive   — "yes", если окно DSH ещё открыто
#   dsh-launcher.sh stop    — остановить сервер, запущенный этим приложением (и прервать установку)
#   dsh-launcher.sh check   — состояние: running | ok VER | update CUR NEW | missing NEW | offline
#   dsh-launcher.sh install VER     — фоново поставить dsh VER в pkg/ (замена папки только при успехе)
#   dsh-launcher.sh install-status  — run N (загружено пакетов) | done | fail + хвост лога
#   dsh-launcher.sh install-cancel  — прервать установку
# Настройки — в ~/Library/Application Support/DSH-Launcher/config (WORKDIR; NODE_DIR — своя Node
# вместо встроенной в приложение Resources/node).
# dsh ставится в ~/Library/Application Support/DSH-Launcher/pkg и запускается оттуда, без npx.
set -u

SELF="${0:A}"
BUNDLED_NODE_DIR="${SELF:h}/node/bin"
STATE="${DSH_LAUNCHER_STATE:-$HOME/Library/Application Support/DSH-Launcher}"
LOGDIR="${DSH_LAUNCHER_LOGS:-$HOME/Library/Logs/DSH-Launcher}"
mkdir -p "$STATE" "$LOGDIR"
CONFIG="$STATE/config"
[[ -f "$CONFIG" ]] || cat > "$CONFIG" <<'CFG'
# Папка, из которой запускается dsh web (рабочая область по умолчанию).
WORKDIR="$HOME/DSH"
# Своя Node >= 24.22.3 вместо встроенной в приложение:
# NODE_DIR="$HOME/.nvm/versions/node/v24.22.3/bin"
CFG
NODE_DIR="$BUNDLED_NODE_DIR"
WORKDIR="$HOME/DSH"
source "$CONFIG"
[[ -x "$NODE_DIR/node" ]] || NODE_DIR="$BUNDLED_NODE_DIR"
export PATH="$NODE_DIR:$PATH"

LOG="$LOGDIR/dsh-web.log"
PIDFILE="$STATE/server.pid"
URLFILE="$STATE/url"
PROFILE="$STATE/chrome-profile"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

PKG="@deepseek-ai/dsh"
INSTDIR="$STATE/pkg"
NEWDIR="$STATE/pkg.new"
DSH_BIN="$INSTDIR/node_modules/.bin/dsh"
ILOG="$LOGDIR/install.log"
IPID="$STATE/install.pid"
IRC="$STATE/install.rc"

server_alive() {
  [[ -f "$PIDFILE" ]] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null
}

url_ok() {
  [[ -f "$URLFILE" ]] || return 1
  local base="${$(cat "$URLFILE")%%\?*}"
  curl -s -o /dev/null --max-time 2 "$base"
}

start() {
  if server_alive && url_ok; then cat "$URLFILE"; return 0; fi
  if [[ ! -x "$NODE_DIR/node" ]]; then echo "ERR: нет Node в $NODE_DIR (нужна >= 24.22.3)"; return 1; fi
  if [[ ! -x "$DSH_BIN" ]]; then echo "ERR: dsh не установлен в $INSTDIR"; return 1; fi
  if lsof -nP -iTCP:3080 -sTCP:LISTEN >/dev/null 2>&1 && ! server_alive; then
    echo "ERR: порт 3080 занят другим dsh (запущен из терминала?) — останови его (Ctrl+C) и запусти DSH.app снова"
    return 1
  fi
  mkdir -p "$WORKDIR"
  : > "$LOG"
  rm -f "$URLFILE"
  # Отдельная группа процессов: при остановке гасим dsh и все его дочерние процессы.
  # setsid в macOS нет — новую группу процессов делает perl (setpgrp).
  ( cd "$WORKDIR" && exec /usr/bin/perl -e 'setpgrp(0,0); exec @ARGV' "$DSH_BIN" web --no-open ) >>"$LOG" 2>&1 &
  echo $! > "$PIDFILE"
  local i url
  for i in {1..180}; do
    url=$(grep -oE 'dsh web: https?://[^ ]+token=[A-Za-z0-9_-]+' "$LOG" | tail -1 | sed 's/^dsh web: //')
    if [[ -n "$url" ]]; then echo "$url" > "$URLFILE"; echo "$url"; return 0; fi
    server_alive || { echo "ERR: dsh web завершился, см. $LOG"; tail -5 "$LOG"; return 1; }
    sleep 0.5
  done
  echo "ERR: dsh web не напечатал ссылку за 90 с, см. $LOG"
  return 1
}

window_alive() {
  pgrep -f -- "--user-data-dir=$PROFILE" >/dev/null 2>&1
}

window() {
  local url; url=$(cat "$URLFILE" 2>/dev/null) || { echo "ERR: нет ссылки, сначала start"; return 1; }
  if [[ ! -x "$CHROME" ]]; then open "$url"; return 0; fi
  # Своя копия Chrome с отдельным профилем: окно без вкладок, закрытие окна = выход.
  nohup "$CHROME" --user-data-dir="$PROFILE" --app="$url" --no-first-run --no-default-browser-check \
    --window-size=1360,900 >/dev/null 2>&1 &
  disown
}

stop() {
  if [[ -f "$PIDFILE" ]]; then
    local pid; pid=$(cat "$PIDFILE")
    # pid — лидер своей группы (setpgrp): гасим всю группу (npx + node dsh).
    kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null
    for i in {1..20}; do kill -0 "$pid" 2>/dev/null || break; sleep 0.25; done
    kill -KILL -- "-$pid" 2>/dev/null
    rm -f "$PIDFILE" "$URLFILE"
  fi
  pkill -f -- "--user-data-dir=$PROFILE" 2>/dev/null
  install_cancel
  return 0
}

current_version() {
  node -p 'require(process.argv[1]).version' "$INSTDIR/node_modules/$PKG/package.json" 2>/dev/null
}

latest_version() {
  curl -fsS --max-time 5 "https://registry.npmjs.org/${PKG/\//%2f}/latest" 2>/dev/null \
    | node -p 'JSON.parse(require("fs").readFileSync(0, "utf8")).version' 2>/dev/null
}

check() {
  if server_alive && url_ok; then echo running; return 0; fi
  local cur lat
  cur=$(current_version)
  lat=$(latest_version)
  if [[ -z "$cur" && -z "$lat" ]]; then echo offline
  elif [[ -z "$cur" ]]; then echo "missing $lat"
  elif [[ -n "$lat" && "$lat" != "$cur" ]]; then echo "update $cur $lat"
  else echo "ok $cur"
  fi
}

install_running() {
  [[ -f "$IPID" ]] && kill -0 "$(cat "$IPID")" 2>/dev/null
}

install_start() {
  local ver="${1:-}"
  [[ -n "$ver" ]] || { echo "ERR: не указана версия"; return 1; }
  install_running && { echo "ERR: установка уже идёт"; return 1; }
  server_alive && { echo "ERR: dsh web запущен, обновление невозможно"; return 1; }
  rm -f "$IRC"
  : > "$ILOG"
  /usr/bin/perl -e 'setpgrp(0,0); exec @ARGV' /bin/zsh "$SELF" _install "$ver" </dev/null >/dev/null 2>&1 &
  echo $! > "$IPID"
  disown
  echo started
}

install_worker() {
  local ver="$1" rc
  rm -rf "$NEWDIR"
  mkdir -p "$NEWDIR"
  echo "{}" > "$NEWDIR/package.json"
  npm install --prefix "$NEWDIR" --no-audit --no-fund --loglevel=http "$PKG@$ver" >>"$ILOG" 2>&1
  rc=$?
  if (( rc == 0 )) && [[ -x "$NEWDIR/node_modules/.bin/dsh" ]]; then
    rm -rf "$STATE/pkg.old"
    [[ -d "$INSTDIR" ]] && mv "$INSTDIR" "$STATE/pkg.old"
    mv "$NEWDIR" "$INSTDIR"
    rm -rf "$STATE/pkg.old"
  else
    (( rc == 0 )) && rc=1
    rm -rf "$NEWDIR"
  fi
  echo "$rc" > "$IRC"
}

install_status() {
  if [[ -f "$IRC" ]]; then
    if [[ "$(cat "$IRC")" == 0 ]]; then echo done
    else echo fail; grep -E 'npm (error|ERR)' "$ILOG" | tail -5
    fi
  elif install_running; then
    echo "run $(grep -c 'http fetch' "$ILOG")"
  else
    echo fail; tail -5 "$ILOG"
  fi
}

install_cancel() {
  if install_running; then
    local pid; pid=$(cat "$IPID")
    kill -TERM -- "-$pid" 2>/dev/null
    for i in {1..20}; do kill -0 "$pid" 2>/dev/null || break; sleep 0.25; done
    kill -KILL -- "-$pid" 2>/dev/null
    rm -rf "$NEWDIR"
  fi
  rm -f "$IPID"
  return 0
}

case "${1:-}" in
  start) start ;;
  window) window ;;
  alive) window_alive && echo yes || echo no ;;
  stop) stop ;;
  check) check ;;
  install) install_start "${2:-}" ;;
  install-status) install_status ;;
  install-cancel) install_cancel ;;
  _install) install_worker "${2:-}" ;;
  *) echo "usage: $0 start|window|alive|stop|check|install VER|install-status|install-cancel"; exit 2 ;;
esac

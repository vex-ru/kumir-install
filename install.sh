#!/usr/bin/env bash
set -euo pipefail

REPO_SLUG="vex-ru/kumir-install"
UPSTREAM_REPO="https://github.com/a-a-maly/kumir2.git"

_CLEANUP_DIR=""
cleanup() {
  if [ -n "${_CLEANUP_DIR:-}" ] && [ -d "$_CLEANUP_DIR" ]; then
    rm -rf "$_CLEANUP_DIR"
  fi
}
trap cleanup EXIT

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

info() { echo -e "${BLUE}[INFO]${NC} $*"; }
ok()   { echo -e "${GREEN}[OK]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
err()  { echo -e "${RED}[ERR]${NC} $*" >&2; }

run_root() {
  if [ "${EUID:-$(id -u)}" -eq 0 ]; then
    "$@"
  elif command -v sudo >/dev/null 2>&1; then
    sudo "$@"
  else
    err "Требуются права суперпользователя (root / sudo)."
    exit 1
  fi
}

usage() {
  cat <<EOF
Установщик Кумир 2 (Qt5) из репозитория https://github.com/${REPO_SLUG}

Использование:
  bash install.sh [опции]

Опции:
  --build-from-source   Собрать и установить Кумир 2 локально из исходников a-a-maly/kumir2
  --uninstall           Удалить установленный пакет kumir2 (и старую версию из /opt)
  -h, --help            Показать эту справку
EOF
}

uninstall_kumir() {
  info "Удаление Кумир 2..."
  if dpkg -s kumir2 >/dev/null 2>&1; then
    run_root apt-get remove -y kumir2
  fi
  if [ -d /opt/Kumir2X-1462 ]; then
    warn "Удаление устаревшей версии /opt/Kumir2X-1462..."
    run_root rm -rf /opt/Kumir2X-1462
  fi
  if [ -f "$HOME/.local/share/applications/kumir.desktop" ]; then
    rm -f "$HOME/.local/share/applications/kumir.desktop"
  fi
  ok "Кумир удалён."
}

detect_target() {
  if [ ! -f /etc/os-release ]; then
    echo "unknown"
    return
  fi

  # shellcheck disable=SC1091
  . /etc/os-release

  local id="${ID:-}"
  local ver="${VERSION_ID:-}"
  local codename="${VERSION_CODENAME:-}"
  local u_codename="${UBUNTU_CODENAME:-}"

  id="${id,,}"
  codename="${codename,,}"
  u_codename="${u_codename,,}"

  case "$id" in
    ubuntu)
      case "$ver" in
        22.04*) echo "ubuntu-22.04"; return ;;
        24.04*) echo "ubuntu-24.04"; return ;;
        26.04*) echo "ubuntu-26.04"; return ;;
      esac
      ;;
    zorin)
      case "$ver" in
        17*) echo "ubuntu-22.04"; return ;;
        18*) echo "ubuntu-24.04"; return ;;
      esac
      ;;
    astra|astralinux|astralinuxse)
      case "$ver" in
        1.7*|2.12*) echo "astra-1.7"; return ;;
        1.8*)       echo "astra-1.8"; return ;;
      esac
      ;;
    debian)
      case "$ver" in
        10*) echo "astra-1.7"; return ;;
        11*|12*) echo "astra-1.8"; return ;;
      esac
      ;;
  esac

  case "${u_codename:-$codename}" in
    jammy)    echo "ubuntu-22.04" ;;
    noble)    echo "ubuntu-24.04" ;;
    resolute) echo "ubuntu-26.04" ;;
    bookworm) echo "astra-1.8" ;;
    buster)   echo "astra-1.7" ;;
    *)        echo "unknown" ;;
  esac
}

build_from_source() {
  info "Запуск локальной сборки Кумир 2 из исходников ($UPSTREAM_REPO)..."
  run_root apt-get update
  run_root env DEBIAN_FRONTEND=noninteractive apt-get install -y \
    git build-essential cmake python3 pkg-config \
    zlib1g-dev libbz2-dev libboost-dev \
    qtbase5-dev qtdeclarative5-dev qttools5-dev qttools5-dev-tools \
    libqt5x11extras5-dev qtscript5-dev qtmultimedia5-dev \
    libqt5svg5-dev libqt5xmlpatterns5-dev

  _CLEANUP_DIR=$(mktemp -d /tmp/kumir2-src.XXXXXX)
  local tmp_dir="$_CLEANUP_DIR"

  git clone --depth 1 "$UPSTREAM_REPO" "$tmp_dir/kumir2"
  rm -rf "$tmp_dir/kumir2/src/3rdparty/boost-1.54.0"

  python3 - "$tmp_dir/kumir2" <<'PYEOF'
import pathlib, re, sys

src_root = pathlib.Path(sys.argv[1])

helper = """
static inline int kumir_safe_XkbGetIndicatorState(Display *dpy, unsigned int deviceSpec, unsigned int *pStateRtrn) {
    if (!dpy || !QGuiApplication::platformName().contains(QStringLiteral("xcb"))) {
        if (pStateRtrn) *pStateRtrn = 0;
        return 0;
    }
    return XkbGetIndicatorState(dpy, deviceSpec, pStateRtrn);
}
"""
for cpp in src_root.rglob("*.cpp"):
    text = cpp.read_text(encoding="utf-8", errors="ignore")
    if "XkbGetIndicatorState(" not in text:
        continue
    xkb_inc = re.search(r'^\s*#include\s+[<"]X11/XKBlib\.h[>"][^\n]*\n', text, re.MULTILINE)
    if xkb_inc:
        pos = xkb_inc.end()
    else:
        includes = list(re.finditer(r'^\s*#include\s+[^\n]+\n', text, re.MULTILINE))
        if not includes:
            continue
        pos = includes[-1].end()
    head = "#include <QGuiApplication>\n" + text[:pos]
    tail = re.sub(r'\bXkbGetIndicatorState\s*\(', 'kumir_safe_XkbGetIndicatorState(', text[pos:])
    cpp.write_text(head + helper + tail, encoding="utf-8")

xcb_guard = (
    '\n    if (!getenv("KUMIR_ALLOW_WAYLAND") && getenv("DISPLAY")) {'
    '\n        const char *qpa = getenv("QT_QPA_PLATFORM");'
    '\n        if (!qpa || strstr(qpa, "wayland") != NULL) {'
    '\n            setenv("QT_QPA_PLATFORM", "xcb", 1);'
    '\n        }'
    '\n    }'
)
for cpp in src_root.rglob("*.cpp"):
    text = cpp.read_text(encoding="utf-8", errors="ignore")
    if re.search(r'\bint\s+main\s*\(', text) and re.search(r'\b(Q(?:Gui|Core)?Application|Application)\b', text):
        new_text = re.sub(r'(\bint\s+main\s*\([^)]*\)\s*\{)', r'\1' + xcb_guard, text, count=1)
        if new_text != text:
            cpp.write_text("#include <stdlib.h>\n#include <string.h>\n" + new_text, encoding="utf-8")
PYEOF

  export QT_SELECT=qt5
  export PATH="/usr/lib/qt5/bin:/usr/lib/x86_64-linux-gnu/qt5/bin:$PATH"
  mkdir -p "$tmp_dir/build"
  cd "$tmp_dir/build"
  cmake "$tmp_dir/kumir2" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DUSE_QT=5 \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5

  make -j"$(nproc)"
  run_root make install
  run_root ldconfig || true
  if command -v update-desktop-database >/dev/null 2>&1; then
    run_root update-desktop-database -q /usr/share/applications || true
  fi
  ok "Кумир 2 успешно собран из исходников и установлен в /usr!"
}

install_from_release() {
  local arch target
  arch=$(dpkg --print-architecture 2>/dev/null || uname -m)
  target=$(detect_target)

  if [ "$arch" != "amd64" ] || [ "$target" = "unknown" ]; then
    warn "Готовый бинарный пакет для (${arch}, ${target}) не найден."
    warn "Переключаемся на сборку из исходного кода..."
    build_from_source
    return
  fi

  info "Обнаружена совместимая платформа: ${target} (${arch})"

  if ! command -v curl >/dev/null 2>&1; then
    info "Установка curl..."
    run_root apt-get update
    run_root env DEBIAN_FRONTEND=noninteractive apt-get install -y curl ca-certificates
  fi

  local api_url="https://api.github.com/repos/${REPO_SLUG}/releases/latest"
  info "Поиск последнего релиза в ${REPO_SLUG}..."

  local release_json deb_url sums_url
  release_json=$(curl -fsSL "$api_url" || true)

  if [ -z "$release_json" ]; then
    warn "Не удалось получить список релизов с GitHub API. Переход к сборке из исходников..."
    build_from_source
    return
  fi

  deb_url=$(printf '%s\n' "$release_json" \
    | grep -oE '"browser_download_url": *"[^"]+"' \
    | cut -d'"' -f4 \
    | grep -E "_${target}_${arch}\.deb$" \
    | head -n1 || true)

  sums_url=$(printf '%s\n' "$release_json" \
    | grep -oE '"browser_download_url": *"[^"]+"' \
    | cut -d'"' -f4 \
    | grep -E 'SHA256SUMS\.txt$' \
    | head -n1 || true)

  if [ -z "$deb_url" ]; then
    warn "В последнем релизе нет .deb для ${target}_${arch}. Переход к сборке из исходников..."
    build_from_source
    return
  fi

  _CLEANUP_DIR=$(mktemp -d /tmp/kumir2-install.XXXXXX)
  local tmp_dir="$_CLEANUP_DIR"
  local deb_file="$tmp_dir/$(basename "$deb_url")"

  info "Скачивание $(basename "$deb_url")..."
  curl -fL --progress-bar "$deb_url" -o "$deb_file"

  if [ -n "$sums_url" ] && command -v sha256sum >/dev/null 2>&1; then
    info "Проверка контрольной суммы SHA256..."
    curl -fsSL "$sums_url" -o "$tmp_dir/SHA256SUMS.txt"
    (
      cd "$tmp_dir"
      grep "$(basename "$deb_file")" SHA256SUMS.txt | sha256sum -c -
    )
  fi

  if [ -d /opt/Kumir2X-1462 ]; then
    warn "Обнаружена старая установка /opt/Kumir2X-1462 (Qt4). Очистка..."
    run_root rm -rf /opt/Kumir2X-1462
    rm -f "$HOME/.local/share/applications/kumir.desktop" || true
  fi

  info "Установка пакета и системных зависимостей Qt5..."
  run_root apt-get update
  run_root env DEBIAN_FRONTEND=noninteractive apt-get install -y "$deb_file"

  ok "Кумир 2 успешно установлен!"
  echo -e "Запуск из терминала: ${GREEN}kumir2-classic${NC} или через меню приложений («Кумир 2»)."
}

main() {
  local mode="install"
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --build-from-source) mode="source" ;;
      --uninstall)         mode="uninstall" ;;
      -h|--help)           usage; exit 0 ;;
      *) err "Неизвестный аргумент: $1"; usage; exit 1 ;;
    esac
    shift
  done

  case "$mode" in
    uninstall) uninstall_kumir ;;
    source)    build_from_source ;;
    install)   install_from_release ;;
  esac
}

main "$@"
#!/usr/bin/env bash
set -euo pipefail

# Использование: ./scripts/build-deb.sh <target_distro> <kumir_ref> <pkg_version> <out_dir>
TARGET="${1:?Не указан target (например: ubuntu-24.04)}"
KUMIR_REF="${2:-master}"
PKG_VERSION="${3:-2.1.0}"
OUT_DIR="${4:-/work/dist}"

export DEBIAN_FRONTEND=noninteractive
export QT_SELECT=qt5
export PATH="/usr/lib/qt5/bin:/usr/lib/x86_64-linux-gnu/qt5/bin:$PATH"

echo "=== Подготовка окружения для $TARGET (Kumir2 ref: $KUMIR_REF, version: $PKG_VERSION) ==="

# Для Debian 10 Buster (база Astra Linux 1.7) репозитории перенесены в archive.debian.org
if grep -qiE 'VERSION_CODENAME=buster|buster/sid' /etc/os-release 2>/dev/null; then
  sed -i 's|http://deb.debian.org/debian|http://archive.debian.org/debian|g' /etc/apt/sources.list
  sed -i 's|http://security.debian.org/debian-security|http://archive.debian.org/debian-security|g' /etc/apt/sources.list
  echo 'Acquire::Check-Valid-Until "false";' > /etc/apt/apt.conf.d/99no-check-valid-until
fi

apt-get update
apt-get install -y --no-install-recommends \
  ca-certificates \
  git \
  build-essential \
  cmake \
  python3 \
  pkg-config \
  dpkg-dev \
  fakeroot \
  file \
  zlib1g-dev \
  libbz2-dev \
  libboost-dev \
  qtbase5-dev \
  qtdeclarative5-dev \
  qttools5-dev \
  qttools5-dev-tools \
  libqt5x11extras5-dev \
  qtscript5-dev \
  qtmultimedia5-dev \
  libqt5svg5-dev \
  libqt5xmlpatterns5-dev

WORKDIR="/tmp/kumir2-build"
SRC_DIR="$WORKDIR/src"
BUILD_DIR="$WORKDIR/build"
PKG_DIR="$WORKDIR/pkg"

rm -rf "$WORKDIR"
mkdir -p "$SRC_DIR" "$BUILD_DIR" "$PKG_DIR" "$OUT_DIR"

echo "=== Клонирование https://github.com/a-a-maly/kumir2.git ($KUMIR_REF) ==="
git clone --depth 1 --branch "$KUMIR_REF" https://github.com/a-a-maly/kumir2.git "$SRC_DIR" || {
  git clone https://github.com/a-a-maly/kumir2.git "$SRC_DIR"
  git -C "$SRC_DIR" checkout "$KUMIR_REF"
}

# Используем системный Boost из дистрибутива (устраняет проблемы старого Boost 1.54 на современных GCC 14/15/16)
if [ -d "$SRC_DIR/src/3rdparty/boost-1.54.0" ]; then
  rm -rf "$SRC_DIR/src/3rdparty/boost-1.54.0"
fi

echo "=== Применение патча совместимости с Wayland ==="
python3 - <<'PYEOF'
import pathlib, re

src_root = pathlib.Path("/tmp/kumir2-build/src")

# 1. Безопасная обёртка для всех вызовов XkbGetIndicatorState (исключает SIGSEGV на Wayland / NULL Display)
patched_xkb = 0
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
    patched_xkb += 1
    print("Patched XkbGetIndicatorState in:", cpp)

# 2. При наличии XWayland (DISPLAY) переключаем Qt на xcb, даже если в сессии уже стоит QT_QPA_PLATFORM=wayland
patched_main = 0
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
        new_text = re.sub(
            r'(\bint\s+main\s*\([^)]*\)\s*\{)',
            r'\1' + xcb_guard,
            text,
            count=1
        )
        if new_text != text:
            new_text = "#include <stdlib.h>\n#include <string.h>\n" + new_text
            cpp.write_text(new_text, encoding="utf-8")
            patched_main += 1
            print("Patched Wayland->xcb guard in:", cpp)

assert patched_xkb > 0, "XkbGetIndicatorState call site not found!"
assert patched_main > 0, "main() entry point not found!"
PYEOF

echo "=== Конфигурация CMake (Qt5) ==="
cd "$BUILD_DIR"
# CMAKE_POLICY_VERSION_MINIMUM=3.5 необходим для CMake 4.x (Ubuntu 26.04)
cmake "$SRC_DIR" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DUSE_QT=5 \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5

echo "=== Компиляция ==="
make -j"$(nproc)"

echo "=== Установка во временный каталог пакета ==="
make DESTDIR="$PKG_DIR" install

# Если библиотеки установились в /usr/lib64, добавляем конфиг ld.so.conf.d
if [ -d "$PKG_DIR/usr/lib64" ]; then
  mkdir -p "$PKG_DIR/etc/ld.so.conf.d"
  {
    echo "/usr/lib64"
    [ -d "$PKG_DIR/usr/lib64/kumir2" ] && echo "/usr/lib64/kumir2"
  } > "$PKG_DIR/etc/ld.so.conf.d/kumir2.conf"
fi

# Добавляем MIME-ассоциацию для файлов .kum и .kumir, если её ещё нет
mkdir -p "$PKG_DIR/usr/share/mime/packages"
if [ ! -f "$PKG_DIR/usr/share/mime/packages/kumir2.xml" ]; then
  cat > "$PKG_DIR/usr/share/mime/packages/kumir2.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
  <mime-type type="application/x-kumir">
    <comment>Kumir source file</comment>
    <comment xml:lang="ru">Программа на языке Кумир</comment>
    <glob pattern="*.kum"/>
    <glob pattern="*.kumir"/>
  </mime-type>
</mime-info>
EOF
fi

# Гарантируем наличие основного .desktop файла для меню приложений
mkdir -p "$PKG_DIR/usr/share/applications"
if ! find "$PKG_DIR/usr/share/applications" -name '*.desktop' | grep -q .; then
  cat > "$PKG_DIR/usr/share/applications/kumir2-classic.desktop" <<'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=Kumir 2
Name[ru]=Кумир 2
Comment=Kumir 2 programming environment
Comment[ru]=Среда программирования алгоритмического языка Кумир 2
Exec=kumir2-classic %f
Icon=kumir2-classic
Categories=Development;Education;Science;
Keywords=алгоритмы;робот;чертёжник;школьный;Кумир;Kumir;
MimeType=application/x-kumir;
Terminal=false
StartupNotify=true
EOF
fi

echo "=== Вычисление зависимостей через dpkg-shlibdeps ==="
SHLIB_CTX="$WORKDIR/shlib-ctx"
mkdir -p "$SHLIB_CTX/debian"
touch "$SHLIB_CTX/debian/control"

SHLIB_ARGS=()
LD_DIRS=()
while IFS= read -r dir; do
  SHLIB_ARGS+=("-l$dir")
  LD_DIRS+=("$dir")
done < <(find "$PKG_DIR/usr" -type f -name '*.so*' -exec dirname {} \; | sort -u)

if [ "${#LD_DIRS[@]}" -gt 0 ]; then
  EXTRA_LD=$(IFS=:; echo "${LD_DIRS[*]}")
  export LD_LIBRARY_PATH="${EXTRA_LD}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

ELF_FILES=()
while IFS= read -r -d '' f; do
  if file -b "$f" | grep -q "ELF"; then
    ELF_FILES+=("$f")
  fi
done < <(find "$PKG_DIR/usr" -type f -print0)

cd "$SHLIB_CTX"
DEPS_LINE=$(dpkg-shlibdeps --ignore-missing-info "${SHLIB_ARGS[@]}" -O "${ELF_FILES[@]}" | sed -n 's/^shlibs:Depends=//p')
EXTRA_DEPS="shared-mime-info, desktop-file-utils"
if [ -n "$DEPS_LINE" ]; then
  FULL_DEPENDS="${DEPS_LINE}, ${EXTRA_DEPS}"
else
  FULL_DEPENDS="${EXTRA_DEPS}"
fi

echo "Зависимости пакета: $FULL_DEPENDS"

ARCH=$(dpkg --print-architecture)
INSTALLED_SIZE=$(du -sk "$PKG_DIR/usr" | awk '{print $1}')

mkdir -p "$PKG_DIR/DEBIAN"
cat > "$PKG_DIR/DEBIAN/control" <<EOF
Package: kumir2
Version: ${PKG_VERSION}
Section: education
Priority: optional
Architecture: ${ARCH}
Installed-Size: ${INSTALLED_SIZE}
Maintainer: vex-ru <https://github.com/vex-ru/kumir-install>
Homepage: https://github.com/a-a-maly/kumir2
Depends: ${FULL_DEPENDS}
Recommends: qtwayland5
Provides: kumir
Description: Kumir 2 programming system (Qt5)
 Educational programming environment developed by NIISI RAS
 for teaching algorithms and programming in schools and universities.
 Built from https://github.com/a-a-maly/kumir2 with Qt5 support.
EOF

cat > "$PKG_DIR/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
ldconfig || true
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications || true
fi
if command -v update-mime-database >/dev/null 2>&1; then
  update-mime-database /usr/share/mime >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor >/dev/null 2>&1 || true
fi
exit 0
EOF

cat > "$PKG_DIR/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
ldconfig || true
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications || true
fi
if command -v update-mime-database >/dev/null 2>&1; then
  update-mime-database /usr/share/mime >/dev/null 2>&1 || true
fi
exit 0
EOF

chmod 0755 "$PKG_DIR/DEBIAN/postinst" "$PKG_DIR/DEBIAN/postrm"

DEB_NAME="kumir2_${PKG_VERSION}_${TARGET}_${ARCH}.deb"
echo "=== Сборка пакета $OUT_DIR/$DEB_NAME ==="
fakeroot dpkg-deb --build "$PKG_DIR" "$OUT_DIR/$DEB_NAME"
ls -lh "$OUT_DIR/$DEB_NAME"
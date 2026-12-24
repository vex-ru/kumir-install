# Кумир 2 (Kumir 2) — установка в Linux одной командой

[![Build & Release](https://github.com/vex-ru/kumir-install/actions/workflows/build-release.yml/badge.svg)](https://github.com/vex-ru/kumir-install/actions/workflows/build-release.yml)
[![GitHub Release](https://img.shields.io/github/v/release/vex-ru/kumir-install?label=%D0%A0%D0%B5%D0%BB%D0%B8%D0%B7)](https://github.com/vex-ru/kumir-install/releases/latest)
[![Лицензия скриптов: MIT](https://img.shields.io/badge/%D0%A1%D0%BA%D1%80%D0%B8%D0%BF%D1%82%D1%8B-MIT-blue.svg)](LICENSE)
[![Лицензия Кумир 2: GPLv2](https://img.shields.io/badge/%D0%9A%D1%83%D0%BC%D0%B8%D1%80%202-GPLv2-green.svg)](https://github.com/a-a-maly/kumir2/blob/master/LICENSE.md)
![Совместимость](https://img.shields.io/badge/OS-Ubuntu%2022%20%7C%2024%20%7C%2026%20%7C%20Zorin%20OS%20%7C%20Astra%20Linux-brightgreen)

**Kumir Install** — автоматическая сборка и простая установка актуальной версии среды программирования **Кумир 2** на базе **Qt5** из поддерживаемого апстрим-репозитория [`a-a-maly/kumir2`](https://github.com/a-a-maly/kumir2).

> ⚡️ **Установите Кумир 2 одной командой в терминале Linux:**
> ```bash
> curl -fsSL https://raw.githubusercontent.com/vex-ru/kumir-install/main/install.sh | bash
> ```

---

## ✨ Почему именно эта сборка?

Раньше установка Кумира на современные дистрибутивы Linux требовала добавления сторонних PPA с устаревшим **Qt4**. Данный проект решает эту проблему полностью:

- ✅ **Актуальный исходный код**: пакеты автоматически собираются через GitHub Actions из [`a-a-maly/kumir2`](https://github.com/a-a-maly/kumir2) с исправлениями последних лет (включая стабильность под Wayland и актуальные версии исполнителей).
- ✅ **Нативная работа на Qt5**: больше не нужны сторонние PPA и старые библиотеки Qt4 — все зависимости ставятся из официальных репозиториев вашей ОС.
- ✅ **Чистый `.deb`-пакет**: простая установка, обновление и удаление стандартными средствами `apt` / `dpkg`.
- ✅ **Интеграция с системой**: ярлыки в меню приложений («Разработка» и «Образование») и ассоциация файлов `.kum` / `.kumir`.

---

## 🐧 Поддерживаемые операционные системы

| Дистрибутив | Версии | Используемый пакет в Releases | Способ установки |
|---|---|---|---|
| **Ubuntu** | 22.04 LTS, 24.04 LTS, 26.04 LTS | `ubuntu-22.04` / `24.04` / `26.04` | Автоматически (`.deb`) |
| **Zorin OS** | 17 (база 22.04), 18 (база 24.04) | `ubuntu-22.04` / `ubuntu-24.04` | Автоматически (`.deb`) |
| **Astra Linux** | 1.7 (Debian 10), 1.8 (Debian 12) | `astra-1.7` / `astra-1.8` | Автоматически (`.deb`) |
| **Linux Mint / Pop!_OS / Debian** | На базе 22.04 / 24.04 / 26.04 / Debian 10–12 | Определяется автоматически | Автоматически (`.deb`) |
| **Прочие / ARM64** | Любой Debian/Ubuntu-совместимый дистрибутив | Локальная компиляция | Фоллбэк из исходников |

---

## 📦 Установка и удаление

### Способ 1: Установка одной командой (рекомендуется)

Откройте терминал и выполните:

```bash
curl -fsSL https://raw.githubusercontent.com/vex-ru/kumir-install/main/install.sh | bash
```

Скрипт сам:
1. Определит вашу операционную систему и версию.
2. Скачает подходящий `.deb`-пакет из [последнего релиза](https://github.com/vex-ru/kumir-install/releases/latest) и проверит его контрольную сумму `SHA256`.
3. При наличии старой версии (`/opt/Kumir2X-1462`) аккуратно очистит её.
4. Установит Кумир 2 и необходимые библиотеки Qt5 через `apt`.

### Способ 2: Ручная установка `.deb`-пакета

1. Перейдите в раздел [Releases](https://github.com/vex-ru/kumir-install/releases/latest) и скачайте `.deb` для вашей ОС.
2. Установите пакет командой:
   ```bash
   sudo apt update
   sudo apt install ./kumir2_*_amd64.deb
   ```

### Принудительная сборка из исходников через скрипт

Если вы хотите собрать свежую версию локально без скачивания готового `.deb`:

```bash
curl -fsSL https://raw.githubusercontent.com/vex-ru/kumir-install/main/install.sh | bash -s -- --build-from-source
```

### Удаление Кумир 2

Через `apt`:
```bash
sudo apt remove kumir2
```
Или через скрипт:
```bash
curl -fsSL https://raw.githubusercontent.com/vex-ru/kumir-install/main/install.sh | bash -s -- --uninstall
```

---

## 🛠️ Ручная сборка из исходных кодов

Инструкция для разработчиков и администраторов, желающих собрать проект вручную из [`a-a-maly/kumir2`](https://github.com/a-a-maly/kumir2).

### Системные требования

- **CMake** (версии 3.0 или выше; на Ubuntu 26.04 используется CMake 4.x)
- **Python 3** (версии 3.2 или выше)
- **Компилятор C/C++** (GCC или Clang)
- **Qt 5** (версии 5.3.0 или выше) с набором библиотек для разработки
- **Boost** (заголовочные файлы) и **zlib**

### Установка зависимостей (Ubuntu / Zorin OS / Astra Linux / Debian)

```bash
sudo apt update
sudo apt install -y build-essential cmake python3 git pkg-config \
    zlib1g-dev libbz2-dev libboost-dev \
    qtbase5-dev qtdeclarative5-dev qttools5-dev qttools5-dev-tools \
    libqt5x11extras5-dev qtscript5-dev qtmultimedia5-dev \
    libqt5webkit5-dev libqt5svg5-dev libqt5xmlpatterns5-dev
```

### Процесс сборки

1. **Клонируйте репозиторий**:
   ```bash
   git clone https://github.com/a-a-maly/kumir2.git
   cd kumir2
   ```

2. **(Рекомендуется для современных GCC 13–15)** Удалите встроенную старую копию Boost 1.54.0, чтобы использовался системный `libboost-dev`:
   ```bash
   rm -rf src/3rdparty/boost-1.54.0
   ```

3. **Создайте директорию для сборки** и запустите конфигурацию CMake (флаг `-DCMAKE_POLICY_VERSION_MINIMUM=3.5` нужен для совместимости с CMake 4.x в Ubuntu 26.04):
   ```bash
   mkdir build && cd build
   cmake .. \
     -DCMAKE_BUILD_TYPE=Release \
     -DCMAKE_INSTALL_PREFIX=/usr \
     -DUSE_QT=5 \
     -DCMAKE_POLICY_VERSION_MINIMUM=3.5
   ```

4. **Скомпилируйте и установите**:
   ```bash
   make -j$(nproc)
   sudo make install
   ```

---

## 🔧 Устранение неполадок

### Ошибка на Wayland или проблемы с отрисовкой окна
Если на вашей графической сессии (например, в старых окружениях или при специфических драйверах) окно запускается некорректно под Wayland, попробуйте запуск в режиме XWayland:
```bash
QT_QPA_PLATFORM=xcb kumir2-classic
```

### Ошибка CMake 4.x: `Compatibility with CMake < 3.5 has been removed`
На Ubuntu 26.04 (и других свежих дистрибутивах с CMake 4.x) обязательно передавайте флаг:
```bash
-DCMAKE_POLICY_VERSION_MINIMUM=3.5
```

### Модуль `llvmcodegenerator` отключен
В выводе CMake может встречаться строка `main: data= [llvmcodegenerator]`. Это нормальное поведение: генерация нативного кода через LLVM отключена по умолчанию и не требуется для работы исполнителей («Робот», «Чертёжник», «Черепаха» и др.) и обучения.

---

## 📜 Лицензия

- Исходный код среды программирования **Кумир 2** ([`a-a-maly/kumir2`](https://github.com/a-a-maly/kumir2)) распространяется под лицензией **GPLv2**.
- Скрипты установки и автоматизации сборки в данном репозитории распространяются под лицензией **MIT** (подробности в файле [LICENSE](LICENSE)).

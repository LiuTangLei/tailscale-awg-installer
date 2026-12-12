# Tailscale + AmneziaWG / QUIC

[English](../README.md) · [中文](README-zh.md) · [فارسی](README-fa.md) · [Релизы](https://github.com/LiuTangLei/tailscale/releases/latest)

**Current desktop/server release: [v1.106.4-r3](https://github.com/LiuTangLei/tailscale/releases/tag/v1.106.4-r3).** Router and mobile clients are released separately in the repositories below.
Форк Tailscale с транспортами AmneziaWG и обфусцированным QUIC. Работает с официальным control plane Tailscale и с Headscale и ведёт себя как обычный Tailscale, пока вы не выберете другой транспорт.

[![Release](https://img.shields.io/github/v/release/LiuTangLei/tailscale?label=release)](https://github.com/LiuTangLei/tailscale/releases/latest) [![Docker](https://img.shields.io/docker/v/ltlei/tailscale-awg?sort=semver&label=docker)](https://hub.docker.com/r/ltlei/tailscale-awg/tags)

Номера версий совпадают с upstream: форк `vX.Y.Z` основан на Tailscale `vX.Y.Z`; `-rN` обозначает maintenance-релиз форка для этой версии upstream. Установщики сравнивают `-rN` численно и предпочитают старший maintenance-релиз для той же версии upstream.

## Возможности

- **Три транспорта на уровне узла**: стандартный WireGuard (по умолчанию), AWG v3 / v2 и QUIC.
- **AWG v3**: защита заголовков, padding содержимого и случайные тайминги. AWG v2 оставлен для старых узлов.
- **QUIC**: HTTP/3 поверх TLS с настроенным BBRv3. Узлы доверяют друг другу по ключу узла автоматически, синхронизировать параметры не нужно.
- **Переподключение 0-RTT** между узлами v1.104.2+: одноразовые билеты и откат к полному рукопожатию. Совместимость с QUIC-узлами v1.104.1 сохранена.
- **Устойчивость к переупорядочиванию**: QUIC-пакеты, пришедшие не по порядку, больше не отбрасываются как дубликаты.
- **Роль сервера (опционально)**: после `tailscale awg server on` клиенты подключаются к этому узлу с TLS ClientHello в стиле Chromium.
- **Переключение одной командой** с автоматическим перезапуском и диагностика `tailscale awg doctor`.
- **Безопасное обновление**: установщики проверяют SHA-256, откатываются при ошибке и сохраняют текущий транспорт.

## Установка

Для Linux и macOS нужен `jq`. Даже с указанным тегом необходим прямой доступ к `api.github.com`. Установка прерывается при несовпадении тега или отсутствии одной из двух контрольных сумм SHA-256.

| Платформа | Установка / загрузка | Версия |
| --- | --- | --- |
| Linux | `curl -fsSL https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-linux.sh \| bash` | [![release](https://img.shields.io/github/v/release/LiuTangLei/tailscale?label=)](https://github.com/LiuTangLei/tailscale/releases/latest) |
| macOS | `curl -fsSL https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-macos.sh \| bash` | [![release](https://img.shields.io/github/v/release/LiuTangLei/tailscale?label=)](https://github.com/LiuTangLei/tailscale/releases/latest) |
| Windows (PowerShell от администратора) | `iwr -useb https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-windows.ps1 \| iex` | [![release](https://img.shields.io/github/v/release/LiuTangLei/tailscale?label=)](https://github.com/LiuTangLei/tailscale/releases/latest) |
| Docker | `ltlei/tailscale-awg:latest` ([см. ниже](#docker)) | [![docker](https://img.shields.io/docker/v/ltlei/tailscale-awg?sort=semver&label=)](https://hub.docker.com/r/ltlei/tailscale-awg/tags) |
| OpenWrt | [Установщик, пакеты и репозиторий](https://github.com/LiuTangLei/openwrt-tailscale-awg) | [![openwrt](https://img.shields.io/github/v/release/LiuTangLei/openwrt-tailscale-awg?label=)](https://github.com/LiuTangLei/openwrt-tailscale-awg/releases/latest) |
| ASUS / Merlin | [Установка одной командой](../README.md#asus-stock--merlin) | [![asus](https://img.shields.io/github/v/release/LiuTangLei/openwrt-tailscale-awg?label=)](https://github.com/LiuTangLei/openwrt-tailscale-awg/releases/latest) |
| MikroTik RouterOS (ARMv7) | [Установка на USB одной командой в WebFig или WinBox](https://github.com/LiuTangLei/openwrt-tailscale-awg/blob/mikrotik-v1.106.4-r3/mikrotik/README.md) | [v1.106.4-r3](https://github.com/LiuTangLei/openwrt-tailscale-awg/releases/tag/mikrotik-v1.106.4-r3) |
| Android | [Подписанный APK](https://github.com/LiuTangLei/tailscale-android/releases/latest) | [![android](https://img.shields.io/github/v/release/LiuTangLei/tailscale-android?label=)](https://github.com/LiuTangLei/tailscale-android/releases/latest) |
| iOS | [AwgScale IPA](https://github.com/LiuTangLei/AwgScale/releases/latest) | [![ios](https://img.shields.io/github/v/release/LiuTangLei/AwgScale?label=)](https://github.com/LiuTangLei/AwgScale/releases/latest) |

- Ручная установка для Linux, macOS, Windows, OpenWrt и мобильных устройств: [manual installation guide](manual-install.md) (на английском).
- Установщики для ПК ставят последний релиз на x86_64 / ARM64; установщик Linux также поддерживает 32-битный ARMv7, когда релиз публикует ресурсы `linux-armv7`. Чтобы закрепить версию, добавьте `--version <tag>` (Windows: `-Version <tag>`), в том числе maintenance-тег, например `v1.106.4-r3`; на Linux / macOS `--uninstall` удаляет установку.
- На macOS используется служба CLI/utun; при переходе с Tailscale.app нужно войти заново.
- GUI для Windows должен совпадать с базовой версией Tailscale форка.
- Для iOS нужен TrollStore или entitlement Packet Tunnel; IPA не подписан для App Store.
- Обновление системным пакетным менеджером может вернуть официальные бинарники. Если команда `tailscale awg` пропала, запустите установщик снова.

## Зеркала GitHub

Загрузите скрипт напрямую с GitHub. Для ускорения загрузки проверяемых файлов используйте `--mirror` в Linux и macOS или `-MirrorPrefix` в Windows.

```bash
# macOS: замените install-linux.sh на install-macos.sh
curl -fsSL https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-linux.sh \
  | bash -s -- --mirror https://ghfast.top
```

```powershell
$m = 'https://ghfast.top'
$code = (iwr -useb "https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-windows.ps1").Content
& ([scriptblock]::Create($code)) -MirrorPrefix $m
```

| Зеркало | Примечание |
| --- | --- |
| `https://ghfast.top` | Используется по умолчанию в установщике OpenWrt |
| `https://gh-proxy.org` | Используется установщиком OpenWrt |
| Своё | Любой прокси формата `https://<зеркало>/https://github.com/...`, например собственный [gh-proxy](https://github.com/hunshcn/gh-proxy) на Cloudflare Workers или в Docker |

- Публичные зеркала — сторонние сервисы, они могут измениться или перестать работать. Для важных машин используйте своё зеркало.
- OpenWrt: установщик сам перебирает эти зеркала; для своего используйте `install.sh --custom-proxy`.

## Подключение и настройка

```bash
tailscale up
```

Для Headscale: `tailscale up --login-server https://your-headscale-domain`.

| Действие | Команда |
| --- | --- |
| Выбрать AWG v3 (по умолчанию), v2 или QUIC | `tailscale awg set` |
| Включить QUIC | `tailscale awg set --yes quic` |
| Показать / сохранить AWG JSON | `tailscale awg get` |
| Применить сохранённый JSON | `tailscale awg set '<JSON>'` |
| Скопировать профиль совместимого узла в сети | `tailscale awg sync` |
| Объявить узел QUIC-сервером | `tailscale awg server on` |
| Вернуться к стандартному WireGuard | `tailscale awg reset` |
| Активный режим / диагностика | `tailscale awg status` / `tailscale awg doctor` |

- У узлов AWG общие поля должны совпадать. Сгенерируйте профиль один раз, сохраните JSON и распространите его или используйте `sync`.
- QUIC действует на весь узел, и его должны включить все взаимодействующие узлы. Автоматического отката на WireGuard нет. Включение QUIC очищает профиль AWG — сохраните JSON заранее, если он понадобится.
- Смена транспорта перезапускает локальную службу и ненадолго прерывает VPN. Сохраните другой способ доступа к удалённым машинам.

## Docker

Используйте [docker-compose.yml](../docker-compose.yml) с образом `ltlei/tailscale-awg:latest` или `:v1.106` на amd64, arm64, arm/v7 или 386. Эти теги в реестре могут отставать от выпусков на GitHub.

```bash
curl -fsSLO https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/docker-compose.yml
docker compose pull
docker compose up -d
docker compose exec tailscaled tailscale up
```

**Автономный импорт v1.106.4-r3.** Загрузите с GitHub многоплатформенный архив OCI [tailscale-awg_1.106.4-r3_oci.tar](https://github.com/LiuTangLei/tailscale/releases/download/v1.106.4-r3/tailscale-awg_1.106.4-r3_oci.tar) и [SHA256SUMS](https://github.com/LiuTangLei/tailscale/releases/download/v1.106.4-r3/SHA256SUMS). Скопируйте оба файла в один каталог на компьютере с Linux и хранилищем образов Docker на базе containerd. В этом каталоге выполните команды ниже.

```bash
archive=tailscale-awg_1.106.4-r3_oci.tar
grep -F "  $archive" SHA256SUMS | sha256sum -c - &&
  docker image load -i "$archive" &&
  docker image tag sha256:ec71b4146f36c187bdc9946dbe88816b46d030e847225cc6dd3b0769534e842a ltlei/tailscale-awg:local-v1.106.4-r3
```

Для автономного запуска укажите образ `ltlei/tailscale-awg:local-v1.106.4-r3` для сервиса `tailscaled` в файле Compose. Пропустите `docker compose pull` и запустите `docker compose up -d --pull never`.

Для Headscale добавьте `--login-server https://your-headscale-domain`. Для входа без участия передавайте `TS_AUTHKEY` приватно и никогда не коммитьте его.

Внутри контейнера сначала подготовьте смену транспорта, затем перезапустите контейнер:

```bash
docker compose exec tailscaled tailscale awg set --no-restart --yes quic
docker compose restart tailscaled
```

Для AWG замените `--yes quic` на `'<JSON>'`.

- Сохраняйте команду образа `containerboot` и **весь** каталог `./tailscale-state`. Не используйте одно живое состояние узла в нескольких демонах.
- Режиму TUN нужны `/dev/net/tun` и `NET_ADMIN`; маршруты действуют внутри контейнера. Exit node и subnet router дополнительно требуют форвардинга и одобрения в control plane. При `TS_AUTH_ONCE=true` последующие изменения маршрутов требуют явного `tailscale set`.
- Без TUN и дополнительных прав используйте **только** [compose.userspace.yml](../compose.userspace.yml) (`docker compose -f compose.userspace.yml up -d` и тот же `-f` для остальных команд). Приложения должны работать через SOCKS5-прокси `1055` или HTTP-прокси `1056`.

## Диагностика

Проверьте `tailscale version`, `tailscale netcheck`, `tailscale awg doctor` и `tailscale ping --tsmp <peer>`. Успешный обычный `tailscale ping` ещё не означает, что трафик приложений проходит. В [issue](https://github.com/LiuTangLei/tailscale-awg-installer/issues) приложите версии и диагностику обоих узлов.

[Лицензия BSD 3-Clause](../LICENSE) · [Tailscale](https://github.com/tailscale/tailscale) · [AmneziaWG](https://github.com/amnezia-vpn/amneziawg-go)

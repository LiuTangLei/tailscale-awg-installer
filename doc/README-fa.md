# Tailscale + AmneziaWG / QUIC

[English](../README.md) · [中文](README-zh.md) · [Русский](README-ru.md) · [انتشارها](https://github.com/LiuTangLei/tailscale/releases/latest)

**Current desktop/server release: [v1.106.4-r4](https://github.com/LiuTangLei/tailscale/releases/tag/v1.106.4-r4).** Router and mobile clients are released separately in the repositories below.
یک فورک Tailscale با ترابری‌های AmneziaWG و QUIC مبهم‌سازی‌شده. با control plane رسمی Tailscale و Headscale کار می‌کند و تا زمانی که ترابری دیگری انتخاب نکنید، مانند Tailscale استاندارد رفتار می‌کند.

[![Release](https://img.shields.io/github/v/release/LiuTangLei/tailscale?label=release)](https://github.com/LiuTangLei/tailscale/releases/latest) [![Docker](https://img.shields.io/docker/v/ltlei/tailscale-awg?sort=semver&label=docker)](https://hub.docker.com/r/ltlei/tailscale-awg/tags)

شماره نسخه‌ها با upstream یکسان است: فورک `vX.Y.Z` بر پایه Tailscale `vX.Y.Z` است و `-rN` نسخه نگهداری فورک روی همان نسخه upstream را نشان می‌دهد. نصب‌کننده‌ها `-rN` را عددی مقایسه می‌کنند و بالاترین نسخه نگهداری را برای همان نسخه upstream ترجیح می‌دهند.

## قابلیت‌ها

- **سه ترابری در سطح گره**: WireGuard استاندارد (پیش‌فرض)، AWG v3 / v2 و QUIC.
- **AWG v3**: محافظت از هدر، padding محتوا و زمان‌بندی تصادفی. AWG v2 برای گره‌های قدیمی همچنان در دسترس است.
- **QUIC**: HTTP/3 روی TLS با BBRv3 تنظیم‌شده. گره‌ها به‌طور خودکار با کلید گره به هم اعتماد می‌کنند و نیازی به همگام‌سازی پارامتر نیست.
- **اتصال مجدد 0-RTT** بین گره‌های v1.104.2 و بالاتر، با بلیت‌های یک‌بارمصرف و بازگشت به دست‌دهی کامل. سازگاری با گره‌های QUIC نسخه v1.104.1 حفظ شده است.
- **پایداری بهتر در جابه‌جایی بسته‌ها**: بسته‌های QUIC که نامرتب می‌رسند دیگر به‌عنوان تکراری دور ریخته نمی‌شوند.
- **نقش سرور (اختیاری)**: با `tailscale awg server on` کلاینت‌ها هنگام اتصال به این گره از TLS ClientHello شبیه Chromium استفاده می‌کنند.
- **تغییر با یک فرمان** همراه با راه‌اندازی مجدد خودکار، و عیب‌یابی با `tailscale awg doctor`.
- **ارتقای امن**: نصب‌کننده‌ها SHA-256 را بررسی می‌کنند، در صورت خطا به حالت قبل برمی‌گردند و ترابری فعال را حفظ می‌کنند.

## نصب

در Linux و macOS به `jq` نیاز دارید. حتی برای نسخهٔ مشخص، اتصال مستقیم به `api.github.com` ضروری است. اگر برچسب اشتباه باشد یا یکی از دو هش SHA-256 در دسترس نباشد نصب متوقف می‌شود.

| پلتفرم | نصب / دانلود | نسخه |
| --- | --- | --- |
| Linux | `curl -fsSL https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-linux.sh \| bash` | [![release](https://img.shields.io/github/v/release/LiuTangLei/tailscale?label=)](https://github.com/LiuTangLei/tailscale/releases/latest) |
| macOS | `curl -fsSL https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-macos.sh \| bash` | [![release](https://img.shields.io/github/v/release/LiuTangLei/tailscale?label=)](https://github.com/LiuTangLei/tailscale/releases/latest) |
| Windows (PowerShell با دسترسی Admin) | `iwr -useb https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-windows.ps1 \| iex` | [![release](https://img.shields.io/github/v/release/LiuTangLei/tailscale?label=)](https://github.com/LiuTangLei/tailscale/releases/latest) |
| Docker | `ltlei/tailscale-awg:latest` ([پایین‌تر](#docker)) | [![docker](https://img.shields.io/docker/v/ltlei/tailscale-awg?sort=semver&label=)](https://hub.docker.com/r/ltlei/tailscale-awg/tags) |
| OpenWrt | [نصب‌کننده، بسته‌ها و مخزن](https://github.com/LiuTangLei/openwrt-tailscale-awg) | [![openwrt](https://img.shields.io/github/v/release/LiuTangLei/openwrt-tailscale-awg?label=)](https://github.com/LiuTangLei/openwrt-tailscale-awg/releases/latest) |
| ASUS / Merlin | [نصب با یک فرمان](../README.md#asus-stock--merlin) | [![asus](https://img.shields.io/github/v/release/LiuTangLei/openwrt-tailscale-awg?label=)](https://github.com/LiuTangLei/openwrt-tailscale-awg/releases/latest) |
| MikroTik RouterOS (ARMv7) | [نصب روی USB با یک فرمان در WebFig یا WinBox](https://github.com/LiuTangLei/openwrt-tailscale-awg/blob/mikrotik-v1.106.4-r4/mikrotik/README.md) | [v1.106.4-r4](https://github.com/LiuTangLei/openwrt-tailscale-awg/releases/tag/mikrotik-v1.106.4-r4) |
| Android | [APK امضاشده](https://github.com/LiuTangLei/tailscale-android/releases/latest) | [![android](https://img.shields.io/github/v/release/LiuTangLei/tailscale-android?label=)](https://github.com/LiuTangLei/tailscale-android/releases/latest) |
| iOS | [AwgScale IPA](https://github.com/LiuTangLei/AwgScale/releases/latest) | [![ios](https://img.shields.io/github/v/release/LiuTangLei/AwgScale?label=)](https://github.com/LiuTangLei/AwgScale/releases/latest) |

- نصب دستی برای Linux، macOS، Windows، OpenWrt و موبایل: [manual installation guide](manual-install.md) (به انگلیسی).
- نصب‌کننده‌های دسکتاپ آخرین نسخه را روی x86_64 / ARM64 نصب می‌کنند؛ نصب‌کننده Linux وقتی Release منابع `linux-armv7` را منتشر کند از ARMv7 32-bit هم پشتیبانی می‌کند. برای تثبیت نسخه `--version <tag>` (در Windows: `-Version <tag>`) را اضافه کنید، از جمله نسخه نگهداری مانند `v1.106.4-r4`. در Linux / macOS، `--uninstall` آن را حذف می‌کند.
- macOS از سرویس CLI/utun استفاده می‌کند؛ انتقال از Tailscale.app نیاز به ورود مجدد دارد.
- رابط گرافیکی Windows باید با نسخه پایه Tailscale این فورک یکسان باشد.
- iOS به TrollStore یا مجوز Packet Tunnel نیاز دارد؛ IPA برای App Store امضا نشده است.
- به‌روزرسانی با مدیر بسته سیستم ممکن است باینری‌های رسمی را برگرداند. اگر فرمان `tailscale awg` ناپدید شد، نصب‌کننده را دوباره اجرا کنید.

## آینه‌های GitHub

اسکریپت را مستقیماً از GitHub بگیرید. برای دانلود فایل‌های بررسی‌شده در Linux و macOS از `--mirror` و در Windows از `-MirrorPrefix` استفاده کنید.

```bash
# macOS: install-linux.sh را با install-macos.sh جایگزین کنید
curl -fsSL https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-linux.sh \
  | bash -s -- --mirror https://ghfast.top
```

```powershell
$m = 'https://ghfast.top'
$code = (iwr -useb "https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/install-windows.ps1").Content
& ([scriptblock]::Create($code)) -MirrorPrefix $m
```

| آینه | توضیح |
| --- | --- |
| `https://ghfast.top` | پیش‌فرض نصب‌کننده OpenWrt |
| `https://gh-proxy.org` | مورد استفاده نصب‌کننده OpenWrt |
| آینه شخصی | هر پروکسی با قالب `https://<mirror>/https://github.com/...`، مثلاً [gh-proxy](https://github.com/hunshcn/gh-proxy) روی Cloudflare Workers یا Docker |

- آینه‌های عمومی سرویس‌های شخص ثالث هستند و ممکن است تغییر کنند یا از دسترس خارج شوند. برای سیستم‌های مهم از آینه شخصی استفاده کنید.
- OpenWrt: نصب‌کننده این آینه‌ها را خودکار امتحان می‌کند؛ برای آینه شخصی از `install.sh --custom-proxy` استفاده کنید.

## اتصال و پیکربندی

```bash
tailscale up
```

برای Headscale: `tailscale up --login-server https://your-headscale-domain`.

| کار | فرمان |
| --- | --- |
| انتخاب AWG v3 (پیش‌فرض)، v2 یا QUIC | `tailscale awg set` |
| فعال‌سازی QUIC | `tailscale awg set --yes quic` |
| نمایش / ذخیره JSON مربوط به AWG | `tailscale awg get` |
| اعمال JSON ذخیره‌شده | `tailscale awg set '<JSON>'` |
| کپی پروفایل یک گره سازگار آنلاین | `tailscale awg sync` |
| معرفی این گره به‌عنوان سرور QUIC | `tailscale awg server on` |
| بازگشت به WireGuard استاندارد | `tailscale awg reset` |
| حالت فعال / عیب‌یابی | `tailscale awg status` / `tailscale awg doctor` |

- فیلدهای مشترک گره‌های AWG باید یکسان باشند. یک بار پروفایل بسازید، JSON را ذخیره کنید و سپس توزیع یا همگام‌سازی کنید.
- QUIC روی کل گره اعمال می‌شود و همه گره‌های در ارتباط باید آن را فعال کنند. بازگشت خودکار به WireGuard وجود ندارد. فعال‌سازی QUIC پروفایل AWG را پاک می‌کند؛ اگر بعداً لازم دارید، ابتدا JSON را ذخیره کنید.
- تغییر ترابری سرویس محلی را دوباره راه‌اندازی می‌کند و VPN را برای مدت کوتاهی قطع می‌کند. راه دسترسی دیگری به سیستم‌های راه دور نگه دارید.

## Docker

برای معماری‌های amd64، arm64، arm/v7 و 386 از [docker-compose.yml](../docker-compose.yml) با ایمیج `ltlei/tailscale-awg:latest` یا `:v1.106` استفاده کنید. این برچسب‌های رجیستری ممکن است از نسخه‌های منتشرشده در GitHub عقب بمانند.

```bash
curl -fsSLO https://raw.githubusercontent.com/LiuTangLei/tailscale-awg-installer/main/docker-compose.yml
docker compose pull
docker compose up -d
docker compose exec tailscaled tailscale up
```

**وارد کردن آفلاین نسخهٔ v1.106.4-r4.** آرشیو چندسکویی OCI به نام [tailscale-awg_1.106.4-r4_oci.tar](https://github.com/LiuTangLei/tailscale/releases/download/v1.106.4-r4/tailscale-awg_1.106.4-r4_oci.tar) و فایل [SHA256SUMS](https://github.com/LiuTangLei/tailscale/releases/download/v1.106.4-r4/SHA256SUMS) را از GitHub دانلود کنید. هر دو فایل را در یک پوشه روی میزبان لینوکسی با مخزن ایمیج containerd داکر قرار دهید و دستورهای زیر را در همان پوشه اجرا کنید.

```bash
archive=tailscale-awg_1.106.4-r4_oci.tar
grep -F "  $archive" SHA256SUMS | sha256sum -c - &&
  docker image load -i "$archive" &&
  docker image tag sha256:7b471f78023eee79905b5fa2000a9f432402622ab6e7ff319a37abfef6e78b04 ltlei/tailscale-awg:local-v1.106.4-r4
```

برای اجرای آفلاین، ایمیج سرویس `tailscaled` را در فایل Compose روی `ltlei/tailscale-awg:local-v1.106.4-r4` تنظیم کنید. از `docker compose pull` صرف‌نظر کنید و `docker compose up -d --pull never` را اجرا کنید.

برای Headscale، `--login-server https://your-headscale-domain` را اضافه کنید. برای ورود خودکار، `TS_AUTHKEY` را به‌صورت خصوصی بدهید و هرگز commit نکنید.

داخل کانتینر ابتدا تغییر ترابری را آماده کنید و سپس کانتینر را دوباره راه‌اندازی کنید:

```bash
docker compose exec tailscaled tailscale awg set --no-restart --yes quic
docker compose restart tailscaled
```

برای AWG، `--yes quic` را با `'<JSON>'` جایگزین کنید.

- فرمان `containerboot` ایمیج و **کل** پوشه `./tailscale-state` را نگه دارید. وضعیت زنده گره را بین چند daemon به اشتراک نگذارید.
- حالت TUN به `/dev/net/tun` و `NET_ADMIN` نیاز دارد و مسیرها فقط داخل کانتینر اعمال می‌شوند. Exit node و subnet router به forwarding و تأیید در control plane هم نیاز دارند. با `TS_AUTH_ONCE=true`، تغییرات بعدی مسیرها به `tailscale set` صریح نیاز دارند.
- بدون TUN یا دسترسی اضافه، **فقط** از [compose.userspace.yml](../compose.userspace.yml) استفاده کنید (`docker compose -f compose.userspace.yml up -d` و همان `-f` برای فرمان‌های بعدی). برنامه‌ها باید از پروکسی SOCKS5 روی `1055` یا HTTP روی `1056` استفاده کنند.

## عیب‌یابی

`tailscale version`، `tailscale netcheck`، `tailscale awg doctor` و `tailscale ping --tsmp <peer>` را بررسی کنید. موفقیت `tailscale ping` معمولی به‌تنهایی ثابت نمی‌کند که ترافیک برنامه‌ها کار می‌کند. هنگام ثبت [issue](https://github.com/LiuTangLei/tailscale-awg-installer/issues)، نسخه و نتیجه عیب‌یابی هر دو گره را ضمیمه کنید.

[مجوز BSD 3-Clause](../LICENSE) · [Tailscale](https://github.com/tailscale/tailscale) · [AmneziaWG](https://github.com/amnezia-vpn/amneziawg-go)

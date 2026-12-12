<p align="center"><img src="docs/img/beam-wrt-logo.svg" width="60" height="60" alt=""></p>
<h1 align="center">Beam WRT</h1>
<p align="center"><strong>OpenWrt для Xiaomi BE7000 RC06</strong><br>
Linux 7.3.8 &nbsp; · &nbsp; Wi-Fi 7 &nbsp; · &nbsp; IPQ9554</p>
<p align="center">
  <a href="https://github.com/timofey-maykov/be7000-openwrt/releases/tag/v1.6.1"><strong>Скачать 1.6.1 Universal</strong></a> ·
  <a href="docs/release-notes/v1.6.1.md">Что нового</a> ·
  <a href="#какой-файл-скачать">Установка</a> ·
  <a href="#документация">Документация</a>
</p>

<p align="center"><strong>Русский</strong> · <a href="README.en.md">English</a> · <a href="README.zh.md">中文</a></p>

<table>
<tr>
<td width="50%" valign="top">
<a href="docs/themes.md#nimbus"><picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/img/themes/nimbus-dark.webp">
  <img src="docs/img/themes/nimbus.gif" width="576" alt="Встроенная тема с поиском по меню и режимом OLED.">
</picture></a>
<br><strong><a href="docs/themes.md#nimbus">Nimbus</a></strong> · Встроенная тема с поиском по меню и режимом OLED.
</td>
<td width="50%" valign="top">
<a href="docs/themes.md#arrakis"><picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/img/arrakis/overview.jpg">
  <img src="docs/img/themes/arrakis.gif" width="576" alt="Тема из фида с четырьмя панорамами и песчаной бурей.">
</picture></a>
<br><strong><a href="docs/themes.md#arrakis">Arrakis</a></strong> · Тема из фида с четырьмя панорамами и песчаной бурей.
</td>
</tr>
</table>

<p align="center"><a href="docs/themes.md">Сравнить темы и посмотреть, как их установить</a></p>

## Какой файл скачать

Сохраните настройки на компьютер и выберите свою прошивку в таблице.

| Что стоит сейчас | Что делать |
| --- | --- |
| **Beam WRT** | Штатный обновлятор LuCI или [sysupgrade.bin](https://github.com/timofey-maykov/be7000-openwrt/releases/download/v1.6.1/openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin) для обеих разметок<br>[Обновление](docs/instruction/2-update.txt) |
| **Сток Xiaomi** | Распакуйте [be7000-openwrt-v1.6.1.zip](https://github.com/timofey-maykov/be7000-openwrt/releases/download/v1.6.1/be7000-openwrt-v1.6.1.zip) и откройте `instruction.txt`<br>[Первая установка](docs/instruction/1-install.txt) |
| **QWRT и другие** | Проверьте загрузчик и разделы до установки. Скрипт для стока не подходит.<br>[Проверка разметки](docs/qwrt-install.md) |

**Автооткат при пробной загрузке работает только на заводской разметке с двумя слотами.** У поддерживаемой QWRT один слот 80 МиБ и отдельный `overlay` 28 МиБ. Если размеры другие, остановитесь. Загрузчик `0:APPSBL` и `0:APPSBL_1` не трогайте.

<details>
<summary>Почему в релизе два sysupgrade.bin и как проверить файл</summary>

Для ручного обновления используйте файл ниже. Копия с окончанием `-universal-sysupgrade.bin` нужна обновлятору 1.6.0. Оба файла в 1.6.1 одинаковые, достаточно одного.

`openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin`

Сверьте SHA-256 с [sha256sums.txt](https://github.com/timofey-maykov/be7000-openwrt/releases/download/v1.6.1/sha256sums.txt). При ошибке проверки не используйте `-F`.

</details>

## Что умеет прошивка

| Задача | Возможности |
| --- | --- |
| Wi-Fi | 2,4 и 5 ГГц, Wi-Fi 7 на 5 ГГц, одно или два радио, MLO |
| Интернет | PPPoE, WireGuard, AmneziaWG и аппаратная разгрузка NAT через PPE, по умолчанию разгрузка выключена |
| Накопитель | USB extroot для настроек и пакетов, установка Docker на диск |
| Диагностика | Журнал загрузки и [лог после сбоя](docs/crash-reports.md), отправка отчётов по умолчанию выключена |

После `apk update` доступны Zapret, Zapret 2, Zapret Manager, Steer, Hybrid Failover и пакеты для USB-принтеров. У модулей свой подписанный фид под ABI ядра 7.3.8, в нём 185 пакетов, включая AmneziaWG, WireGuard, ath11k, ath12k и PPE. [Индекс модулей](https://timofey-maykov.github.io/be7000-openwrt/feed/targets/qualcommbe/ipq95xx/825a9d3c0166c5993030446b09619906/packages/packages.adb)

## Документация

- **Настройка** · [Возможности](docs/features.md) · [Примеры настройки](docs/cookbook.md) · [Справка из ZIP](docs/instruction/4-features.txt) · [Темы LuCI](docs/themes.md)
- **Установка и восстановление** · [Откат и проблемы](docs/instruction/3-rollback-and-problems.txt) · [QWRT](docs/qwrt-install.md) · [Загрузчик](docs/bootloader.md) · [Бэкап MTD](docs/mtd-backup.md) · [Слоты и extroot](docs/storage.md)
- **Проверка и отладка** · [Замеры](docs/benchmarks.md) · [Логи загрузки](docs/debugging.md) · [Крашлоги](docs/crash-reports.md) · [Сообщить о проблеме](https://github.com/timofey-maykov/be7000-openwrt/issues)
- **Разработка** · [Патчи](docs/patches.md) · [Сборка](docs/building.md) · [История версий](CHANGELOG.md) · [Все релизы](https://github.com/timofey-maykov/be7000-openwrt/releases)
- [Поддержать проект](#поддержать-проект)

<details>
<summary>Что проверено</summary>

На BE7000 с заводской разметкой проверил Beam WRT 1.6.1 в свободном слоте. Оба диапазона Wi-Fi, PPPoE и Hybrid Failover работали, настройки и пакеты с extroot сохранились, роутер сам вернулся в рабочий слот. Однослотовую QWRT проверил локально. Замеры ниже сделаны на предыдущих сборках.

Своя плата RC06, IPQ9554 rev 1.1, стоковая прошивка 1.1.38, 1 ГБ памяти.

- Система загружается за 25 секунд и доходит до LuCI и SSH.
- Гигабитный порт даёт около 940 Мбит/с в обе стороны по iperf3, ошибок CRC и потерь нет.
- Порты на 2.5 Гбит/с. У одного владельца линк 2500 Мбит/с работал, через порт прошло 72 ГБ в одну сторону и 30 в другую без ошибок. На своей плате я проверял только 100 и 1000.
- Wi-Fi 2.4 и 5 ГГц работают как Wi-Fi 6, калибровка из раздела ART подхватывается, правка TLMM6 и TLMM7 для 5 ГГц применена.
- Wi-Fi 7 (EHT80) в режиме точки доступа работает, проверено ноутбуком. macOS показывает PHY Mode 802.11be, канал 36 на 80 МГц, iperf3 945 Мбит/с. Автовыбор канала на 5 ГГц тоже работает.
- Со страной RU прошивка радиомодуля QCN9274 сама запрещает 802.11be (в `iw reg get` появляется NO-EHT), и точка работает как Wi-Fi 6. Это решение прошивки радио, а не драйвера. С 1.4.0 блок Режим 5 ГГц об этом предупреждает, а кнопка рядом ставит код US только для 5 ГГц.
- Режим MLO поднимается за несколько секунд, нижнее радио на 36 канале с шириной 160 МГц, верхнее на 149 с шириной 80 МГц, проверены запуск сети и подключение ноутбука с Wi-Fi 7 по одному звену, работа одного клиента сразу по двум звеньям пока не подтверждена.
- PPPoE на живой линии, sysupgrade с переносом настроек и списка включённых служб, WireGuard и AmneziaWG (модуль и утилита awg собраны под это ядро).

</details>

<details>
<summary>Известные проблемы</summary>

- **Ethernet на части плат до 1.3.0.** Порты поднимали линк, но роутер не принимал ни одного кадра. Причина оказалась в запросе ядра на регулятор l2 через RPM, в 1.3.0 это исправлено, подробности в [patches.md](docs/patches.md#приём-по-ethernet-на-части-плат). Если на вашей плате кабель всё ещё не работает, напишите в [issue #1](https://github.com/timofey-maykov/be7000-openwrt/issues/1) или в тему на 4PDA, заходить можно по Wi-Fi (сеть OpenWrt-BE7000, пароль be7000openwrt).
- В режимах двух радио и MLO каждое радио получает половину антенн, поэтому одно устройство работает медленнее, чем в режиме одного радио. Режим выбирается на странице Сеть, Беспроводная сеть или командой be7000-5g-split mode, подробности в [patches.md](docs/patches.md#два-радио-на-5-ггц).
- Места под /overlay около 20 МБ, для чего-то крупного лучше вынести его на USB командой be7000-extroot.
- Ядро использует мейнлайновый qcom-ppe, а не вендорный NSS. Аппаратная разгрузка NAT на PPE появилась в 1.4.0, проверена и работает, по умолчанию выключена.
- Порт отстаёт от main OpenWrt, при обновлении базы могут понадобиться правки патчей.

</details>

<details>
<summary>Что в образе</summary>

OpenWrt main r20260929-d958caf, ядро 7.3.8, драйверы Wi-Fi из backports 7.2, архитектура aarch64_cortex-a73, пакеты APK. Список установленных пакетов и архив исходников ядра и модулей приложены к релизу.

Из заметного в образе есть модуль qcom-ppe с ускорением PPE, firewall4 и nftables, PPPoE, dnsmasq-full, WireGuard и AmneziaWG, tc и ifb для шейпинга, драйверы ath11k (2.4 ГГц) и ath12k (5 ГГц) с прошивками, полный wpad, LuCI с https, русским и китайским языком, поддержка USB-накопителей, iperf3. Пакета kmod-ath11k-ahb в профиле порта не было, я его добавил, без него встроенный радиомодуль 2.4 ГГц остаётся без драйвера.

Службы, которых нет в обычном OpenWrt, лежат в overlay-files.

- `be7000-bootconfirm` · в конце загрузки подтверждает слот загрузчику и обнуляет счётчики попыток
- `bigoverlay` · при первой загрузке переносит /overlay на раздел настроек стока, см. [storage.md](docs/storage.md)
- `be7000-wifi-defaults` · при чистой установке включает оба радио с сетью OpenWrt-BE7000
- `be7000-feeds` · приводит путь к фиду модулей ядра к хешу ядра из ROM
- `be7000-romsync` · после смены образа сбрасывает копию базы apk из overlay и переустанавливает пакеты пользователя
- `be7000-bootlog` · пишет журнал загрузки во флеш (crash_syslog), см. [debugging.md](docs/debugging.md)
- `79_be7000_stale_modules` · в preinit откладывает модули ядра от прошлого образа, чтобы они не перекрывали модули из ROM
- `be7000-stock-import` · при первой загрузке после установки со стока переносит оттуда Wi-Fi, интернет и адрес роутера
- `be7000-5g-split` · режимы 5 ГГц: одно радио, два радио и MLO, готовит нужный режим до загрузки драйвера
- `be7000-extroot` · перенос /overlay на USB-диск и его сохранение при обновлении
- `be7000-ppe` · переносит выбор разгрузки моста на PPE в параметры модуля до его загрузки
- `be7000-slots` · показывает содержимое слотов и переключает загрузку, страница Система, Слоты
- `be7000-docker` · ставит Docker на диск и настраивает для контейнеров файрвол и DNS, команды setup, firewall, diag
- `be7000-update` · проверяет и ставит новые версии, раз в сутки сообщает о выходе новой
- `be7000-leds` · состояния для светодиодов, триггер Состояние (Beam WRT) на странице Индикаторы, и янтарный светодиод Wi-Fi 2,4 ГГц

</details>

<details>
<summary>Лицензия · Спасибо</summary>

Патчи в `patches/` распространяются на условиях GPL-2.0-only, как ядро Linux. Скрипты и текст можно использовать как угодно. Образы собраны из исходников OpenWrt, порта kravasuper, этих патчей и пакетов из awg-feed, версии и конфиг указаны в config.buildinfo и feeds-pins.txt.

Полный список со ссылками открывается в LuCI на странице Система, Благодарности, и его же видно в приветствии по SSH. Отдельно спасибо zerc00l за удалённый доступ к роутеру. Именно на этой плате нашлась причина мёртвого Ethernet, а на его новой плате с флешкой ESMT по UART нашлась ошибка, из-за которой такие роутеры иногда не загружались. И kravasuper за сам порт, на котором всё стоит. Спасибо всем, кто помогал в issues на GitHub, это BurmecianKnight, KaMaToZzz, zh8416, xiaoqi2020 и tera2null.

</details>

## Поддержать проект

Сборка делается в свободное время. Это отладка на чужих платах, десятки тестовых образов и CI. Если она вам пригодилась, можно поддержать работу. Спасибо!

<a href="https://boosty.to/itnitro"><img alt="Boosty" src="https://img.shields.io/badge/Boosty-itnitro-F15F2C?style=for-the-badge&logo=boosty&logoColor=white"></a>

<details>
<summary>Криптовалюта и WeChat</summary>

<img alt="USDT TON" src="https://img.shields.io/badge/USDT-TON-26A17B?style=for-the-badge&logo=tether&logoColor=white">

`UQBZhwBuZCgQOtrgRGMu4PKiiOcf9dTKxRpapZt1oDn0m3yH`

<img alt="USDT ETH ERC-20" src="https://img.shields.io/badge/USDT%20%2F%20ETH-ERC--20-627EEA?style=for-the-badge&logo=ethereum&logoColor=white">

`0xeb05803030afB64C903C7BfB79d18957efD6bcCd`

<img alt="SOL" src="https://img.shields.io/badge/SOL-Solana-9945FF?style=for-the-badge&logo=solana&logoColor=white">

`GcKxgUeSfKnsPL9iEaYKJArosfYKMtE4W5wVDdHrRVTu`

<img alt="BTC" src="https://img.shields.io/badge/BTC-Bitcoin-F7931A?style=for-the-badge&logo=bitcoin&logoColor=white">

`bc1qcyd3kaa3y2cv2yn90rsa628y3ptz56zs05z2jq`

<img alt="WeChat" src="https://img.shields.io/badge/WeChat-itnitro-07C160?style=for-the-badge&logo=wechat&logoColor=white">

`itnitro`


<img src="docs/img/wechat-itnitro-qr.jpg" alt="WeChat itnitro" width="200">

</details>

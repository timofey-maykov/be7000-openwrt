<p align="center"><img src="docs/img/beam-wrt-logo.svg" width="60" height="60" alt=""></p>
<h1 align="center">Beam WRT</h1>

<p align="center">
  <a name="поддержать-проект"></a><a href="docs/support.md"><strong>💙 Поддержать проект</strong></a><br>
  <a href="https://web.tribute.tg/d/WDb"><img src="docs/img/support/tribute-rub.svg" height="28" alt="Поддержать в рублях через Tribute"></a>
  <a href="https://web.tribute.tg/d/WhK"><img src="docs/img/support/tribute.svg" height="28" alt="Поддержать картой в евро через Tribute"></a>
  <a href="docs/support.md#crypto"><img src="docs/img/support/crypto.svg" height="28" alt="Криптовалюта · USDT, ETH, SOL, BTC"></a>
</p>

<p align="center"><strong>OpenWrt для Xiaomi BE7000 RC06</strong><br>
Linux 7.3.10 &nbsp; · &nbsp; Wi-Fi 7 &nbsp; · &nbsp; IPQ9554</p>

<p align="center">
  <a href="https://beamwrt.cc/"><strong>Сайт Beam WRT</strong></a> ·
  <a href="https://github.com/timofey-maykov/be7000-openwrt/releases"><strong>Скачать прошивку</strong></a> ·
  <a href="#beam-installer">Beam&nbsp;Installer</a> ·
  <a href="docs/release-notes/v1.6.11.md">Что нового</a> ·
  <a href="docs/themes.md">Темы LuCI</a> ·
  <a href="#какой-файл-скачать">Установка</a> ·
  <a href="#документация">Документация</a>
</p>

<p align="center"><strong>Русский</strong> · <a href="README.en.md">English</a> · <a href="README.zh.md">中文</a></p>

## 1.6.11 Slim

В 1.6.11 Slim используем Linux 7.3.10, Wi-Fi backports 7.2, ath12k r12 и PPE r6.

В ядре уже включили XFRM, модули IPsec можно поставить из фида под новый ABI.

**[Зачем нужен Beam Guard](docs/beam-guard.md)**

Поставили программу, перезагрузили роутер, а в панель управления зайти не получается.

Для таких случаев мы и сделали Beam Guard, чтобы роутер мог сам вернуть рабочие программы и настройки, даже если вы не можете зайти в LuCI.

В магазине выберите **Установить с откатом**, после перезагрузки откройте **Система → Beam Guard**.

Обычное сохранение настроек в LuCI точку возврата не создаёт.

**Что поменялось в интерфейсе**

В Arrakis длинное меню теперь занимает несколько строк, на телефоне разделы открываются списком.

В Beam Home можно посмотреть, как прошла установка через Beam Guard.

Имена устройств по MAC видны в LuCI, Beam Home и списках исключений.

[Beam Home](docs/beam-home.md) · [Удалённое управление роутером · SSH / LuCI](docs/remote-management.md)

[Службы → Магазин пакетов Beam WRT](docs/store.md) · [Исправления](docs/fixes.md)

<details><summary>Поиск и сборка пакетов в LuCI</summary>

[![Магазин пакетов Beam WRT](docs/img/store/catalog.png)](docs/store.md)

</details>

> Если у вас 1.6.2 или 1.6.3, обновитесь до 1.6.11.
>
> Обе версии убрали из-за утечки памяти в PPE, отключение BQL проблему не решает.

**BQL включён по умолчанию**, он ограничивает объём данных в очереди Ethernet и может снизить задержку под нагрузкой.

Посмотреть текущее значение можно в LuCI, в разделе **Сеть → Аппаратная разгрузка → Очередь Ethernet (BQL)**.

Там же видно, что изменится после перезагрузки. Пока роутер не перезагрузили, выбор можно отменить.

Настройки аппаратного NAT и моста LAN менять не нужно.

## Темы LuCI

В Slim уже есть Arrakis, а Nimbus можно установить из магазина.

Найдите `luci-theme-nimbus`, после установки откройте **Система → Система → Язык и стиль** и выберите Nimbus.

| [Arrakis](docs/themes.md#arrakis) · По умолчанию | [Nimbus](docs/themes.md#nimbus) · Из магазина |
| :---: | :---: |
| [![Arrakis · Обзор](docs/img/arrakis/overview.jpg)](docs/img/arrakis/overview.jpg) | [![Nimbus · Тёмная тема](docs/img/themes/nimbus-dark.webp)](docs/img/themes/nimbus-dark.webp) |

Снимки сделали в LuCI 1.6.11 Slim на виртуальном BE7000, данные сети взяли для примера.

Нажмите на снимок, чтобы открыть его целиком.

<details>
<summary>Как выглядят темы на телефоне</summary>

<p align="center"><a href="docs/img/arrakis/mobile.jpg"><img src="docs/img/arrakis/mobile.jpg" width="240" alt="Arrakis"></a> <a href="luci-theme-nimbus/screenshots/mobile-dark.png"><img src="luci-theme-nimbus/screenshots/mobile-dark.png" width="240" alt="Nimbus"></a></p>

</details>

### [Beam Home](docs/beam-home.md)

<p align="center"><a href="docs/img/home/ru-dashboard.png"><img src="docs/img/home/ru-dashboard.png" width="240" alt="Beam Home · Обзор"></a> <a href="docs/img/home/ru-updates.png"><img src="docs/img/home/ru-updates.png" width="240" alt="Beam Home · Исправления"></a></p>


## Beam Installer

Для тех, кто хочет перейти с заводской прошивки Xiaomi на Beam WRT, я сделал отдельный установщик под Windows, macOS и Linux.

В теории Beam Installer поддерживает любую версию стоковой прошивки Xiaomi для BE7000 (RC06) с заводской разметкой.

Сам проверял установку с версии 1.1.41.

Если меняли разметку или у вас [QWRT](docs/qwrt-install.md), этот вариант не подходит.

Скачивать прошивку заранее не обязательно, версию можно выбрать прямо в окне установщика.

Если уже скачали образ на компьютер, нужен файл с окончанием `squashfs-factory.ubi`.

Перед установкой сохраните настройки и сверьте SHA-256 образа с `sha256sums.txt`. Файл с компьютера установщик сам с релизом не сверяет.

**Если Beam WRT уже стоит, установщик вам не нужен**, обновляйтесь [через LuCI](docs/instruction/2-update.txt).

<details>
<summary>Как выглядит Beam Installer · пример загрузки образа 1.6.8</summary>

![Ход загрузки образа и журнал в окне Beam Installer](scripts/beam-install/screenshots/gui-progress.png)

</details>

## Какой файл скачать

Откройте [список выпусков](https://github.com/timofey-maykov/be7000-openwrt/releases), выберите **1.6.11 Slim** и скачайте файл для своей разметки.

Сохраните настройки и сделайте отдельную копию данных USB.

| Что стоит сейчас | Что делать |
| --- | --- |
| **Beam WRT** | Штатный обновлятор LuCI или `sysupgrade.bin` для поддерживаемых разметок<br>[Обновление](docs/instruction/2-update.txt) |
| **Сток Xiaomi** | Для первой установки есть [Beam Installer](#beam-installer). Если скачали ZIP, распакуйте его и откройте `instruction.txt`<br>[Первая установка](docs/instruction/1-install.txt) |
| **QWRT и другие** | Проверьте загрузчик и разделы до установки. Скрипт для стока не подходит.<br>[Проверка разметки](docs/qwrt-install.md) |

Один sysupgrade.bin подходит для заводских двух слотов, QWRT 80 + 28 МиБ и тестовой Beam WRT 1.6.5 из #10 на 111 МиБ.

На 111 МиБ проверьте BUILD=qwrt111-local-test и три тома ubi0 в порядке kernel, rootfs, rootfs_data.

На одном слоте автоотката нет. Factory.ubi только для заводской разметки. [Как проверить разметку](docs/qwrt-install.md)

<details>
<summary>Как проверить образ</summary>

С 1.6.8, 1.6.9 и 1.6.10 обновляйтесь файлом ниже, USB с extroot оставьте подключённым.

После загрузки проверьте источник `/overlay` и восстановление пакетов.

`openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin`

Сверьте SHA-256 с `sha256sums.txt`. При ошибке проверки не используйте `-F`.

</details>

## Что умеет прошивка

| Задача | Возможности |
| --- | --- |
| Wi-Fi | 2,4 и 5 ГГц, Wi-Fi 7 на 5 ГГц, одно или два радио, MLO |
| Интернет | PPPoE, WireGuard, AmneziaWG и аппаратная разгрузка NAT через PPE, по умолчанию разгрузка выключена |
| Накопитель | USB extroot для настроек и пакетов, установка Docker на диск |
| Диагностика | Журнал загрузки и [лог после сбоя](docs/crash-reports.md), отправка отчётов по умолчанию выключена |

В подписанном фиде для ядра 7.3.10 собрали 192 пакета.

Перед установкой модулей сверьте полный ABI ядра с этой строкой.

`7.3.10~d1612314de91e93cef8bb13dae47aa1b-r1` · [Магазин](docs/store.md)

## Документация

- **Настройка** · [Возможности](docs/features.md) · [Примеры настройки](docs/cookbook.md) · [Справка из ZIP](docs/instruction/4-features.txt) · [Темы LuCI](docs/themes.md) · [Beam Guard](docs/beam-guard.md)
- **Установка и восстановление** · [Beam Installer](#beam-installer) · [Откат и проблемы](docs/instruction/3-rollback-and-problems.txt) · [QWRT](docs/qwrt-install.md) · [Загрузчик](docs/bootloader.md) · [Бэкап MTD](docs/mtd-backup.md) · [Слоты и extroot](docs/storage.md)
- **Проверка и отладка** · [Замеры](docs/benchmarks.md) · [Логи загрузки](docs/debugging.md) · [Крашлоги](docs/crash-reports.md) · [Сообщить о проблеме](https://github.com/timofey-maykov/be7000-openwrt/issues)
- **Разработка** · [Патчи](docs/patches.md) · [Сборка](docs/building.md) · [История версий](CHANGELOG.md) · [Все релизы](https://github.com/timofey-maykov/be7000-openwrt/releases)

<details>
<summary>Что проверено</summary>

**На физическом Xiaomi BE7000** поставили 1.6.11 Slim в слот 0, настройки и пакеты оставили на USB extroot.

Проверили первый запуск и ещё раз перезагрузили роутер. Оба раза работали интернет, Hybrid Failover и Wi-Fi на обоих диапазонах.

Сохранились все 286 пакетов с прежними версиями и 33 файла настроек.

При повторной загрузке система сама восстановила журнал ext4, откат через Beam Guard не понадобился.

На том же BE7000 отдельно поставили ath12k r12, за две загрузки проверили переходы с 5 на 2,4 ГГц и обратно.

Оба модуля драйвера побайтно совпали с теми, что вошли в релизный образ.

Сам образ со встроенным r12 проверили на роутере командой `sysupgrade -T`, повторно его не прошивали.

[Замеры роуминга](docs/benchmarks.md#ath12k-r12)

**На виртуальных роутерах** проверили обновление с 1.6.8, 1.6.9 и 1.6.10, каждую версию прошли с extroot и без него.

Во всех шести случаях проверили первый запуск и повторную загрузку.

В основной серии прошли 135 этапов, шесть раз прерывали перенос на USB и отдельно обновлялись с 1.6.8 без фиксов.

**Результаты предыдущих выпусков**

Проверил штатное обновление с 1.6.2 до 1.6.4 на BE7000 с заводской разметкой. Сохранились настройки и все 277 пакетов на extroot.

Работают оба диапазона Wi-Fi, PPPoE, Hybrid Failover и AmneziaWG. В [тесте передачи через PPE](docs/benchmarks.md#ppe) утечка не повторилась.

Однослотовую QWRT проверил только локально. Замеры ниже относятся к предыдущим сборкам.

Своя плата RC06, IPQ9554 rev 1.1, стоковая прошивка 1.1.38, 1 ГБ памяти.

- Система загружается за 25 секунд и доходит до LuCI и SSH.
- Гигабитный порт даёт около 940 Мбит/с в обе стороны по iperf3, ошибок CRC и потерь нет.
- Порты на 2.5 Гбит/с. У одного владельца линк 2500 Мбит/с работал, через порт прошло 72 ГБ в одну сторону и 30 в другую без ошибок.

  На своей плате я проверял только 100 и 1000.
- Wi-Fi 2.4 и 5 ГГц работают как Wi-Fi 6, калибровка из раздела ART подхватывается, правка TLMM6 и TLMM7 для 5 ГГц применена.
- Wi-Fi 7 (EHT80) в режиме точки доступа работает, проверено ноутбуком. macOS показывает PHY Mode 802.11be, канал 36 на 80 МГц, iperf3 945 Мбит/с.

  Автовыбор канала на 5 ГГц тоже работает.
- Со страной RU прошивка радиомодуля QCN9274 сама запрещает 802.11be (в `iw reg get` появляется NO-EHT), и точка работает как Wi-Fi 6. Это решение прошивки радио, а не драйвера.

  С 1.4.0 блок Режим 5 ГГц об этом предупреждает, а кнопка рядом ставит код US только для 5 ГГц.
- MLO запускается за несколько секунд, нижнее радио работает на канале 36 с шириной 160 МГц, верхнее на 149 с шириной 80 МГц.

  Проверили запуск сети и подключение ноутбука с Wi-Fi 7 по одному звену. Работу одного клиента сразу по двум звеньям пока не подтвердили.
- PPPoE на живой линии, sysupgrade с переносом настроек и списка включённых служб, WireGuard и AmneziaWG (модуль и утилита awg собраны под это ядро).

</details>

<details>
<summary>Известные проблемы</summary>

- **Ethernet на части плат до 1.3.0.** Порты поднимали линк, но роутер не принимал ни одного кадра.

  Причина оказалась в запросе ядра на регулятор l2 через RPM, в 1.3.0 это исправлено, подробности в [patches.md](docs/patches.md#приём-по-ethernet-на-части-плат).

  Если на вашей плате кабель всё ещё не работает, напишите в [issue #1](https://github.com/timofey-maykov/be7000-openwrt/issues/1) или в тему на 4PDA, заходить можно по Wi-Fi (сеть OpenWrt-BE7000, пароль be7000openwrt).
- В режимах двух радио и MLO каждое радио получает половину антенн, поэтому одно устройство работает медленнее, чем в режиме одного радио.

  Режим выбирается на странице Сеть, Беспроводная сеть или командой be7000-5g-split mode, подробности в [patches.md](docs/patches.md#два-радио-на-5-ггц).
- Места под /overlay около 20 МБ, для чего-то крупного лучше вынести его на USB командой be7000-extroot.
- Ядро использует мейнлайновый qcom-ppe, а не вендорный NSS. Аппаратная разгрузка NAT на PPE появилась в 1.4.0, проверена и работает, по умолчанию выключена.
- Порт отстаёт от main OpenWrt, при обновлении базы могут понадобиться правки патчей.

</details>

<details>
<summary>Что в образе</summary>

OpenWrt main r20260929-d958caf · Linux 7.3.10 · Wi-Fi backports 7.2 · aarch64_cortex-a73 · APK · [Сборка и проверка](scripts/rc5/README.md)

Что ещё есть в образе

- Сеть и VPN. Модуль qcom-ppe с ускорением PPE, firewall4 и nftables, PPPoE, dnsmasq-full, WireGuard и AmneziaWG.
- Wi-Fi. Драйверы ath11k (2.4 ГГц) и ath12k (5 ГГц) с прошивками, полный wpad.
- Управление. LuCI с HTTPS, русским и китайским языком.
- Поддержка USB-накопителей, tc и ifb для шейпинга, iperf3 для замера скорости.

Пакета kmod-ath11k-ahb в профиле порта не было, я его добавил, без него встроенный радиомодуль 2.4 ГГц остаётся без драйвера.

Службы, которых нет в обычном OpenWrt, лежат в overlay-files.

- `be7000-bootconfirm` · в конце загрузки подтверждает слот загрузчику и обнуляет счётчики попыток
- `bigoverlay` · при первой загрузке переносит /overlay на раздел настроек стока, см. [storage.md](docs/storage.md)
- `be7000-wifi-defaults` · при чистой установке включает оба радио с сетью OpenWrt-BE7000
- `be7000-feeds` · приводит путь к фиду модулей ядра к хешу ядра из ROM
- `be7000-romsync` · после обновления сверяет системные файлы с образом и восстанавливает совместимые пакеты. Для загрузки из фида нужен интернет.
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

Патчи в `patches/` распространяются на условиях GPL-2.0-only, как ядро Linux. Скрипты и текст можно использовать как угодно.

Образы собраны из исходников OpenWrt, порта kravasuper, этих патчей и пакетов из awg-feed, версии и конфиг указаны в config.buildinfo и feeds-pins.txt.

Полный список со ссылками открывается в LuCI на странице Система, Благодарности, и его же видно в приветствии по SSH.

Отдельно спасибо zerc00l за удалённый доступ к роутеру.

Именно на этой плате нашлась причина мёртвого Ethernet, а на его новой плате с флешкой ESMT по UART нашлась ошибка, из-за которой такие роутеры иногда не загружались.

И kravasuper за сам порт, на котором всё стоит. Спасибо всем, кто помогал в issues на GitHub, это BurmecianKnight, KaMaToZzz, zh8416, xiaoqi2020 и tera2null.

</details>

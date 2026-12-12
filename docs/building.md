# Сборка

[English](building.en.md) · [中文](building.zh.md)

## Сборка 1.6.1

Релиз 1.6.1 собран локально на Linux 7.3.8 с Wi-Fi backports 7.2. В архиве `beam-wrt-v1.6.1-linux7.3.8-source.tar.zst` есть подготовленные деревья ядра и Wi-Fi, конфигурации, DTS и исходники внешних модулей. Скрипты из `replay/` ссылаются на пути машины, на которой собирался релиз. [Исходники 1.6.1](https://github.com/timofey-maykov/be7000-openwrt/releases/tag/v1.6.1)

Патч [0921](patches.md) уже применён в дереве `linux-7.3.8`. В `replay/` лежат его копия и сценарий `assemble-1.6.1.sh`. Для сборки образа сценарий использует файловую систему 1.6.0, новое ядро в FIT, обновлённый пакет Nimbus и файлы из тега `v1.6.1`. ABI модулей остался таким же, как в 1.6.0.

Для проверки правок Wi-Fi используйте готовое дерево `ath-backports/`. Сценарий `replay/external-replay.sh` обращается к `/out/backports-prepared.tar.gz` и `/out/instrument.py`. Этих двух файлов в архиве нет, поэтому одного архива для запуска сценария с нуля недостаточно.

Модули 1.6.1 публикуются в каталоге своего ABI. При смене ядра или его конфигурации пересобираются и внешние модули, включая AmneziaWG. [Индекс 7.3.8](https://timofey-maykov.github.io/be7000-openwrt/feed/targets/qualcommbe/ipq95xx/825a9d3c0166c5993030446b09619906/packages/packages.adb)

## Сборка на прежнем ядре 6.18

Этот порядок описывает сборку из дерева OpenWrt через `.github/workflows/build.yml`. Для опубликованной 1.6.1 использовался архив исходников выше.

- Запуск по кнопке (Actions, Build, Run workflow) собирает все пакеты из `config.buildinfo`, подписывает индексы ключом из секрета `APK_SIGNING_KEY` и пушит фид в ветку gh-pages.
- Пуш тега вида `v1.2.6` делает то же самое и вдобавок собирает прошивку, кладёт в архив установщик с инструкцией, считает суммы и создаёт Release. Текст релиза берётся из `docs/release-notes/<тег>.md`.
- Через артефакты Actions ничего не проходит, только git и Release. Компилятор кешируется через ccache между прогонами.
- Модули ядра публикуются в каталог с хешем конфига ядра, `feed/targets/qualcommbe/ipq95xx/<хеш>/packages/`. Образ при сборке вписывает свой хеш в `customfeeds.list`, поэтому старые образы продолжают находить подходящие модули, когда конфиг ядра меняется.

Если хочется собрать самому, порядок такой, он же в `.github/workflows/build.yml`. Дерево openwrt/openwrt на коммите из patches/port/BASE, поверх него `git am patches/port/*.patch`, это порт kravasuper. Фиды на коммитах из feeds-pins.txt. Патчи ядра из patches в target/linux/qualcommbe/patches-6.18, патчи ath12k из patches/mac80211-ath12k в package/kernel/mac80211/patches/ath12k, патчи mac80211 из patches/mac80211-subsys в package/kernel/mac80211/patches/subsys, правки дерева из patches/tree через patch -p1, описание в [patches.md](patches.md). Файл version в корне дерева с содержимым r20260929-d958caf, без него apk не соберёт base-files. overlay-files в files, awg-feed и luci-theme-nimbus рядом. Конфиг из config.buildinfo, потом make defconfig и make world. Собирать лучше в Docker на debian, исходники держать в томе Docker, а не на диске macOS, там регистронезависимая файловая система теряет файлы ядра. Если меняли конфиг ядра, пересоберите и внешние модули (mac80211, amneziawg), иначе они останутся собранными под старое ядро.

```
grep -E "^(kmod-ath11k-ahb|kmod-ath12k|kmod-qcom-ppe|wpad-mbedtls|luci-ssl) " *.manifest
```

Образы можно разобрать скриптом scripts/ubi_extract.py (том 1 это squashfs).

Отладочные сборки по тегу `debug-*` выходят пре-релизом, фид не публикуют и собирают только образ, без пакетов-модулей для фида, поэтому занимают около получаса.

Второй workflow, `.github/workflows/hybrid-failover-feed.yml`, держит отдельный фид hybrid-failover. Раз в три часа он смотрит последний релиз openwrt-hybrid-failover, и если он новее того, что лежит в фиде, собирает пакеты под aarch64_cortex-a73 скриптом упаковки самого проекта. Индекс подписывается тем же ключом и кладётся в `feed/hybrid-failover/aarch64_cortex-a73/`. Запустить его можно и вручную, кнопкой в Actions. Работает он из ветки main, так GitHub требует для запусков по расписанию.

Переводы LuCI лежат в `i18n`, английский `be7000.en.po` и китайский `be7000.zh-cn.po`, собранные `.lmo` лежат рядом с остальными файлами прошивки. Скрипт `scripts/i18n-check.sh` проверяет, что у каждой строки наших страниц есть перевод на оба языка.

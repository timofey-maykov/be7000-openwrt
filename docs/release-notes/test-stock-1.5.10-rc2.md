Предварительная Beam WRT 1.5.10-rc2 для Xiaomi BE7000 с заводским U-Boot и двумя разделами прошивки по 40 МиБ. Для однослотовой QWRT эта сборка не подходит. Штатный обновлятор пропускает предварительные выпуски.

- На заводской 1.5.9 перед обновлением выполните `apk update && apk add be7000-backup-space`. Обновление запускает установленная версия. В rc2 проверка уже встроена. Если бэкап слишком большой, LuCI и SSH покажут крупнейшие файлы и остановят прошивку. Свободное место на USB в расчёт не входит.
- Для обновления с Beam WRT сохрани резервную копию настроек. В LuCI открой Система → Резервное копирование и прошивка, вручную загрузи `openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-stock-sysupgrade.bin` и оставь сохранение настроек включённым. Если проверка совместимости выдаст ошибку, остановись. Для первой установки со стока скачай ZIP с инструкциями.
- Исправлены освобождение DMA при ошибке передачи на 5 ГГц, проверка кодов ошибок RX и порядок учёта передачи на 2,4 ГГц. Включены правки RXDMA, mac80211 airtime и два бэкпорта AmneziaWG. В LuCI появилась тема Maofan.
- Если повторится перезагрузка из #21 или #23, пришли время события и вывод `cat /etc/be7000-txdiag/timeouts.old /etc/be7000-txdiag/timeouts.log 2>/dev/null`. В строке TXFLUSH видны число ожидающих пакетов, вызовы обработчика, ответы чипа и позиции колец. Мгновенный сброс может прервать запись.
- Образ собран локально на заводском ядре из официальной Beam WRT 1.5.9. Разметка и штатное подтверждение загрузки сохранены. Эта версия на физическом роутере пока не проверена.

---

Beam WRT 1.5.10-rc2 for the Xiaomi BE7000 factory U-Boot layout with two 40 MiB firmware slots. Do not install on single-slot QWRT. The updater skips prereleases.

- On factory-layout 1.5.9 run `apk update && apk add be7000-backup-space` before upgrading. RC2 includes the check for subsequent upgrades. If the backup exceeds the internal restore budget, LuCI and SSH report the largest files and stop before flashing, including with extroot.
- Back up your settings. In LuCI, open System → Backup / Flash Firmware and upload `openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-stock-sysupgrade.bin` manually with settings preservation enabled. Stop if image validation fails. For a first installation from Xiaomi firmware, download the ZIP and follow the included instructions.
- Includes 5 GHz TX DMA cleanup and RX bounds checks, 2.4 GHz TX accounting, RXDMA and mac80211 airtime fixes, two AmneziaWG backports and the optional Maofan theme.
- For #21 or #23, please report the time of a reboot and the output of `cat /etc/be7000-txdiag/timeouts.old /etc/be7000-txdiag/timeouts.log 2>/dev/null`. The log contains pending packets, handler calls, completions and ring positions. A sudden reset can interrupt the final write.
- Built locally using the factory-layout kernel from Beam WRT 1.5.9. The factory boot confirmation path is retained. This RC has not been tested on physical hardware.

---

Beam WRT 1.5.10-rc2 仅适用于保留原厂 U-Boot、两个 40 MiB 固件分区的小米 BE7000。请勿在单槽 QWRT 上安装。自动更新会跳过预发布版本。

- 原厂分区的 1.5.9 用户请先运行 `apk update && apk add be7000-backup-space`。RC2 已集成检查。内部空间不足时，LuCI 和 SSH 会列出备份中最大的文件并停止升级，使用 extroot 时也会检查。
- 先备份配置。在 LuCI 的系统 → 备份与刷写固件中手动上传 `openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-stock-sysupgrade.bin`，保留配置。校验失败时请停止操作。从小米原厂固件首次安装请下载 ZIP 并阅读包内说明。
- 修复 5 GHz TX DMA 清理、RX 错误码边界及 2.4 GHz TX 计数，包含 RXDMA、mac80211 airtime 和两项 AmneziaWG 修复，可选 Maofan 主题。
- 若 #21 或 #23 的重启再次发生，请提供时间及 `cat /etc/be7000-txdiag/timeouts.old /etc/be7000-txdiag/timeouts.log 2>/dev/null` 的输出。突然重启可能丢失最后一条记录。
- 本地使用 Beam WRT 1.5.9 的原厂分区版内核构建，保留启动确认逻辑。本 RC 尚未在实机验证。

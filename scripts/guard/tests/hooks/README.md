# Испытание сценариев установки в QEMU

Соберите [семь версий guardprobe и guardcompanion](../../../guard-apk/fixtures/README.md).
Поместите их, открытый guardprobe.pem и лабораторный образ guard.bin в отдельный
каталог. Подключите его как /input только для чтения в контейнер Linux ARM64 без сети,
репозиторий как /repo только для чтения и пустой каталог как /lab для записи.
Нужны GNU tar, unsquashfs, openssl и mkfs.ext4.

В контейнере выполните `bash /repo/scripts/guard/tests/hooks/prepare`. На хосте
перейдите в каталог, который был подключён как /lab, и выполните
`BEAM_TEST_KERNEL=/path/to/Image.lab bash all`. Нужно ядро virt ARM64 с overlayfs,
ext4, virtio-blk, пространствами имён PID, IPC и сети, seccomp и seccomp_filter.

Ожидаются 32 загрузки с профилями single, single-ext, dual и dual-ext. После отказа r3, r4, r6
и r7 проверяются контрольные суммы базы APK, world, конфига и файла r2, карантин
и отсутствие временного монтирования. Ошибка r3 должна отменить также установку guardcompanion в той же транзакции. r5 отклоняется до постановки в очередь.
Тестовый ключ добавляется только в одноразовый диск виртуальной машины.

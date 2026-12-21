# beam-install

Кроссплатформенный установщик прошивки Beam WRT на Xiaomi BE7000 (сток 1.1.41).
Один исполняемый файл, без Node.js и установки рантайма.
Нужен только системный OpenSSH-клиент (`ssh`, `ssh-keygen`: есть в macOS/Linux/Windows 10+).

## Запуск

- Windows: `beam-install-windows-amd64.exe`
- macOS: `./beam-install-darwin-arm64` (Apple Silicon) или `./beam-install-darwin-amd64`
- Linux: `./beam-install-linux-amd64` или `./beam-install-linux-arm64`

Откроется страница в браузере: адрес роутера, пароль веб-админки, выбор версии из релизов
(скачивание с проверкой sha256) или свой `.ubi`, кнопка установки, прогресс и журнал.

CLI: `beam-install --cli --web-password '<пароль>' --release v1.6.8` (или `--image <ubi>`).

Бинарники не подписаны: macOS может ругаться Gatekeeper (ПКМ -> Открыть), Windows SmartScreen
(«Подробнее» -> «Выполнить всё равно»).

Исходники в репозиторий не входят: отдельный проект вне дерева прошивки.

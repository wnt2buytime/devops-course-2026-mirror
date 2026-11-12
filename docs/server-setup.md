# Конфигурация виртуальной машины devops-vm

## 1. Параметры машины

VirtualBox на Mac с ARM64. Гостевая система — Ubuntu Server 24.04.5 LTS (ARM64), 2 vCPU, 2048 МиБ ОЗУ, виртуальный диск 25 ГиБ. Для исходного доступа установлен пакет `openssh-server`.

## 2. Сетевые интерфейсы

| Адаптер | Интерфейс | IPv4 | Назначение |
| --- | --- | --- | --- |
| 1 — NAT | `enp0s8` | `10.0.2.15/24` | Выход в интернет и проброс SSH с Mac |
| 2 — Host-only, `HostNetwork` | `enp0s9` | `192.168.56.2/24` | Прямой доступ к ВМ с Mac (`192.168.56.1`) |

Оба гостевых адреса получены по DHCP. После отката или смены сети проверьте их командой `ip -brief address`. На Mac в `/etc/hosts` добавлена строка `192.168.56.2 devops.local`. В Ubuntu строка для полного имени в `/etc/hosts` имеет вид `127.0.1.1 devops-vm.devops.local devops-vm`. Команда `hostname -f` возвращает `devops-vm.devops.local`.

На этой ВМ запросы DNS по UDP истекали по тайм-ауту. Для системного резолвера использован `/etc/resolv.conf` с `nameserver 1.1.1.1`, `nameserver 8.8.8.8` и `options use-vc timeout:2 attempts:2`. Исходная символическая ссылка сохранена как `/etc/resolv.conf.kr2-original`. Проверка: `getent ahostsv4 ports.ubuntu.com`.

## 3. Правило проброса портов

Адаптер 1, правило `ssh`, TCP: `127.0.0.1:2222` на Mac → порт `2222` гостевой системы. В снимках `01-clean-install` и `02-keys-configured` гостевой порт — `22`. При повторной настройке поменяйте его на `2222` после переключения службы SSH.

## 4. Учётные записи

- `student` — учётная запись установки, входит в `sudo`. Используется для начального входа и доступа к консоли VirtualBox.
- `devops` — рабочая учётная запись, входит в `sudo` и `users`. Для SSH используется ключ Ed25519 `~/.ssh/devops_vm` на Mac. В Ubuntu открытый ключ находится в `~devops/.ssh/authorized_keys`. Права каталога и файла — `700` и `600` соответственно.

После отката к `01-clean-install` подключитесь с Mac командой `ssh -p 2222 student@127.0.0.1`. В Ubuntu выполните `sudo adduser devops` и `sudo usermod -aG sudo devops`. С Mac доставьте существующий открытый ключ командой `ssh-copy-id -i ~/.ssh/devops_vm.pub -p 2222 devops@127.0.0.1` и проверьте вход по ключу. Если ключа ещё нет, создайте его на Mac командой `ssh-keygen -t ed25519 -C devops-vm-key -f ~/.ssh/devops_vm`.

В `~/.ssh/config` на Mac используется этот блок:

```sshconfig
Host devops
    HostName 127.0.0.1
    Port 2222
    User devops
    IdentityFile ~/.ssh/devops_vm
    IdentitiesOnly yes
```

## 5. Служба SSH

Сохраните исходный `/etc/ssh/sshd_config` как `/etc/ssh/sshd_config.backup` и создайте `/etc/ssh/sshd_config.d/99-hardening.conf`:

```text
Port 2222
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
PermitEmptyPasswords no
MaxAuthTries 3
LoginGraceTime 30
AllowUsers devops
X11Forwarding no
ClientAliveInterval 300
ClientAliveCountMax 2
```

Сохраните действующую SSH-сессию и проверьте конфигурацию командами `sudo sshd -t` и `sudo sshd -T`. В выводе должны быть `port 2222`, `passwordauthentication no` и `kbdinteractiveauthentication no`. Затем выполните `sudo systemctl disable --now ssh.socket`, `sudo systemctl enable --now ssh.service` и `sudo systemctl restart ssh.service`. Проверьте порт командой `sudo ss -tlnp | grep sshd`, обновите проброс VirtualBox и проверьте `ssh devops` из второго окна. Также проверьте отказ для `root` и для `devops` с `-o PubkeyAuthentication=no`.

## 6. Правила межсетевого экрана

UFW активен. Входящий трафик по умолчанию запрещён, исходящий разрешён, маршрутизация отключена. Для IPv4 и IPv6 настроены `LIMIT IN` на `2222/tcp` и `ALLOW IN` на `80/tcp` и `443/tcp`. Журналирование — `medium`.

Для восстановления выполните в Ubuntu:

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw limit 2222/tcp comment 'SSH rate-limited'
sudo ufw allow 80/tcp comment 'HTTP'
sudo ufw allow 443/tcp comment 'HTTPS'
sudo ufw enable
sudo ufw logging medium
sudo ufw status verbose
```

Сохраняя открытую сессию, проверьте новый вход командой `ssh devops` с Mac. Для проверки UFW на закрытом порту из Терминала Mac используйте `curl --connect-timeout 3 http://192.168.56.2:8080/`, а в Ubuntu ищите `UFW BLOCK` и `DPT=8080` через `sudo journalctl -k -b --no-pager`. В выполненной работе блокировка зафиксирована при тесте через временный NAT-проброс с `127.0.0.1:18080` на гостевой порт `8080`. Проброс удалён после проверки.

## 7. Снимки состояния

| Снимок | Момент создания, 12.11.2026 (МСК) |
| --- | --- |
| `01-clean-install` | 15:56, после установки системы и проверки сети |
| `02-keys-configured` | 16:09, после настройки пользователя `devops` и SSH-ключа |
| `03-ssh-hardened` | 16:18, после переключения SSH на порт `2222` и проверок доступа |

UFW и локальные имена настроены после `03-ssh-hardened`. Файл `/etc/hosts` на Mac хранится на хосте и сохраняется при откате гостевой системы.

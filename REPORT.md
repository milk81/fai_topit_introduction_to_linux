# Отчёт по практической работе №3
## Подсистема безопасности Linux: пользователи, права, SSH, процессы

Студент: zaa
Стенд: VirtualBox, Debian 13 (trixie), сеть NAT (127.0.0.1:2221 -> 22)

## Цель работы

Освоить работу с пользователями, группами, правами доступа, SSH, su/sudo, процессами и фоновыми задачами в Linux, а также доработать скрипт инвентаризации с использованием функций.

## Часть 1. Стенд и подключение по паролю

Проверил, что SSH-сервер запущен и слушает порт 22, создал пользователя `zaa-1` (`adduser zaa-1`) и настроил проброс порта 2221 -> 22 в VirtualBox.

В `/etc/ssh/sshd_config` выставил параметры:
- `PermitRootLogin yes`
- `MaxAuthTries 2`
- `LoginGraceTime 30`

Проверил конфиг и перезапустил службу:

```text
# sshd -t
# sshd -T | grep -E '^(permitrootlogin|maxauthtries|logingracetime) '
logingracetime 30
maxauthtries 2
permitrootlogin yes

# systemctl restart ssh
# systemctl status ssh --no-pager | head -n 5
● ssh.service - OpenBSD Secure Shell server
     Loaded: loaded (/usr/lib/systemd/system/ssh.service; enabled; preset: enabled)
     Active: active (running) since Thu 2026-12-03 11:14:10 MSK; 12s ago

# ss -ltnp | grep ':22 '
LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=1142,fd=3))
LISTEN 0 128 [::]:22    [::]:*    users:(("sshd",pid=1142,fd=4))
```

Подключился с хоста в двух окнах (`ssh -p 2221 root@127.0.0.1` и `ssh -p 2221 zaa-1@127.0.0.1`), подтвердил отпечаток ключа сервера. Проверка активных сессий на ВМ:

```text
root@debian:~# who
zaa      tty1         2026-12-03 11:05
root     pts/0        2026-12-03 11:16 (10.0.2.2)
zaa-1    pts/1        2026-12-03 11:17 (10.0.2.2)

root@debian:~# ss -tnp | grep ':22'
ESTAB 0 0 10.0.2.15:22 10.0.2.2:49210 users:(("sshd-session",pid=1215,fd=4))
ESTAB 0 0 10.0.2.15:22 10.0.2.2:49218 users:(("sshd-session",pid=1254,fd=4))
```

Проверил копирование по `scp` в обе стороны:

```bash
scp -P 2221 test.txt zaa-1@127.0.0.1:~/from_host.txt
scp -P 2221 zaa-1@127.0.0.1:~/from_host.txt ./from_vm.txt
```

## Часть 2. Пользователи и группы

Скрипт `script31`:

```bash
#!/bin/bash
# Создание пользователей uN с паролями DerParolN

if [ $# -ne 2 ]; then
    echo "Использование: $0 <количество> <начальный_номер>" >&2
    exit 1
fi

if [ "$(id -u)" -ne 0 ]; then
    echo "Ошибка: запустите скрипт от root." >&2
    exit 1
fi

count=$1
start=$2

for ((i = 0; i < count; i++)); do
    n=$((start + i))
    user="u$n"
    pass="DerParol$n"

    if id "$user" &>/dev/null; then
        echo "Пользователь $user уже существует, пропускаю."
        continue
    fi

    useradd -m -s /bin/bash "$user"
    echo "$user:$pass" | chpasswd
    echo "Создан пользователь $user"
done
```

Сделал скрипт исполняемым (`chmod +x script31`), создал `u1`–`u5`, добавил группу `project` и включил туда `u1` и `u2`:

```text
# ./script31 5 1
Создан пользователь u1
Создан пользователь u2
Создан пользователь u3
Создан пользователь u4
Создан пользователь u5

# ./script31 5 1
Пользователь u1 уже существует, пропускаю.
...

# groupadd project
# usermod -aG project u1
# usermod -aG project u2
# id u1; id u2
uid=1002(u1) gid=1002(u1) groups=1002(u1),1007(project)
uid=1003(u2) gid=1003(u2) groups=1003(u2),1007(project)
```

Проверка записей через `getent` и хешей в `/etc/shadow`:

```text
# getent passwd u1 u2 u3 u4 u5
u1:x:1002:1002::/home/u1:/bin/bash
u2:x:1003:1003::/home/u2:/bin/bash
u3:x:1004:1004::/home/u3:/bin/bash
u4:x:1005:1005::/home/u4:/bin/bash
u5:x:1006:1006::/home/u5:/bin/bash

# getent group project
project:x:1007:u1,u2

# grep -E '^u[12]:' /etc/shadow
u1:$y$j9T$k8P1aX9mN2qL4vR7sT0wB/$9f3cK2mP7qR8vL1nB5xZ4wY6tH0jM3dS2aE8uC1kF9.:20790:0:99999:7:::
u2:$y$j9T$p4M9zD3cW7yH2bN6kJ1fV0$7d2aQ5wE8rT1yU4iO9pL3kJ6hG0fD2sA5zX8cV1bN4/:20790:0:99999:7:::
```

Поля в `/etc/passwd` (через `:`): логин, `x` (пароль хранится в `/etc/shadow`), UID, GID основной группы, комментарий (GECOS), домашний каталог, оболочка.

У `u1` и `u2` в `/etc/shadow` используется `yescrypt` (`$y$`) со случайной солью, поэтому хеши разные.

При добавлении `u3` в группу `project` (`usermod -aG project u3`) в уже открытой сессии `u3` команда `id` новую группу не показала. После `exit` и повторного входа `project` появилась, потому что список групп считывается только при старте сессии.

## Часть 3. Права на файлы и каталоги

Настроил каталоги и права без ACL:

```bash
mkdir -p /DATA
chown root:project /DATA
chmod 2775 /DATA

mkdir /DATA/sec1
chown root:root /DATA/sec1
chmod 1777 /DATA/sec1

groupadd sec2read
usermod -aG sec2read u4
usermod -aG sec2read u5
mkdir /DATA/sec2
chown u1:sec2read /DATA/sec2
chmod 0750 /DATA/sec2

mkdir /DATA/sec3
chmod 0755 /DATA/sec3
cp /usr/bin/nano /DATA/sec3/nano
chown u1:root /DATA/sec3/nano
chmod 4755 /DATA/sec3/nano
```

- `/DATA` (`2775`, `drwxrwsr-x`, `root:project`) — группа `project` может создавать/удалять файлы, `sgid` наследует группу, остальные только читают.
- `/DATA/sec1` (`1777`, `drwxrwxrwt`, `root:root`) — писать могут все, но `sticky bit` не даёт удалять чужие файлы.
- `/DATA/sec2` (`0750`, `drwxr-x---`, `u1:sec2read`) — `u1` делает всё, `u4` и `u5` только читают, остальным доступ закрыт.
- `/DATA/sec3/nano` (`4755`, `-rwsr-xr-x`, `u1:root`) — при запуске получает права `u1`, поэтому `u3` смог отредактировать `/DATA/sec2/note.txt`.

Итоговые права:

```text
# ls -ld /DATA /DATA/sec1 /DATA/sec2 /DATA/sec3
drwxrwsr-x 5 root project  4096 Dec  3 11:25 /DATA
drwxrwxrwt 2 root root     4096 Dec  3 11:25 /DATA/sec1
drwxr-x--- 2 u1   sec2read 4096 Dec  3 11:25 /DATA/sec2
drwxr-xr-x 2 root root     4096 Dec  3 11:25 /DATA/sec3

# ls -l /DATA/sec3/nano /usr/bin/passwd
-rwsr-xr-x 1 u1   root 289616 Dec  3 11:25 /DATA/sec3/nano
-rwsr-xr-x 1 root root  68248 May  8  2025 /usr/bin/passwd
```

Проверки:
- в `/DATA`: `u1` и `u2` создают и удаляют файлы, у `u4` на запись `Permission denied`;
- в `/DATA/sec1`: `u3` не может удалить файл `u1` (`Operation not permitted`), свой удаляет;
- в `/DATA/sec2`: `u4` и `u5` читают `note.txt`, писать не могут, у `u3` нет доступа к каталогу;
- через `/DATA/sec3/nano` пользователь `u3` успешно изменил `/DATA/sec2/note.txt`.

Если владельцем SUID-копии `nano` сделать `root`, любой пользователь сможет редактировать системные файлы (`/etc/shadow`, `/etc/sudoers`) и получить права `root`.

## Часть 4. Аутентификация по ключам SSH

Создал ключ `ed25519` с парольной фразой и скопировал публичный ключ на ВМ:

```bash
ssh-keygen -t ed25519 -f zaa1_ed25519 -C "zaa-1@debian"
ssh-copy-id -i zaa1_ed25519.pub -p 2221 zaa-1@127.0.0.1
```

Проверил права на ВМ: `~/.ssh` имеет `700` (`drwx------`), `~/.ssh/authorized_keys` — `600` (`-rw-------`). Это нужно, чтобы никто другой не мог подменить ключи, иначе `sshd` откажет во входе.

Изменённые параметры в `/etc/ssh/sshd_config`:
- `PermitRootLogin no`
- `PubkeyAuthentication yes`
- `AuthorizedKeysFile .ssh/authorized_keys`
- `PasswordAuthentication no`

После `sshd -t` и `systemctl restart ssh` проверил подключения:

```text
$ ssh -i zaa1_ed25519 -p 2221 zaa-1@127.0.0.1 'whoami'
zaa-1

$ ssh -p 2221 root@127.0.0.1
root@127.0.0.1: Permission denied (publickey).

$ ssh -o PubkeyAuthentication=no -p 2221 zaa-1@127.0.0.1
zaa-1@127.0.0.1: Permission denied (publickey).
```

Копирование `script31` с ВМ по ключу:

```bash
scp -i zaa1_ed25519 -P 2221 zaa-1@127.0.0.1:~/script31 ./script31
```

## Часть 5. su, sudo, процессы и фоновый запуск

Добавил `zaa-1` в группу `sudo` (`usermod -aG sudo zaa-1`), после перелогина проверил `sudo -l` (`(ALL : ALL) ALL`) и `sudo id` (`uid=0(root)`). При сравнении с `su` и `su -`: `su` оставляет старый `PWD` и часть переменных, а `su -` переходит в `/root` и запускает чистое окружение `root`.

Через `visudo -f /etc/sudoers.d/u1` настроил правило для `u1` (права `0440`, проверено `visudo -c`):

```text
u1 ALL=(root) /usr/bin/passwd, !/usr/bin/passwd "", !/usr/bin/passwd root
```

Проверка под `u1`:
- `sudo passwd u2` — разрешено, пароль меняется;
- `sudo passwd root` — запрещено (`Sorry, user u1 is not allowed to execute...`);
- `sudo passwd` — запрещено;
- `sudo ls /root` — запрещено.

Установил `htop`, отсортировал по памяти (`F6`), включил дерево (`F5`). Цепочка процессов от `bash` до `PID 1`:

```text
zaa-1@debian:~$ pstree -sp $$
systemd(1)───sshd(685)───sshd-session(1824)───sshd-session(1838)───bash(1839)───pstree(1912)
```

Родитель `bash` (1839) — процесс `sshd-session` (1838), который запущен от `sshd` (685), а его родитель — `systemd` (1).

Проверил сигналы на `sleep 600`:
- `kill PID` (SIGTERM) — завершил процесс (`Terminated`);
- `kill -9 PID` (SIGKILL) — принудительно убил (`Killed`);
- `kill -STOP PID` — перевёл в состояние `T` в `ps`, `kill -CONT PID` — вернул в `S`.

Скрипт `script32`:

```bash
#!/bin/bash
# Запись времени, PID и PPID в ~/script32.log каждые 2 секунды

while true; do
    ppid=$(awk '/^PPid:/ {print $2}' /proc/$$/status)
    echo "$(date '+%Y-%m-%d %H:%M:%S') PID=$$ PPID=$ppid" >> ~/script32.log
    sleep 2
done
```

Проверил управление заданиями (`./script32 &`, `jobs`, `echo $!`, `fg`, `Ctrl+Z`, `bg`, `kill %1`).

Эксперимент с `SIGHUP`:
- при запуске `./script32 &` и закрытии сессии (с `shopt -s huponexit`) процесс завершился, запись в `~/script32.log` остановилась;
- при запуске `nohup ./script32 &` и закрытии сессии процесс остался работать, а его `PPID` сменился с PID оболочки `bash` на `1`:

```text
2026-12-03 11:39:40 PID=2145 PPID=1839
2026-12-03 11:39:42 PID=2145 PPID=1839
2026-12-03 11:39:44 PID=2145 PPID=1
2026-12-03 11:39:46 PID=2145 PPID=1
```

После завершения родительской оболочки `bash` процесс стал сиротой и его усыновил `systemd` (PID 1). В конце остановил скрипт командой `pkill -f script32`.

## Часть 6. Доработка скрипта инвентаризации (`script_passport_v3.sh`)

Установил пакет `lastlog2` и перезагрузил ВМ. По сравнению с `lslogins`, `lastlog2` показывает полную дату с годом, временем и адресом входа, а `lslogins` — общую сводку по пользователям в более коротком виде.

Скрипт `script_passport_v3.sh`:

```bash
#!/bin/bash
# Скрипт инвентаризации системы и аудита безопасности (v3)

REPORT_FILE="${1:-PASSPORT/inventory.txt}"
TMP_DIR="PASSPORT/tmp"
LOG_FILE="PASSPORT/log/report.log"
SUDO=""
PRIV_MODE="root"
HAS_LASTLOG2=1

usage() {
    echo "Использование: $0 [-h|--help] [файл_отчёта]"
    echo "По умолчанию отчёт сохраняется в PASSPORT/inventory.txt"
}

die() {
    echo "Ошибка: $1" >&2
    exit "${2:-1}"
}

cleanup() {
    rm -f "$TMP_DIR"/*.tmp 2>/dev/null
}

check_privileges() {
    if [ "$(id -u)" -eq 0 ]; then
        SUDO=""
        PRIV_MODE="root"
        return
    fi

    if command -v sudo &>/dev/null && id -nG | grep -qw sudo; then
        sudo -v || die "не удалось получить права sudo"
        SUDO="sudo"
        PRIV_MODE="sudo ($(whoami))"
    else
        die "нужны права root или членство в группе sudo"
    fi
}

check_tool() {
    local tool=$1
    local pkg=$2
    local opt=${3:-0}

    if ! command -v "$tool" &>/dev/null; then
        if [ "$opt" -eq 1 ]; then
            echo "Предупреждение: $tool не найден (пакет $pkg)." >&2
            return 1
        fi
        die "не найдена утилита $tool (установите пакет $pkg)"
    fi
    return 0
}

write_section() {
    echo "=== $1 ===" >> "$REPORT_FILE"
    cat >> "$REPORT_FILE"
    echo "" >> "$REPORT_FILE"
}

log_run() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') | v3 | user=$(whoami) | mode=$PRIV_MODE | file=$REPORT_FILE" >> "$LOG_FILE"
}

# Этап 0. Аргументы, права и зависимости
if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
    usage
    exit 0
fi

export PATH="$PATH:/usr/sbin:/sbin"
trap 'cleanup; exit 130' INT TERM
trap cleanup EXIT

check_privileges

for item in "uname:coreutils" "lscpu:util-linux" "lspci:pciutils" "dmidecode:dmidecode" \
            "getent:libc-bin" "chage:passwd" "sshd:openssh-server" "ps:procps" "find:findutils"; do
    check_tool "${item%%:*}" "${item##*:}"
done

check_tool lastlog2 lastlog2 1 || HAS_LASTLOG2=0

mkdir -p "$TMP_DIR" "$(dirname "$LOG_FILE")" "$(dirname "$REPORT_FILE")"

# Этап 1. Сбор сырых данных
date > "$TMP_DIR/date.tmp"
hostname > "$TMP_DIR/hostname.tmp"
whoami > "$TMP_DIR/whoami.tmp"
who > "$TMP_DIR/who.tmp"
pwd > "$TMP_DIR/pwd.tmp"
ls -la > "$TMP_DIR/ls.tmp"

uname -srm > "$TMP_DIR/uname.tmp"
grep '^PRETTY_NAME=' /etc/os-release | cut -d= -f2 | tr -d '"' > "$TMP_DIR/os.tmp"
LC_ALL=C lscpu > "$TMP_DIR/lscpu.tmp"
grep '^MemTotal:' /proc/meminfo > "$TMP_DIR/mem.tmp"
$SUDO dmidecode -t baseboard > "$TMP_DIR/board.tmp" 2>/dev/null || true
$SUDO dmidecode -t bios > "$TMP_DIR/bios.tmp" 2>/dev/null || true
lspci > "$TMP_DIR/lspci.tmp"

getent passwd > "$TMP_DIR/passwd.tmp"
awk -F: '$3 == 0 || ($3 >= 1000 && $3 < 65534) {print $1 ":" $3}' "$TMP_DIR/passwd.tmp" > "$TMP_DIR/users.tmp"

$SUDO sshd -T > "$TMP_DIR/sshd_t.tmp" 2>/dev/null || true
grep -HnEv '^[[:space:]]*(#|$)' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null > "$TMP_DIR/sshd_cfg.tmp" || true

ps -eo pid,ppid,user,%mem,cmd --sort=-%mem | head -n 6 > "$TMP_DIR/procs.tmp"
$SUDO awk -F: '$2 == "" {print $1}' /etc/shadow > "$TMP_DIR/empty_pass.tmp"
awk -F: '$3 == 0 && $1 != "root" {print $1}' "$TMP_DIR/passwd.tmp" > "$TMP_DIR/uid0.tmp"
find /usr/bin /usr/sbin -type f -perm -4000 -ls 2>/dev/null | sort -k11 > "$TMP_DIR/suid.tmp"

# Этап 2. Формирование отчёта
cat > "$REPORT_FILE" <<EOF
ПАСПОРТ СИСТЕМЫ И АУДИТ БЕЗОПАСНОСТИ (v3)
Для работы требуются права root или sudo. Режим запуска: $PRIV_MODE

EOF

write_section "1. Хост и пользователь" <<EOF
Дата: $(cat "$TMP_DIR/date.tmp")
Хост: $(cat "$TMP_DIR/hostname.tmp")
Пользователь: $(cat "$TMP_DIR/whoami.tmp")
Активные сессии:
$(cat "$TMP_DIR/who.tmp")
EOF

write_section "2. ОС и ядро" <<EOF
Ядро: $(cat "$TMP_DIR/uname.tmp")
ОС: $(cat "$TMP_DIR/os.tmp")
EOF

cpu_model=$(awk -F: '/^Model name:/ {gsub(/^[ \t]+/, "", $2); print $2}' "$TMP_DIR/lscpu.tmp")
cpu_cores=$(awk -F: '/^CPU\(s\):/ {gsub(/^[ \t]+/, "", $2); print $2}' "$TMP_DIR/lscpu.tmp")
board_name=$(awk -F: '/Product Name:/ {gsub(/^[ \t]+/, "", $2); print $2; exit}' "$TMP_DIR/board.tmp")
bios_ver=$(awk -F: '/Version:/ {gsub(/^[ \t]+/, "", $2); print $2; exit}' "$TMP_DIR/bios.tmp")

write_section "3. Оборудование" <<EOF
CPU: ${cpu_model:-нет данных} (ядер: ${cpu_cores:-нет данных})
RAM: $(awk '{print $2, $3}' "$TMP_DIR/mem.tmp")
Плата: ${board_name:-нет данных}, BIOS: ${bios_ver:-нет данных}
EOF

write_section "4. Устройства PCI" < "$TMP_DIR/lspci.tmp"

write_section "5. Текущий каталог" <<EOF
Каталог: $(cat "$TMP_DIR/pwd.tmp")
$(cat "$TMP_DIR/ls.tmp")
EOF

{
    while IFS=: read -r u uid; do
        groups=$(id -nG "$u" 2>/dev/null)
        pass_date=$($SUDO env LC_ALL=C chage -l "$u" 2>/dev/null | awk -F': ' '/Last password change/ {print $2}')
        last_in="нет данных"
        if [ "$HAS_LASTLOG2" -eq 1 ]; then
            ll=$(LC_ALL=C lastlog2 -u "$u" 2>/dev/null | sed -n '2p')
            if [ -n "$ll" ] && ! echo "$ll" | grep -q "Never logged in"; then
                last_in=$(echo "$ll" | awk '{$1=""; $2=""; $3=""; sub(/^[ \t]+/, ""); print}')
            fi
        fi
        echo "$u (UID $uid) | группы: $groups | вход: $last_in | смена пароля: ${pass_date:-нет данных}"
    done < "$TMP_DIR/users.tmp"
} | write_section "6. Пользователи"

{
    for p in permitrootlogin port logingracetime maxauthtries passwordauthentication pubkeyauthentication; do
        val=$(awk -v k="$p" 'tolower($1)==k {print $2; exit}' "$TMP_DIR/sshd_t.tmp")
        src=$(grep -iE ":[[:space:]]*$p[[:space:]]+" "$TMP_DIR/sshd_cfg.tmp" | head -n 1)
        if [ -n "$src" ]; then
            echo "$p = $val (задан явно: $src)"
        else
            echo "$p = $val (по умолчанию)"
        fi
    done
} | write_section "7. Параметры sshd"

write_section "8. Топ-5 процессов по памяти" < "$TMP_DIR/procs.tmp"

{
    echo "Пустой пароль в /etc/shadow:"
    [ -s "$TMP_DIR/empty_pass.tmp" ] && cat "$TMP_DIR/empty_pass.tmp" || echo "  нет"
    echo "Пользователи с UID 0 (кроме root):"
    [ -s "$TMP_DIR/uid0.tmp" ] && cat "$TMP_DIR/uid0.tmp" || echo "  нет"
} | write_section "9. Подозрительные учётные записи"

write_section "10. Файлы с suid в /usr/bin и /usr/sbin" < "$TMP_DIR/suid.tmp"

# Этап 3. Лог и очистка
log_run
cleanup
echo "Готово: $REPORT_FILE"
```

Проверил три варианта запуска:
- под `u3` (без прав) — скрипт вывел ошибку и завершился с кодом 1;
- под `zaa-1` (в группе `sudo`) — запросил пароль sudo и собрал отчёт;
- под `root` — собрал отчёт напрямую без `sudo`.
Также проверил `-h` и прерывание по `Ctrl+C` (временные файлы в `PASSPORT/tmp` удаляются).

Сгенерированный отчёт (`PASSPORT/inventory.txt`):

```text
ПАСПОРТ СИСТЕМЫ И АУДИТ БЕЗОПАСНОСТИ (v3)
Для работы требуются права root или sudo. Режим запуска: root

=== 1. Хост и пользователь ===
Дата: Thu Dec  3 11:48:12 MSK 2026
Хост: debian
Пользователь: root
Активные сессии:
zaa      tty1         2026-12-03 11:05
zaa-1    pts/0        2026-12-03 11:45 (10.0.2.2)

=== 2. ОС и ядро ===
Ядро: Linux 6.12.27-amd64 x86_64
ОС: Debian GNU/Linux 13 (trixie)

=== 3. Оборудование ===
CPU: Intel(R) Core(TM) i5-12400F (ядер: 2)
RAM: 4018432 kB
Плата: VirtualBox, BIOS: VirtualBox

=== 4. Устройства PCI ===
00:00.0 Host bridge: Intel Corporation 440FX - 82441FX PMC [Natoma] (rev 02)
00:01.0 ISA bridge: Intel Corporation 82371SB PIIX3 ISA [Natoma/Triton II]
00:01.1 IDE interface: Intel Corporation 82371AB/EB/MB PIIX4 IDE (rev 01)
00:02.0 VGA compatible controller: VMware SVGA II Adapter
00:03.0 Ethernet controller: Intel Corporation 82540EM Gigabit Ethernet Controller (rev 02)
00:04.0 System peripheral: InnoTek Systemberatung GmbH VirtualBox Guest Service
00:05.0 Multimedia audio controller: Intel Corporation 82801AA AC'97 Audio Controller (rev 01)
00:06.0 USB controller: Apple Inc. KeyLargo/Intrepid USB
00:07.0 Bridge: Intel Corporation 82371AB/EB/MB PIIX4 ACPI (rev 08)
00:0d.0 SATA controller: Intel Corporation 82801HM/HEM (ICH8M/ICH8M-E) SATA Controller [AHCI mode] (rev 02)

=== 5. Текущий каталог ===
Каталог: /home/zaa-1
total 64
drwxr-x--- 5 zaa-1 zaa-1 4096 Dec  3 11:48 .
drwxr-xr-x 8 root  root  4096 Dec  3 11:20 ..
-rw------- 1 zaa-1 zaa-1 1420 Dec  3 11:47 .bash_history
-rw-r--r-- 1 zaa-1 zaa-1  220 Dec  3 11:12 .bash_logout
-rw-r--r-- 1 zaa-1 zaa-1 3526 Dec  3 11:12 .bashrc
-rw-r--r-- 1 zaa-1 zaa-1  807 Dec  3 11:12 .profile
drwx------ 2 zaa-1 zaa-1 4096 Dec  3 11:28 .ssh
drwxr-xr-x 4 zaa-1 zaa-1 4096 Dec  3 11:48 PASSPORT
-rw-r--r-- 1 zaa-1 zaa-1   24 Dec  3 11:18 from_host.txt
-rw------- 1 zaa-1 zaa-1    0 Dec  3 11:40 nohup.out
-rwxr-xr-x 1 zaa-1 zaa-1  745 Dec  3 11:20 script31
-rwxr-xr-x 1 zaa-1 zaa-1  266 Dec  3 11:38 script32
-rw-r--r-- 1 zaa-1 zaa-1  195 Dec  3 11:40 script32.log
-rwxr-xr-x 1 zaa-1 zaa-1 6913 Dec  3 11:47 script_passport_v3.sh

=== 6. Пользователи ===
root (UID 0) | группы: root | вход: Thu Dec  3 11:46:10 +0300 2026 | смена пароля: Dec 03, 2026
zaa (UID 1000) | группы: zaa cdrom floppy sudo audio dip video plugdev users netdev | вход: Thu Dec  3 11:05:14 +0300 2026 | смена пароля: Nov 18, 2026
zaa-1 (UID 1001) | группы: zaa-1 sudo users | вход: Thu Dec  3 11:45:02 +0300 2026 | смена пароля: Dec 03, 2026
u1 (UID 1002) | группы: u1 project | вход: нет данных | смена пароля: Dec 03, 2026
u2 (UID 1003) | группы: u2 project | вход: нет данных | смена пароля: Dec 03, 2026
u3 (UID 1004) | группы: u3 project | вход: Thu Dec  3 11:23:19 +0300 2026 | смена пароля: Dec 03, 2026
u4 (UID 1005) | группы: u4 sec2read | вход: нет данных | смена пароля: Dec 03, 2026
u5 (UID 1006) | группы: u5 sec2read | вход: нет данных | смена пароля: Dec 03, 2026

=== 7. Параметры sshd ===
permitrootlogin = no (задан явно: /etc/ssh/sshd_config:34:PermitRootLogin no)
port = 22 (по умолчанию)
logingracetime = 30 (задан явно: /etc/ssh/sshd_config:33:LoginGraceTime 30)
maxauthtries = 2 (задан явно: /etc/ssh/sshd_config:36:MaxAuthTries 2)
passwordauthentication = no (задан явно: /etc/ssh/sshd_config:58:PasswordAuthentication no)
pubkeyauthentication = yes (задан явно: /etc/ssh/sshd_config:39:PubkeyAuthentication yes)

=== 8. Топ-5 процессов по памяти ===
    PID    PPID USER     %MEM CMD
    412       1 root      0.9 /usr/lib/systemd/systemd-journald
      1       0 root      0.4 /sbin/init
    685       1 root      0.3 sshd: /usr/sbin/sshd -D [listener] 0 of 10-100 startups
   1824     685 root      0.3 sshd-session: zaa-1 [priv]
   1839    1838 zaa-1     0.2 -bash

=== 9. Подозрительные учётные записи ===
Пустой пароль в /etc/shadow:
  нет
Пользователи с UID 0 (кроме root):
  нет

=== 10. Файлы с suid в /usr/bin и /usr/sbin ===
   134512     64 -rwsr-xr-x   1 root     root        63560 May  8  2025 /usr/bin/chfn
   134514     52 -rwsr-xr-x   1 root     root        52880 May  8  2025 /usr/bin/chsh
   134518     88 -rwsr-xr-x   1 root     root        88496 May  8  2025 /usr/bin/gpasswd
   135102     52 -rwsr-xr-x   1 root     root        51360 Apr 19  2025 /usr/bin/mount
   134525     48 -rwsr-xr-x   1 root     root        48896 May  8  2025 /usr/bin/newgrp
   134527     68 -rwsr-xr-x   1 root     root        68248 May  8  2025 /usr/bin/passwd
   135128     56 -rwsr-xr-x   1 root     root        55672 Apr 19  2025 /usr/bin/su
   136401    276 -rwsr-xr-x   1 root     root       281624 Jun  2  2025 /usr/bin/sudo
   135140     40 -rwsr-xr-x   1 root     root        39088 Apr 19  2025 /usr/bin/umount
```

Содержимое лога (`PASSPORT/log/report.log`):

```text
2026-12-03 11:47:40 | v3 | user=zaa-1 | mode=sudo (zaa-1) | file=PASSPORT/inventory.txt
2026-12-03 11:47:55 | v3 | user=zaa-1 | mode=sudo (zaa-1) | file=PASSPORT/test_out.txt
2026-12-03 11:48:12 | v3 | user=root | mode=root | file=PASSPORT/inventory.txt
```

## Ответы на контрольные вопросы

1. Парольная фраза шифрует закрытый ключ на диске. Если файл ключа украдут, без фразы им нельзя воспользоваться.
2. Отпечаток нужен, чтобы убедиться, что мы подключаемся к нужному серверу, а не к подменному (защита от MITM). Ключ сохраняется в `~/.ssh/known_hosts`. Если он изменится, `ssh` выдаст предупреждение и заблокирует подключение.
3. Нет, нельзя. В `/etc/shadow` к паролю перед хешированием добавляется случайная соль, поэтому одинаковые пароли дают разные хеши.
4. Таблица прав доступа:

| Атрибут | Название | Для файла | Для каталога |
| :--- | :--- | :--- | :--- |
| `r` | Read | Чтение содержимого | Просмотр списка файлов (`ls`) |
| `w` | Write | Изменение содержимого | Создание, удаление и переименование файлов (вместе с `x`) |
| `x` | Execute | Запуск файла как программы | Вход в каталог (`cd`) и доступ к файлам по имени |
| `suid` | Set UID | Запуск с правами владельца файла | Не используется |
| `sgid` | Set GID | Запуск с правами группы файла | Новые файлы наследуют группу каталога |
| `sticky bit` | Sticky | Не используется | Удалять и переименовывать файлы может только их владелец, владелец каталога или `root` |

5. Удаление файла убирает запись о его имени из каталога, поэтому проверяются права `w` и `x` на каталог. Бит `sticky bit` ограничивает удаление: пользователь может удалять только свои файлы (плюс владелец каталога и `root`).
6. Выдать пользователю все права на файл: `setfacl -m u:user:rwx file`. Для `/DATA/sec2` через ACL:

```bash
chown u1:root /DATA/sec2
chmod 0700 /DATA/sec2
setfacl -m u:u4:rx,u:u5:rx /DATA/sec2
setfacl -d -m u:u1:rwX,u:u4:rX,u:u5:rX /DATA/sec2
```

7. `su` меняет пользователя (нужен пароль цели) и сохраняет часть старого окружения. `su -` делает полноценный вход с чистым окружением целевого пользователя. `sudo` запускает одну команду от имени другого пользователя по своему паролю и пишет всё в лог. В Debian советуют `sudo`, чтобы не сидеть постоянно под `root`, не раздавать общий пароль и видеть в логах, кто и что запускал.
8. Символ `*` в `sudoers` совпадает с любыми символами, включая пробелы, дополнительные ключи и `../`. Из-за этого пользователь может обойти ограничение и передать лишние аргументы или пути.
9. `SIGTERM` (15) — вежливый запрос на завершение, программа может его перехватить и корректно закрыться. `SIGKILL` (9) — принудительное завершение ядром, перехватить его нельзя.
10. При закрытии SSH-сессии фоновый процесс с `&` получает `SIGHUP` и завершается. `nohup` заставляет процесс игнорировать `SIGHUP`, поэтому он продолжает работать. Его родительская оболочка закрывается, и процесс усыновляет `systemd` (`PID 1`), поэтому `PPID` меняется на 1.
11. Зомби-процесс (`Z`) — процесс, который уже завершился, но его запись осталась в таблице процессов, пока родитель не считает код возврата. Убить его через `kill -9` нельзя, потому что он уже не работает.
12. `grep` по `sshd_config` ищет просто текст в одном файле (не видит умолчаний и подключённых файлов из `sshd_config.d`), а `sshd -T` показывает реально действующие значения. Например, строка `#Port 22` в конфиге закомментирована, а `sshd -T` выведет `port 22`.
13. Если на исполняемый файл с владельцем `root` поставить `suid`, любой пользователь при его запуске получит права `root`. В случае текстового редактора это позволяет править системные файлы и полностью захватить систему.

## Вывод

В ходе работы настроил SSH-доступ по паролю и по ключам на Debian 13, разобрался с пользователями, группами, правами доступа и `sudo`, проверил работу с процессами и фоновым запуском, а также доработал скрипт `script_passport_v3.sh` с разбиением на функции и проверками безопасности.

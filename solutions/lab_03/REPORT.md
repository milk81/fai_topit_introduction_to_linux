# Отчёт по практической работе №3
## Подсистема безопасности Linux: пользователи, права, SSH, процессы

---

## Цель работы

Освоить работу с пользователями, группами, правами доступа, SSH и sudo. Проверить, как ведут себя фоновые процессы при закрытии терминала, и доработать скрипт инвентаризации.

## Часть 1. Стенд и подключение по паролю

Создал пользователя `za-1`, пробросил порт 2221 на порт 22 ВМ. Проверил службу SSH и вывел открытые порты.

```text
# systemctl status ssh --no-pager
● ssh.service - OpenBSD Secure Shell server
     Loaded: loaded (/usr/lib/systemd/system/ssh.service; enabled; preset: enabled)
     Active: active (running) since Thu 2026-12-24 02:41:29 MSK; 2min 45s ago
# ss -ltnp
LISTEN 0      128          0.0.0.0:22        0.0.0.0:*    users:(("sshd",pid=757,fd=6))
LISTEN 0      128             [::]:22           [::]:*    users:(("sshd",pid=757,fd=7))
```

В файле `/etc/ssh/sshd_config.d/00-lab.conf` разрешил вход root по паролю, ограничил число попыток двумя, время входа — 30 секундами. Проверил синтаксис и перечитал настройки.

```text
# sshd -t
# sshd -T | grep -E '^(port |permitrootlogin|maxauthtries|logingracetime|passwordauthentication)'
port 22
logingracetime 30
maxauthtries 2
permitrootlogin yes
passwordauthentication yes
# systemctl reload ssh
```

В двух терминалах подключился по SSH. Вывод `who` и `ss -tnp`, фрагмент

```text
ssh -p 2221 za-1@127.0.0.1
ssh -p 2221 root@127.0.0.1
# who
root     sshd         2026-12-24 02:44 (10.0.2.2)
za-1     sshd         2026-12-24 02:44 (10.0.2.2)
# ss -tnp
ESTAB 0      0          10.0.2.15:22       10.0.2.2:43996 users:(("sshd-session",pid=1979,fd=7),("sshd-session",pid=1869,fd=7))
ESTAB 0      0          10.0.2.15:22       10.0.2.2:43790 users:(("sshd-session",pid=1960,fd=7),("sshd-session",pid=1852,fd=7))
```

Скопировал файл в обе стороны. Команда `cmp` завершилась без вывода, содержимое файлов совпало.

```bash
scp -P 2221 script32 za-1@127.0.0.1:copy32
scp -P 2221 za-1@127.0.0.1:copy32 back32
cmp script32 back32
```

## Часть 2. Пользователи и группы

Написал скрипт, который принимает количество пользователей и начальный номер. Перед созданием проверяю права и наличие пользователя.

Содержимое [`script31`](script31)

```bash
#!/bin/bash

if (( $# != 2 )) || [[ ! $1 =~ ^[1-9][0-9]{0,5}$ || ! $2 =~ ^[0-9]{1,9}$ ]]; then
    echo "Использование: $0 количество начальный_номер" >&2
    exit 2
fi
(( EUID == 0 )) || { echo "Требуются права root" >&2; exit 1; }
for ((n=10#$2; n<10#$2+$1; n++)); do
    if getent passwd "u$n" >/dev/null; then
        echo "u$n уже существует"
        continue
    fi
    useradd -m -U -s /bin/bash "u$n"
    printf 'u%d:DerParol%d\n' "$n" "$n" | chpasswd
    echo "Создан u$n"
done
```

Запустил скрипт два раза и проверил ошибки. Создал группу project, добавил u1 и u2.

```text
# ./script31 5 1
Создан u1
Создан u2
Создан u3
Создан u4
Создан u5
# ./script31 5 1
u1 уже существует
u2 уже существует
u3 уже существует
u4 уже существует
u5 уже существует
# ./script31 2
Использование: ./script31 количество начальный_номер
# runuser -u u1 -- ./script31 1 1
Требуются права root
# groupadd project
# usermod -aG project u1
# usermod -aG project u2
# id u1
uid=1002(u1) gid=1002(u1) groups=1002(u1),1007(project)
# id u2
uid=1003(u2) gid=1003(u2) groups=1003(u2),1007(project)
# getent passwd u1 u2 u3 u4 u5
u1:x:1002:1002::/home/u1:/bin/bash
u2:x:1003:1003::/home/u2:/bin/bash
u3:x:1004:1004::/home/u3:/bin/bash
u4:x:1005:1005::/home/u4:/bin/bash
u5:x:1006:1006::/home/u5:/bin/bash
# getent group project u1 u2 u3 u4 u5
project:x:1007:u1,u2
u1:x:1002:
u2:x:1003:
u3:x:1004:
u4:x:1005:
u5:x:1006:
# getent shadow u1 u2 | awk -F: 'NR==1{a=$2} NR==2{print "Hashes differ:",a!=$2}'
Hashes differ: 1
```

В `passwd` по порядку идут имя, ссылка на пароль в shadow, UID, GID, комментарий, домашний каталог и оболочка. Поля хешей в shadow различаются. Для u3 проверил группы до и после добавления в project. Старую сессию оставил открытой через `su`.

```text
uid=1004(u3) gid=1004(u3) groups=1004(u3)
# usermod -aG project u3
uid=1004(u3) gid=1004(u3) groups=1004(u3)
# su - u3 -c id
uid=1004(u3) gid=1004(u3) groups=1004(u3),1007(project)
```

## Часть 3. Права на файлы и каталоги

Для `/DATA` выставил 2775 и группу project. SGID нужен для наследования группы. Через ACL по умолчанию дал группе запись в новые обычные файлы. Под u1 создал файл, под u2 дописал вторую строку. Под u4 получилось только прочитать его.

```text
# install -d -m 2775 -g project /DATA
# setfacl -d -m u::rwx,g::rwx,o::rx /DATA
# runuser -u u1 -- bash -c 'echo one >/DATA/file'
# runuser -u u2 -- bash -c 'echo two >>/DATA/file'
# runuser -u u4 -- cat /DATA/file
one
two
# runuser -u u4 -- touch /DATA/test
touch: cannot touch '/DATA/test': Permission denied
# runuser -u u4 -- bash -c 'echo four >>/DATA/file'
bash: line 1: /DATA/file: Permission denied
```

В `sec1` поставил 1777. Проверил, что u3 не может удалить чужой файл. Для `sec2` назначил владельца u1 и группу readers из u4 и u5. Права 2750 позволяют им читать каталог и заходить в него. На файле выставлены права 640.

```text
touch: cannot touch '/DATA/test': Permission denied
bash: line 1: /DATA/file: Permission denied
rm: cannot remove '/DATA/sec1/one': Operation not permitted
mv: cannot move '/DATA/sec1/three' to '/DATA/sec1/x': Operation not permitted
file
rm: cannot remove '/DATA/sec2/data': Permission denied
file
rm: cannot remove '/DATA/sec2/data': Permission denied
ls: cannot open directory '/DATA/sec2': Permission denied
cat: /DATA/sec2/data: Permission denied
drwxrwsr-x+ 5 root project 4096 Dec 24 02:45 /DATA
drwxrwxrwt  2 root root    4096 Dec 24 02:45 /DATA/sec1
drwxr-s---  2 u1   readers 4096 Dec 24 02:45 /DATA/sec2
drwxr-xr-x  2 root root    4096 Dec 24 02:45 /DATA/sec3
drwxrwxrwt 2 root root    4096 Dec 24 02:45 sec1
drwxr-s--- 2 u1   readers 4096 Dec 24 02:45 sec2
drwxr-xr-x 2 root root    4096 Dec 24 02:45 sec3
-rw-r----- 1 u1 readers 12 Dec 24 02:45 data
-rwsr-xr-x 1 u1 readers 303960 Dec 24 02:45 nano
```

Скопировал nano в sec3 с владельцем u1 и правами 4755. Под u3 прямое чтение файла было запрещено. Через редактор дописал `u3-edit` в начало строки. После проверки снял SUID.

```text
# install -o u1 -g readers -m 4755 /usr/bin/nano /DATA/sec3/nano
# cat /DATA/sec2/data
u3-editfile
/usr/bin/passwd
# chmod 755 /DATA/sec3/nano
```

## Часть 4. Аутентификация по ключам SSH

Создал пару ключей Ed25519 с парольной фразой. Открытый ключ записал в authorized_keys. Не закрывая первое соединение по ключу, отключил вход по паролю и вход root. Проверил параметры и ещё раз скопировал файл.

```text
ssh-keygen -t ed25519 -f student
drwx------ 2 za-1 za-1 4096 Dec 24 02:45 /home/za-1/.ssh
-rw------- 1 za-1 za-1  100 Dec 24 02:45 /home/za-1/.ssh/authorized_keys
permitrootlogin no
pubkeyauthentication yes
passwordauthentication no
authorizedkeysfile .ssh/authorized_keys
root@127.0.0.1: Permission denied (publickey).
za-1@127.0.0.1: Permission denied (publickey).
scp -i student -P 2221 za-1@127.0.0.1:script31 back31
cmp script31 back31
```

Команды `SSH`


Временное содержимое /etc/ssh/sshd_config.d/00-lab.conf для части 1

```
PermitRootLogin yes
PasswordAuthentication yes
KbdInteractiveAuthentication no
MaxAuthTries 2
LoginGraceTime 30
```

После каждой правки выполнить в ВМ `sshd -t && sshd -T && systemctl reload ssh`. Команды клиента для ручного повтора

```bash
ssh -p 2221 root@127.0.0.1
ssh -p 2221 za-1@127.0.0.1
scp -P 2221 script32 za-1@127.0.0.1:copy32
scp -P 2221 za-1@127.0.0.1:copy32 back32
cmp script32 back32
ssh-keygen -t ed25519 -f student
ssh-copy-id -i student.pub -p 2221 za-1@127.0.0.1
ssh -i student -p 2221 za-1@127.0.0.1
```

После проверки ключа в открытой сессии установить окончательный вариант

```
PermitRootLogin no
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys
PasswordAuthentication no
KbdInteractiveAuthentication no
MaxAuthTries 2
LoginGraceTime 30
```

Проверки в отдельном терминале

```bash
ssh -p 2221 root@127.0.0.1
ssh -p 2221 -o PubkeyAuthentication=no za-1@127.0.0.1
scp -P 2221 -i student za-1@127.0.0.1:script31 back31
cmp script31 back31
```

Вывод `SSH`

```text
+ other=1570
+ sleep 4
+ sshpass -e ssh -F /dev/null -o UserKnownHostsFile=known -o StrictHostKeyChecking=yes -p 2221 -tt za-1@127.0.0.1 'id; sleep 180'
+ sshpass -e ssh -F /dev/null -o UserKnownHostsFile=known -o StrictHostKeyChecking=yes -p 2221 -tt root@127.0.0.1 'id; who; ss -tnp'
uid=1001(za-1) gid=1001(za-1) groups=1001(za-1),100(users)
uid=0(root) gid=0(root) groups=0(root)
root     sshd         2026-12-24 02:44 (10.0.2.2)
za-1     sshd         2026-12-24 02:44 (10.0.2.2)
runner   sshd         2026-12-24 02:44 (10.0.2.2)
runner   sshd         2026-12-24 02:44 (10.0.2.2)
runner   sshd         2026-12-24 02:44 (10.0.2.2)
State Recv-Q Send-Q Local Address:Port Peer Address:Port Process                                                               
ESTAB 0      0          10.0.2.15:22       10.0.2.2:43996 users:(("sshd-session",pid=1979,fd=7),("sshd-session",pid=1869,fd=7))
ESTAB 1568   0          10.0.2.15:22       10.0.2.2:51378 users:(("sshd-session",pid=1991,fd=7))                               
ESTAB 0      0          10.0.2.15:22       10.0.2.2:48148 users:(("sshd-session",pid=1805,fd=7),("sshd-session",pid=1735,fd=7))
ESTAB 0      0          10.0.2.15:22       10.0.2.2:49584 users:(("sshd-session",pid=1657,fd=7),("sshd-session",pid=1641,fd=7))
ESTAB 0      0          10.0.2.15:22       10.0.2.2:43790 users:(("sshd-session",pid=1960,fd=7),("sshd-session",pid=1852,fd=7))
ESTAB 0      0          10.0.2.15:22       10.0.2.2:43802 users:(("sshd-session",pid=1891,fd=7),("sshd-session",pid=1861,fd=7))
Connection to 127.0.0.1 closed.
+ sshpass -e scp -F /dev/null -o UserKnownHostsFile=known -o StrictHostKeyChecking=yes -P 2221 solutions/lab_03/script32 za-1@127.0.0.1:copy32
+ sshpass -e scp -F /dev/null -o UserKnownHostsFile=known -o StrictHostKeyChecking=yes -P 2221 za-1@127.0.0.1:copy32 back32
+ cmp back32 solutions/lab_03/script32
+ set +x
+ sshpass -e ssh -F /dev/null -o UserKnownHostsFile=known -o StrictHostKeyChecking=yes -p 2221 za-1@127.0.0.1 'umask 077; mkdir -p ~/.ssh; cat >>~/.ssh/authorized_keys; chmod 700 ~/.ssh; chmod 600 ~/.ssh/authorized_keys; ls -ld ~/.ssh ~/.ssh/authorized_keys'
drwx------ 2 za-1 za-1 4096 Dec 24 02:45 /home/za-1/.ssh
-rw------- 1 za-1 za-1  100 Dec 24 02:45 /home/za-1/.ssh/authorized_keys
+ sleep 12
+ sshpass -P passphrase -e ssh -F /dev/null -o UserKnownHostsFile=known -o StrictHostKeyChecking=yes -i student -p 2221 za-1@127.0.0.1 'id; sleep 100'
uid=1001(za-1) gid=1001(za-1) groups=1001(za-1),100(users)
+ ./vm
+ cat
+ sshd -t
+ sshd -T
+ grep -E '^(port |authorizedkeysfile|permitrootlogin|maxauthtries|logingracetime|passwordauthentication|pubkeyauthentication)'
port 22
logingracetime 30
maxauthtries 2
permitrootlogin no
pubkeyauthentication yes
passwordauthentication no
authorizedkeysfile .ssh/authorized_keys
+ systemctl reload ssh
+ ssh -F /dev/null -o UserKnownHostsFile=known -o StrictHostKeyChecking=yes -i vmkey -p 2221 root@127.0.0.1 id
root@127.0.0.1: Permission denied (publickey).
+ ssh -F /dev/null -o UserKnownHostsFile=known -o StrictHostKeyChecking=yes -o PubkeyAuthentication=no -p 2221 za-1@127.0.0.1 id
za-1@127.0.0.1: Permission denied (publickey).
+ sshpass -P passphrase -e scp -F /dev/null -o UserKnownHostsFile=known -o StrictHostKeyChecking=yes -i student -P 2221 za-1@127.0.0.1:script31 back31
+ cmp back31 solutions/lab_03/script31
Connection to 127.0.0.1 closed.
```

## Часть 5. su, sudo, процессы и фоновый запуск

Добавил za-1 в группу sudo. После нового входа проверил `sudo id`. У `su za-1` сохранился текущий каталог, а `su - za-1` перевёл меня в домашний каталог пользователя. В `/etc/sudoers.d/u1` разрешил менять пароль по одному имени пользователя и исключил root.

```text
u1 ALL=(root) /usr/bin/passwd ^[a-z_][a-z0-9_-]*$, !/usr/bin/passwd root
```

```text
[sudo] password for u1: New password: Retype new password: passwd: password updated successfully
[sudo] password for u1: Sorry, user u1 is not allowed to execute '/usr/bin/passwd root' as root on linuxlab.
[sudo] password for u1: Sorry, user u1 is not allowed to execute '/usr/bin/ls /root' as root on linuxlab.
/opt/lab_03
/home/za-1
HOME=/home/za-1
/home/za-1
/home/za-1
HOME=/home/za-1
[sudo] password for za-1: uid=0(root) gid=0(root) groups=0(root)
```

По PPID дошёл от bash до systemd. Во второй сессии дважды запустил sleep 600. После SIGSTOP состояние стало T, после SIGCONT снова S.

```text
systemd(1)---sshd(757)---sshd-session(2538)---sshd-session(2562)---bash(2565)---pstree(2578)
   2572    2571 S    sleep 600
# kill -STOP 2572
   2572    2571 T    sleep 600
# kill -CONT 2572
   2572    2571 S    sleep 600
# kill -TERM 2572
   2588    2571 S    sleep 600
# kill -STOP 2588
   2588    2571 T    sleep 600
# kill -CONT 2588
   2588    2571 S    sleep 600
# kill -KILL 2588
```

Содержимое [`script32`](script32)

```bash
#!/bin/bash

while true; do
    ppid=$(awk '/^PPid:/ {print $2}' /proc/$$/status)
    echo "$(date '+%Y-%m-%d %H:%M:%S') PID=$$ PPID=$ppid" >> ~/script32.log
    sleep 2
done
```

Запустил `./script32 &`, посмотрел `jobs` и `$!`. Вернул процесс командой `fg`, нажал Ctrl+Z и продолжил через `bg`. После этого завершил его командой `kill %1`.

```text
[1]+  Running                 ./script32 &
[1]+  Stopped                 ./script32
[1]+  Running                 ./script32 &
huponexit      	off
   2674    2663 S    script32
   2674       1 S    script32
huponexit      	off
   2852    2833 S    script32
   2852       1 S    script32
   3034    3029 S    script32
   3035    3029 R    script32
bash: line 9:  3034 Hangup                  ./script32 > /dev/null 2>&1
   3035    3029 S    script32
```

После обычного exit оба процесса продолжили писать в файл. В оболочке huponexit был выключен. Родителем стал PID 1. При прямой отправке SIGHUP процесс 3034 завершился, а 3035 под nohup продолжил работу. 

```text
2026-12-24 02:46:54 PID=2674 PPID=2663
2026-12-24 02:46:56 PID=2674 PPID=2663
2026-12-24 02:46:59 PID=2674 PPID=2663
2026-12-24 02:47:02 PID=2674 PPID=2663
2026-12-24 02:47:04 PID=2674 PPID=1
2026-12-24 02:47:06 PID=2674 PPID=1
2026-12-24 02:47:09 PID=2674 PPID=1
2026-12-24 02:47:11 PID=2674 PPID=1
2026-12-24 02:47:20 PID=2852 PPID=2833
2026-12-24 02:47:23 PID=2852 PPID=2833
2026-12-24 02:47:25 PID=2852 PPID=2833
2026-12-24 02:47:28 PID=2852 PPID=2833
2026-12-24 02:47:30 PID=2852 PPID=1
2026-12-24 02:47:33 PID=2852 PPID=1
```

## Часть 6. Доработка скрипта инвентаризации

Вынес повторяющиеся действия в функции. Добавил пользователей, настройки SSH, пять процессов с наибольшим расходом памяти, проверку пустых паролей, дополнительных UID 0 и файлов с SUID.

Содержимое [`script_passport_v3.sh`](script_passport_v3.sh)

```bash
#!/bin/bash

REPORT_FILE="${1:-PASSPORT/inventory.txt}"
TMP_DIR=""
umask 077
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
    if [[ -n $TMP_DIR ]]; then rm -rf -- "$TMP_DIR"; fi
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

TMP_DIR=$(mktemp -d) || die "mktemp"
mkdir -p "$(dirname "$LOG_FILE")" "$(dirname "$REPORT_FILE")" || die "mkdir"
set -e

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
awk -F: '$3 == 0 || ($3 >= 1000 && $3 != 65534) {print $1 ":" $3}' "$TMP_DIR/passwd.tmp" > "$TMP_DIR/users.tmp"

$SUDO sshd -T > "$TMP_DIR/sshd_t.tmp" 2>/dev/null || die "sshd -T"
grep -HnEv '^[[:space:]]*(#|$)' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null > "$TMP_DIR/sshd_cfg.tmp" || true

ps -eo pid,ppid,user,%mem,comm --sort=-%mem | head -n 6 > "$TMP_DIR/procs.tmp"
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
            ll=$($SUDO env LC_ALL=C lastlog2 -u "$u" 2>/dev/null | sed -n '2p')
            if [ -n "$ll" ] && ! echo "$ll" | grep -q "Never logged in"; then
                last_in=$(echo "$ll" | awk 'NF>=7 {print $(NF-5),$(NF-4),$(NF-3),$(NF-2),$(NF-1),$NF}' )
            fi
        fi
        if [[ $last_in == "нет данных" ]]; then
            stamp=$($SUDO lslogins --noheadings -o LAST-LOGIN -l "$u" 2>/dev/null || :)
            last_in=${stamp:-нет данных}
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

Содержимое [`PASSPORT/inventory.txt`](PASSPORT/inventory.txt)

```text
ПАСПОРТ СИСТЕМЫ И АУДИТ БЕЗОПАСНОСТИ (v3)
Для работы требуются права root или sudo. Режим запуска: root

=== 1. Хост и пользователь ===
Дата: Thu Dec 24 02:47:53 MSK 2026
Хост: linuxlab
Пользователь: root
Активные сессии:
runner   sshd         2026-12-24 02:47 (10.0.2.2)
za-1     sshd         2026-12-24 02:47 (10.0.2.2)
runner   sshd         2026-12-24 02:45 (10.0.2.2)
za-1     sshd         2026-12-24 02:44 (10.0.2.2)

=== 2. ОС и ядро ===
Ядро: Linux 6.12.122+deb13-cloud-amd64 x86_64
ОС: Debian GNU/Linux 13 (trixie)

=== 3. Оборудование ===
CPU: QEMU TCG CPU version 2.5+ (ядер: 2)
RAM: 2572472 kB
Плата: нет данных, BIOS: 1.16.3-debian-1.16.3-2

=== 4. Устройства PCI ===
00:00.0 Host bridge: Intel Corporation 440FX - 82441FX PMC [Natoma] (rev 02)
00:01.0 ISA bridge: Intel Corporation 82371SB PIIX3 ISA [Natoma/Triton II]
00:01.1 IDE interface: Intel Corporation 82371SB PIIX3 IDE [Natoma/Triton II]
00:01.3 Bridge: Intel Corporation 82371AB/EB/MB PIIX4 ACPI (rev 03)
00:02.0 VGA compatible controller: Device 1234:1111 (rev 02)
00:03.0 Ethernet controller: Red Hat, Inc. Virtio network device
00:04.0 SCSI storage controller: Red Hat, Inc. Virtio block device

=== 5. Текущий каталог ===
Каталог: /opt/lab_03
total 72
drwxr-xr-x 3 runner runner 4096 Dec 24 02:47 .
drwxr-xr-x 4 root   root   4096 Dec 24 02:42 ..
drwx------ 3 root   root   4096 Dec 24 02:47 PASSPORT
-rw-r--r-- 1 runner runner 8430 Dec 24 02:41 REPORT.md
-rw-r--r-- 1 root   root   3988 Dec 24 02:45 memory.tty
-rw-r--r-- 1 root   root   1636 Dec 24 02:45 nano.tty
-rwxr-xr-x 1 runner runner 2346 Dec 24 02:39 practice.sh
-rwxr-xr-x 1 runner runner  600 Dec 24 02:42 processes.sh
-rwxr-xr-x 1 runner runner  564 Dec 24 02:37 script31
-rwxr-xr-x 1 runner runner  266 Dec 24 02:36 script32
-rw-r--r-- 1 root   root    987 Dec 24 02:47 script32.log
-rwxr-xr-x 1 runner runner 7213 Dec 24  2026 script_passport_v3.sh
-rw-r--r-- 1 root   root   4311 Dec 24 02:45 tree.tty
-rw-r--r-- 1 runner runner   73 Dec 24 02:37 u1

=== 6. Пользователи ===
root (UID 0) | группы: root | вход: 02:45 | смена пароля: Dec 23, 2026
runner (UID 1000) | группы: runner | вход: Thu Dec 24 02:47:49 +0300 2026 | смена пароля: Dec 23, 2026
za-1 (UID 1001) | группы: za-1 sudo users | вход: Thu Dec 24 02:47:40 +0300 2026 | смена пароля: Dec 23, 2026
u1 (UID 1002) | группы: u1 project | вход: Thu Dec 24 02:45:28 +0300 2026 | смена пароля: Dec 23, 2026
u2 (UID 1003) | группы: u2 project | вход: нет данных | смена пароля: Dec 23, 2026
u3 (UID 1004) | группы: u3 project | вход: Thu Dec 24 02:45:35 +0300 2026 | смена пароля: Dec 23, 2026
u4 (UID 1005) | группы: u4 readers | вход: нет данных | смена пароля: Dec 23, 2026
u5 (UID 1006) | группы: u5 readers | вход: нет данных | смена пароля: Dec 23, 2026

=== 7. Параметры sshd ===
permitrootlogin = no (задан явно: /etc/ssh/sshd_config.d/00-lab.conf:1:PermitRootLogin no)
port = 22 (по умолчанию)
logingracetime = 30 (задан явно: /etc/ssh/sshd_config.d/00-lab.conf:7:LoginGraceTime 30)
maxauthtries = 2 (задан явно: /etc/ssh/sshd_config.d/00-lab.conf:6:MaxAuthTries 2)
passwordauthentication = no (задан явно: /etc/ssh/sshd_config:57:PasswordAuthentication no)
pubkeyauthentication = yes (задан явно: /etc/ssh/sshd_config.d/00-lab.conf:2:PubkeyAuthentication yes)

=== 8. Топ-5 процессов по памяти ===
    PID    PPID USER     %MEM COMMAND
   3047    3044 root      2.8 dpkg-deb
    787       1 root      0.8 unattended-upgr
      1       0 root      0.5 systemd
    371       1 systemd+  0.5 systemd-resolve
    322       1 root      0.5 systemd-journal

=== 9. Подозрительные учётные записи ===
Пустой пароль в /etc/shadow:
  нет
Пользователи с UID 0 (кроме root):
  нет

=== 10. Файлы с suid в /usr/bin и /usr/sbin ===
     3907     72 -rwsr-xr-x   1 root     root        70632 Dec 15 19:18 /usr/bin/chfn
     3909     52 -rwsr-xr-x   1 root     root        52808 Dec 15 19:18 /usr/bin/chsh
     3916     88 -rwsr-xr-x   1 root     root        88248 Dec 15 19:18 /usr/bin/gpasswd
     3381     72 -rwsr-xr-x   1 root     root        72072 Jul 31 18:34 /usr/bin/mount
     2741     20 -rwsr-xr-x   1 root     root        18816 Jul 31 18:34 /usr/bin/newgrp
     3918    120 -rwsr-xr-x   1 root     root       121656 Dec 15 19:18 /usr/bin/passwd
     4297     84 -rwsr-xr-x   1 root     root        84360 Jul 31 18:34 /usr/bin/su
    12397    304 -rwsr-xr-x   1 root     root       310552 Sep 29 17:02 /usr/bin/sudo
     3382     56 -rwsr-xr-x   1 root     root        55688 Jul 31 18:34 /usr/bin/umount
```

```text
2026-12-24 02:43:46 | v3 | user=root | mode=root | file=/tmp/check.txt
2026-12-24 02:47:34 | v3 | user=root | mode=root | file=PASSPORT/inventory.txt
2026-12-24 02:48:10 | v3 | user=root | mode=root | file=PASSPORT/inventory.txt
```

## Ответы на контрольные вопросы

1. Парольная фраза шифрует закрытый ключ на диске. Украденного файла недостаточно для входа без расшифровки.
2. Отпечаток идентифицирует сервер. Его сверяют по независимому каналу. Изменение сохранённого ключа вызывает предупреждение, при строгой проверке соединение прерывается. Причиной может быть как переустановка, так и подмена сервера.
3. Разные случайные соли обычно дают разные записи даже при одинаковом пароле. По несовпадению строк равенство паролей установить нельзя.
4. Действие битов зависит от типа объекта.

| Атрибут | Обозначение | Файл | Каталог |
|---|---|---|---|
| Чтение | r, 4 | Читать данные | Получить имена записей |
| Запись | w, 2 | Изменять данные | Вместе с x создавать, удалять и переименовывать записи |
| Выполнение | x, 1 | Запустить программу | Проходить по пути и обращаться по имени |
| Set user ID | suid, 4000 | Эффективный UID владельца при запуске бинарного файла | В Linux обычно игнорируется |
| Set group ID | sgid, 2000 | Эффективный GID группы файла | Наследовать группу каталога |
| Sticky | t, 1000 | В Linux игнорируется | Ограничить удаление и переименование |

5. Удаляется запись каталога, поэтому нужны w и x на родительский каталог. Sticky оставляет такую возможность владельцу файла, владельцу каталога и привилегированному процессу при наличии обычных прав.
6. Команда `setfacl -m u:u4:rwx file` даёт u4 полный доступ. Для sec2 можно назначить владельцем u1, установить 700 и выполнить `setfacl -m u:u4:rx,u:u5:rx,d:u:u4:rx,d:u:u5:rx,d:o::--- /DATA/sec2`. Для уже существующих обычных файлов нужен отдельный ACL с r для u4 и u5 и без прав для остальных.
7. su меняет пользователя и обычно сохраняет каталог. su - открывает окружение входа с переходом домой. sudo проверяет политику для конкретной команды, ведёт журнал и позволяет обходиться без передачи пароля root.
8. Звёздочка при сопоставлении аргументов может покрыть пробелы, дополнительные ключи и имена. В правиле используется ограниченное выражение с началом и концом строки.
9. SIGTERM можно обработать для сохранения данных. SIGKILL нельзя перехватить, заблокировать или проигнорировать.
10. Амперсанд отправляет задание в фон. При разрыве терминала оболочка может переслать SIGHUP заданиям. При обычном exit результат зависит в том числе от huponexit. nohup задаёт игнорирование SIGHUP. После выхода родителя живой процесс принимает ближайший subreaper или PID 1.
11. Зомби уже завершён. Ядро хранит статус до вызова wait родителем. Повторный SIGKILL ничего не изменит.
12. grep видит текст, включая комментарии и дубликаты. sshd -T учитывает значения по умолчанию и Include. Например, без явной директивы Port команда покажет port 22. Для Match важен контекст подключения, задаваемый через -C.
13. SUID у бинарного файла root позволяет программе использовать полномочия root. Редактор с такими правами способен изменить системные файлы от имени любого запустившего его пользователя.

## Вывод

Настроил доступ по SSH, проверил права пользователей и ограничения sudo. На примере script32 проверил разницу между выходом из оболочки и отправкой SIGHUP. Добавил в паспорт системы разделы аудита безопасности.

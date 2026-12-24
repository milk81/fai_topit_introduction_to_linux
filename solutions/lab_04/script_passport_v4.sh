#!/bin/bash
# Скрипт инвентаризации системы и аудита безопасности (v4)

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
    echo "$(date '+%Y-%m-%d %H:%M:%S') | v4 | user=$(whoami) | mode=$PRIV_MODE | file=$REPORT_FILE" >> "$LOG_FILE"
}

# Этап 0. Аргументы, права и зависимости
if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
    usage
    exit 0
fi

export LC_ALL=C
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

{
    lsblk -dne7 -o NAME,SIZE,LOG-SEC,MODEL
    while read -r dev type; do
        if [[ $type == disk ]]; then
            echo "$dev sector=$($SUDO blockdev --getss "$dev") count512=$($SUDO blockdev --getsz "$dev")"
        fi
    done < <(lsblk -dnpo NAME,TYPE)
} > "$TMP_DIR/disks"
lsblk -P -o NAME,PKNAME,SIZE,PTTYPE,PARTUUID,TYPE | sed 's/=""/="—"/g' > "$TMP_DIR/parts"
{ lsblk -P -o NAME,FSTYPE,UUID,LABEL,SIZE,FSUSED,FSUSE% | sed 's/=""/="—"/g'; df -hT -x tmpfs -x devtmpfs; } > "$TMP_DIR/fs"
{
    findmnt --real -o SOURCE,TARGET,FSTYPE,OPTIONS
    while read -r target; do
        findmnt -M "$target" >/dev/null || echo "Не смонтировано: $target"
    done < <(findmnt --fstab -rn -o TARGET -t noswap)
} > "$TMP_DIR/mount"
if command -v pvs >/dev/null && [[ -n $($SUDO pvs --noheadings 2>/dev/null) ]]; then
    {
        $SUDO pvs --separator '|' -o pv_name,vg_name,pv_size,pv_free
        $SUDO vgs --separator '|' -o vg_name,vg_size,vg_free
        $SUDO lvs -a --separator '|' -o lv_name,vg_name,lv_size,segtype,devices
    } > "$TMP_DIR/lvm"
else
    echo "LVM не используется" > "$TMP_DIR/lvm"
fi
# Этап 2. Формирование отчёта
cat > "$REPORT_FILE" <<EOF
ПАСПОРТ СИСТЕМЫ И АУДИТ БЕЗОПАСНОСТИ (v4)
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

write_section "11. Диски" < "$TMP_DIR/disks"
write_section "12. Разделы" < "$TMP_DIR/parts"
write_section "13. Файловые системы" < "$TMP_DIR/fs"
write_section "14. Точки монтирования" < "$TMP_DIR/mount"
write_section "15. LVM" < "$TMP_DIR/lvm"

# Этап 3. Лог и очистка
log_run
cleanup
echo "Готово: $REPORT_FILE"

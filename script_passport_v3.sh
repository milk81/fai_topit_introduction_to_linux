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

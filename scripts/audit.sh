#!/usr/bin/env bash
set -uo pipefail

PASS=0
FAIL=0

check() {
    local description="$1" expected="$2" actual="$3"
    if [[ "$actual" == "$expected" ]]; then
        printf ' [OK]   %s\n' "$description"
        ((PASS += 1))
    else
        printf ' [FAIL] %s (ожидалось: %s, получено: %s)\n' \
            "$description" "$expected" "${actual:-нет данных}"
        ((FAIL += 1))
    fi
}

printf 'Аудит конфигурации: %s, %s\n' "$(hostname -f)" "$(date '+%Y-%m-%d %H:%M')"

echo '[1] Служба SSH'
ssh_config=$(sudo sshd -T) || ssh_config=''
check 'Вход от имени root запрещён' no "$(awk '$1 == "permitrootlogin" {print $2}' <<< "$ssh_config")"
check 'Парольная аутентификация отключена' no "$(awk '$1 == "passwordauthentication" {print $2}' <<< "$ssh_config")"
check 'Указан нестандартный порт SSH' yes "$(awk '
    $1 == "port" {
        found = 1
        if ($2 !~ /^[0-9]+$/ || $2 < 1 || $2 > 65535 || $2 == 22) invalid = 1
    }
    END {print (found && !invalid ? "yes" : "no")}
' <<< "$ssh_config")"
check 'MaxAuthTries равно 3' 3 "$(awk '$1 == "maxauthtries" {print $2}' <<< "$ssh_config")"

echo '[2] Межсетевой экран'
ufw_status=$(sudo env LC_ALL=C ufw status verbose) || ufw_status=''
check 'Межсетевой экран активен' active "$(awk '$1 == "Status:" {print $2}' <<< "$ufw_status")"
check 'Входящий трафик по умолчанию запрещён' deny "$(awk '
    $1 == "Default:" {
        for (i = 3; i <= NF; i++) {
            if ($i ~ /^\(incoming\),?$/) print $(i - 1)
        }
    }
' <<< "$ufw_status")"

echo '[3] Учётные записи'
awk -F: '$3 >= 1000 && $3 < 65534 {printf "         %s (uid=%s)\n", $1, $3}' /etc/passwd

printf 'Пройдено: %d, не пройдено: %d\n' "$PASS" "$FAIL"
[[ $FAIL -eq 0 ]]

#!/usr/bin/env bash
set -euo pipefail

if [[ $# -gt 1 || ( $# -eq 1 && $1 != "--dry-run" ) ]]; then
    echo "Использование: scripts/deploy.sh [--dry-run]" >&2
    exit 1
fi

cd "$(dirname "$0")/.."

if [[ ! -f site/index.html ]]; then
    echo "Файл site/index.html не найден." >&2
    exit 1
fi

changes=$(git status --porcelain --untracked-files=normal)
if [[ -n "$changes" ]]; then
    echo "Сначала сохрани изменения в коммите." >&2
    exit 1
fi

rsync -avz --delete --chmod=u=rwX,go=rX \
    -e 'ssh -o BatchMode=yes -o ConnectTimeout=5' \
    "$@" site/ devops:/var/www/devops-site/ || exit 1

if [[ ${1:-} == "--dry-run" ]]; then
    exit 0
fi

if ! curl -fsS --max-time 15 --cacert "$HOME/devops.crt" https://devops.local/ -o /dev/null; then
    echo "Файлы доставлены, но сайт не прошёл проверку HTTPS." >&2
    exit 1
fi

echo "Доставлен коммит $(git rev-parse --short HEAD)."

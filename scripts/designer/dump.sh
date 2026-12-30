#!/usr/bin/env bash
# Один и тот же сценарий для 1c-nest и установки из архива. В stdout только JSON.
set -euo pipefail

src=${1:?каталог конфигурации}
version=${2:?сборка платформы}
ibcmd=${IBCMD:-ibcmd}
ibsrv=${IBSRV:-ibsrv}

if [[ -n ${ONEC_VERSION:-} && $ONEC_VERSION != "$version" ]]; then
    echo "В образе $ONEC_VERSION, ожидалась $version" >&2
    exit 1
fi

work=$(mktemp -d)
pid=
# shellcheck disable=SC2329 # обработчик EXIT
cleanup() {
    if [[ -n $pid ]]; then
        for signal in INT TERM KILL; do
            kill -s "$signal" "$pid" 2>/dev/null || break
            timeout 10 tail --pid="$pid" -f /dev/null && break
        done
        wait "$pid" 2>/dev/null || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT
mkdir "$work/ib" "$work/data"

# Часть старых версий требует --data уже при создании базы.
data=()
if ! timeout 300 "$ibcmd" infobase create --db-path="$work/ib" >/dev/null 2>&1; then
    data=("--data=$work/data")
    timeout 300 "$ibcmd" infobase create "${data[@]}" --db-path="$work/ib" >&2
fi
timeout 300 "$ibcmd" infobase config import "${data[@]}" --db-path="$work/ib" "$src" 2>&1 | tail -5 >&2
timeout 300 "$ibcmd" infobase config apply "${data[@]}" --db-path="$work/ib" --force 2>&1 | tail -5 >&2

env --default-signal=INT "$ibsrv" --db-path="$work/ib" --data="$work/data" \
    --port=8314 --config="$src/publication.yaml" >"$work/ibsrv.log" 2>&1 &
pid=$!
for _ in {1..30}; do
    kill -0 "$pid" 2>/dev/null || break
    if curl -s -m 3 http://127.0.0.1:8314/ >/dev/null; then
        status=$(curl -sS -m 120 --connect-timeout 10 -o "$work/schemas.json" -w '%{http_code}' \
            http://127.0.0.1:8314/hs/xsd/dump) || break
        echo "HTTP /hs/xsd/dump: $status" >&2
        if [[ $status == 200 && -s $work/schemas.json ]]; then
            cat "$work/schemas.json"
            exit 0
        fi
        break
    fi
    sleep 2
done
tail -30 "$work/ibsrv.log" >&2
exit 1

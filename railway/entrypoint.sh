#!/bin/bash
# Railway start script for Paraph: check the variables and the volume, wait for Postgres, then
# run Paraph as its own user. Paraph exits on any setting it doesn't like, so anything that
# would restart in a loop shows a page saying what to fix instead, and the deploy stays up.
set -uo pipefail
log() { echo "railway: $*"; }
data=/data
err=/tmp/paraph-error
child= page=

stop_page() {
	[ -n "$page" ] || return 0
	kill "$page" 2>/dev/null
	wait "$page" 2>/dev/null
	page=
}
finish() {
	stop_page
	if [ -n "$child" ]; then
		kill -TERM "$child" 2>/dev/null
		# Paraph saves the open documents and closes its connections before it exits.
		wait "$child"
		exit $?
	fi
	exit 0
}
trap finish TERM INT

# show TITLE BODY (plain text): serve the page in the background.
show() {
	stop_page
	log "$1. $2"
	# env -i: this process needs none of the service's secrets.
	setpriv --reuid=65534 --regid=65534 --clear-groups env -i PATH="$PATH" PORT="$PORT" \
		railway-notice "$1" "$2" &
	page=$!
}
# stop TITLE BODY: stay on the page until a variable changes, which redeploys the service.
stop() {
	show "$1" "$2"
	while :; do wait "$page"; sleep 5 & wait $!; show "$1" "$2"; done
}

case "${PORT:-}" in
'' | *[!0-9]*) PORT=8080 ;;
esac
export PORT

# Paraph refuses to start when a number or a yes/no variable is there but empty.
for v in $(compgen -e | grep '^PARAPH__'); do
	[ -n "${!v//[[:space:]]/}" ] || unset "$v"
done
is_true() { [[ ${1,,} =~ ^[[:space:]]*(true|1|yes)[[:space:]]*$ ]]; }

# Neither belongs on a public site: one gives every visitor the owner's rights, the other
# lets anyone in as a guest and replaces the database at every start.
if is_true "${PARAPH__AUTH__DEV_OPEN_ACCESS:-}"; then
	stop "Remove PARAPH__AUTH__DEV_OPEN_ACCESS" "It would give every visitor the owner's rights without signing in. It is for trying Paraph on your own computer. Remove the variable."
fi
if is_true "${PARAPH__DEMO__ENABLED:-}"; then
	stop "Remove PARAPH__DEMO__ENABLED" "Demo mode deletes the documents in the database at every start and lets anyone in as a guest. Remove the variable."
fi

url=${PARAPH__APP__PUBLIC_URL:-}
url=${url%/}
if ! [[ $url =~ ^https://[A-Za-z0-9.-]+\.[A-Za-z0-9-]+(:[0-9]+)?$ ]]; then
	stop "Fix PARAPH__APP__PUBLIC_URL" "PARAPH__APP__PUBLIC_URL must be the address people open, with https:// and no path, like https://docs.example.com. It is now \"${PARAPH__APP__PUBLIC_URL:-}\". The template sets it to https://\${{RAILWAY_PUBLIC_DOMAIN}}; if it already says that, give this service a public domain under Settings, Networking."
fi
export PARAPH__APP__PUBLIC_URL=$url

if [ -z "${PARAPH__OIDC__ISSUER_URL:-}" ] || [ -n "${PARAPH__AUTH__LOCAL_ADMIN_EMAIL:-}${PARAPH__AUTH__LOCAL_ADMIN_PASSWORD:-}" ]; then
	if ! is_true "${PARAPH__AUTH__DISABLE_LOCAL:-}"; then
		password=${PARAPH__AUTH__LOCAL_ADMIN_PASSWORD:-}
		if ! [[ ${PARAPH__AUTH__LOCAL_ADMIN_EMAIL:-} =~ ^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$ ]]; then
			stop "Fix PARAPH__AUTH__LOCAL_ADMIN_EMAIL" "PARAPH__AUTH__LOCAL_ADMIN_EMAIL must be an email address: you sign in with it. It is now \"${PARAPH__AUTH__LOCAL_ADMIN_EMAIL:-}\"."
		fi
		if [ ${#password} -lt 12 ]; then
			stop "Set PARAPH__AUTH__LOCAL_ADMIN_PASSWORD" "PARAPH__AUTH__LOCAL_ADMIN_PASSWORD is the administrator's password, and the sign-in page is on the public internet: use at least 12 characters. The template generates one."
		fi
	fi
fi
if is_true "${PARAPH__METRICS__ENABLED:-}" && [ -z "${PARAPH__METRICS__BEARER_TOKEN:-}" ]; then
	stop "Set PARAPH__METRICS__BEARER_TOKEN" "With PARAPH__METRICS__ENABLED on and no token, anyone can read /metrics. Set PARAPH__METRICS__BEARER_TOKEN to a random value, or remove PARAPH__METRICS__ENABLED."
fi

# With Postgres only the images people paste are on the volume, so a missing one goes unnoticed
# until the next deploy deletes them.
if [ -n "${RAILWAY_ENVIRONMENT:-}" ] && [ "${VOLUME_CHECK:-true}" != false ] \
	&& ! awk -v d="$data" '$2 == d { found = 1 } END { exit !found }' /proc/self/mounts; then
	stop "Attach a volume at $data" "Paraph keeps the images people add to documents in $data/attachments, and this service has no volume there, so the next deploy would delete them. Right-click the service on the Railway canvas, choose Attach volume, set the mount path to $data and redeploy. (VOLUME_CHECK=false skips this check.)"
fi
export PARAPH__STORAGE__DATA_DIR=${PARAPH__STORAGE__DATA_DIR:-$data/attachments}
mkdir -p "$PARAPH__STORAGE__DATA_DIR"
chown 10001:10001 "$data"
find "$PARAPH__STORAGE__DATA_DIR" ! -user 10001 -exec chown -h 10001:10001 {} +

db=${PARAPH__DB__URL:-}
if ! [[ $db =~ ^(postgres|postgresql)://[^/[:space:]]+@[^/@[:space:]]+/[^?[:space:]]+ || $db =~ ^sqlite: ]]; then
	stop "Fix PARAPH__DB__URL" "PARAPH__DB__URL must look like postgres://user:password@host:5432/paraph. The template builds it from the Postgres service's variables with \${{Postgres...}} references; put those back."
fi
host= port=
if [[ $db =~ ^postgres ]]; then
	host=${db#*://}
	host=${host%%/*}
	host=${host##*@}
	port=5432
	[[ $host =~ ^(.+):([0-9]+)$ ]] && host=${BASH_REMATCH[1]} port=${BASH_REMATCH[2]}
fi
# Is anything listening there? Tried before the page gives up the port, so it stays up meanwhile.
reachable() {
	[ -z "$host" ] || timeout 5 bash -c 'exec 3<>"/dev/tcp/$1/$2"' _ "$host" "$port" 2>/dev/null
}

# Paraph limits sign-in attempts per address. Railway's edge sets X-Real-IP to the visitor's and
# replaces any value the visitor sent, but X-Forwarded-For ends with the edge's own changing public
# address. Paraph reads X-Real-IP once it trusts every hop; otherwise all visitors would share
# the edge's address, and one stranger's guesses would lock everyone out.
export PARAPH__SERVER__TRUSTED_PROXIES=${PARAPH__SERVER__TRUSTED_PROXIES:-0.0.0.0/0,::/0}
export PARAPH__SERVER__LISTEN=0.0.0.0:$PORT
# Loro, the library under the editor, logs its block sizes on every save of a long document, enough
# lines for Railway to drop real messages.
export RUST_LOG=${RUST_LOG:-info,loro_internal=warn}
# The limit that keeps glibc from holding on to memory for every CPU of the host.
export MALLOC_ARENA_MAX=${MALLOC_ARENA_MAX:-2} HOME=/tmp

started=$SECONDS
tries=0
again() { # again MESSAGE: Postgres isn't ready; wait a little, and say so on a page if it lasts
	tries=$((tries + 1))
	if [ $((tries % 20)) = 1 ]; then log "waiting for Postgres: $1"; fi
	if [ -z "$page" ] && [ $((SECONDS - started)) -ge 90 ]; then
		show "Waiting for Postgres" "Paraph can't use its database yet: $1. Check that the Postgres service is running and that PARAPH__DB__URL points to it. Paraph starts by itself once it answers."
	fi
	sleep $((SECONDS - started < 90 ? 2 : 15)) &
	wait $!
}
while :; do
	if ! reachable; then
		again "nothing answers at $host:$port"
		continue
	fi
	stop_page
	rm -f "$err"
	began=$SECONDS
	setpriv --reuid=10001 --regid=10001 --clear-groups paraph serve > >(
		trap '' TERM INT
		exec env -i PATH="$PATH" ERR="$err" railway-log
	) &
	child=$!
	wait "$child"
	code=$?
	child=
	sleep 1
	# Stopped, killed or failed after it had been running: let Railway restart it.
	if [ $code = 0 ] || [ ! -s "$err" ] || [ $((SECONDS - began)) -ge 60 ]; then exit $code; fi
	reason=$(sed 's/\\"/"/g' "$err" | cut -c1-600)
	case "$reason" in
	*"password authentication failed"* | *"does not exist"*)
		stop "Postgres refused the sign-in" "Postgres at $host answered: $reason. Check PARAPH__DB__URL against the Postgres service's variables. Postgres sets its user, password and database on the first boot only; changing the variables later doesn't change them there."
		;;
	*connect* | *starting\ up* | *DATABASE_BUSY* | *"in use"*) again "$reason" ;;
	*) stop "Paraph can't start" "Paraph says: $reason" ;;
	esac
done

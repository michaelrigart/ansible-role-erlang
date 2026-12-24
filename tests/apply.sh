#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

log=/tmp/play.log

fail() {
  echo "FAILED: $*" >&2
  exit 1
}

play() {
  status=0
  /tmp/venv/bin/ansible-playbook -i tests/inventory tests/test.yml "$@" >"$log" 2>&1 || status=$?
  cat "$log"
  if grep -qF '[DEPRECATION WARNING]' "$log"; then
    fail 'the run printed a deprecation warning'
  fi
  return "$status"
}

unchanged() {
  play "$@" || fail 'a repeated run failed'
  grep -q 'changed=0 ' "$log" || fail 'a repeated run changed something'
}

rejects() {
  message=$1
  shift
  if play "$@"; then
    fail "accepted: $*"
  fi
  grep -qF "$message" "$log" || fail "no message '$message' for: $*"
}

rejects_repository() {
  rejects 'erlang_ppa_repo must read' -e "{\"erlang_ppa_repo\": \"$1\"}"
}

comes_from_origin() {
  apt-cache policy erlang-base | grep -A1 '^ \*\*\* ' | grep -qF "//$EXPECTED_ORIGIN/" ||
    fail "erlang-base did not come from $EXPECTED_ORIGIN"
}

if command -v apt-get >/dev/null; then
  apt=true
  python=python3
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -qq -y python3-apt python3-venv ca-certificates >/dev/null
else
  apt=false
  python=python3.12
  dnf install -q -y python3.12 >/dev/null
fi

"$python" -m venv /tmp/venv
/tmp/venv/bin/pip install -q --disable-pip-version-check "$(grep '^ansible-core==' tests/requirements.txt)"

play --list-tasks --tags package || fail 'the role does not parse'
for family in Debian RedHat; do
  grep -qF "$family | install packages" "$log" || fail "--tags package skips the $family packages"
done

if $apt && [ $# -eq 0 ]; then
  source='https://example.org/apt trixie'
  rejects_repository 'ppa:rabbitmq/rabbitmq-erlang'
  rejects_repository "deb [trusted=yes] $source main"
  rejects_repository "deb [arch=amd64][trusted=yes] $source main"
  rejects_repository "deb [arch=,] $source main"
  rejects_repository 'deb nonsense trixie main'
  rejects_repository "deb $source"
  rejects_repository "deb $source main # note"
  rejects_repository "deb $source main\\ndeb $source contrib"
  rejects 'erlang_ppa_key_id is no longer supported' \
    -e "{\"erlang_ppa_repo\": \"deb $source main\", \"erlang_ppa_key_id\": \"A14F4FCA\"}"
  [ ! -e /etc/apt/sources.list.d/erlang.sources ] || fail 'a rejected repository was written'
fi

play "$@" || fail 'the role failed'
unchanged "$@"

if $apt && [ $# -eq 0 ]; then
  unchanged -e '{"erlang_ppa_repo": null, "erlang_ppa_key": null, "erlang_ppa_key_id": "A14F4FCA"}'
fi

if [ -n "${EXPECTED_ORIGIN:-}" ]; then
  comes_from_origin
  apt-get purge -qq -y erlang-base >/dev/null
  rm /var/lib/apt/lists/"$EXPECTED_ORIGIN"_*
  play "$@" -e '{"erlang_packages": ["erlang-base"]}' || fail 'the role failed after an interrupted run'
  comes_from_origin
fi

erl -noshell -eval 'io:format("OTP ~s~n", [erlang:system_info(otp_release)]), halt().' ||
  fail 'erl does not start'
echo PASSED

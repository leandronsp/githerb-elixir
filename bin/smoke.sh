#!/usr/bin/env bash
# End to end against a running githerb: sign up in the browser, register a key,
# create a repository, then push and pull with the real git binary.
set -uo pipefail

WEB=${WEB:-http://localhost:4000}
SSH_HOST=${SSH_HOST:-localhost}
SSH_PORT=${SSH_PORT:-2222}
NODE=${NODE:-githerb@githerb}
COOKIE=${COOKIE:-githerb}
WORK=$(mktemp -d)
STAMP=$(date +%s)
LOGIN="smoke$STAMP"
EMAIL="$LOGIN@example.com"
REPO="site"

PASSED=0
FAILED=0
REPORT=()
STARTED=$(date +%s)

trap 'rm -rf "$WORK"' EXIT

step() {
  local name=$1 detail=${2:-}
  local began=$SECONDS
  shift 2 2>/dev/null || shift
  if "$@" >"$WORK/out" 2>&1; then
    REPORT+=("$(printf '  %-28s ok    %2ss  %s' "$name" "$((SECONDS - began))" "$detail")")
    PASSED=$((PASSED + 1))
  else
    REPORT+=("$(printf '  %-28s FAIL  %2ss  %s' "$name" "$((SECONDS - began))" "$(tail -3 "$WORK/out" | tr '\n' ' ')")")
    FAILED=$((FAILED + 1))
  fi
}

browser() { agent-browser "$@" >/dev/null 2>&1; }

# Setting .value directly does not tell LiveView anything, and a headless click
# on a phx-disable-with button does not always submit. Drive both through the
# DOM API the browser itself uses.
jsq() { printf '%s' "$1" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))'; }

js_fill() {
  agent-browser eval "(() => {
    const el = document.querySelector($(jsq "$1"));
    if (!el) return 'missing';
    const proto = el.tagName === 'TEXTAREA' ? HTMLTextAreaElement : HTMLInputElement;
    Object.getOwnPropertyDescriptor(proto.prototype, 'value').set.call(el, $(jsq "$2"));
    el.dispatchEvent(new Event('input', { bubbles: true }));
    return 'ok';
  })()" 2>/dev/null | grep -q ok
}

js_submit() {
  agent-browser eval "(() => {
    const form = document.querySelector($(jsq "$1"));
    if (!form) return 'missing';
    const selector = $(jsq "${2:-}");
    const button = selector ? form.querySelector(selector) : null;
    form.requestSubmit(button || undefined);
    return 'ok';
  })()" 2>/dev/null | grep -q ok
}

path_is() { [ "$(agent-browser eval "location.pathname" 2>/dev/null | tr -d '"')" = "$1" ]; }

body_has() { agent-browser eval "document.body.innerText" 2>/dev/null | grep -q "$1"; }

remote() { echo "ssh://git@$SSH_HOST:$SSH_PORT/$LOGIN/$REPO.git"; }

git_as() {
  local key=$1
  shift
  GIT_SSH_COMMAND="ssh -i $key -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR" \
    GIT_TERMINAL_PROMPT=0 git "$@"
}

## 1. the account

do_register() {
  # Start from a signed-out browser, or /users/register just redirects.
  agent-browser cookies clear >/dev/null 2>&1
  browser open "$WEB/users/register" || return 1
  js_fill "#user_login" "$LOGIN" || return 1
  js_fill "#user_email" "$EMAIL" || return 1
  js_submit "#registration_form" || return 1
  sleep 2
  path_is "/users/log-in"
}

magic_link() {
  docker compose exec -T app elixir --sname smoke$STAMP --cookie "$COOKIE" -e "
    Node.connect(:'$NODE')
    mails = :erpc.call(:'$NODE', Swoosh.Adapters.Local.Storage.Memory, :all, [])
    body = mails |> Enum.map(& &1.text_body) |> Enum.join(\"\n\")
    case Regex.run(~r{http://[^\\s]+/users/log-in/[A-Za-z0-9_-]+}, body) do
      [url] -> IO.puts(url)
      _ -> System.halt(1)
    end
  " 2>/dev/null | tr -d '\r' | tail -1
}

do_confirm() {
  local url
  url=$(magic_link)
  [ -n "$url" ] || return 1
  echo "$url" > "$WORK/link"
  browser open "$url" || return 1
  sleep 2
  # The confirmation LiveView posts the form through phx-trigger-action, which
  # is what actually sets the session cookie.
  js_submit "#confirmation_form" "button[name='user[remember_me]']" || return 1
  sleep 3
  browser open "$WEB/repositories" || return 1
  path_is "/repositories"
}

## 2. the key

do_keygen() { ssh-keygen -q -t ed25519 -f "$WORK/id" -N "" -C "$LOGIN@smoke"; }

do_add_key() {
  browser open "$WEB/settings/keys" || return 1
  js_fill "#ssh_key_body" "$(cat "$WORK/id.pub")" || return 1
  js_submit "#new_key" || return 1
  sleep 2
  body_has "SHA256:"
}

## 3. the repository

do_create_repo() {
  browser open "$WEB/repositories" || return 1
  js_fill "#repository_name" "$REPO" || return 1
  js_submit "#new_repository" || return 1
  sleep 2
  body_has "$LOGIN/$REPO"
}

## 4. git

do_push() {
  mkdir -p "$WORK/work" && cd "$WORK/work" || return 1
  git init -q -b main && echo hello > a.txt && git add a.txt &&
    git -c user.email=smoke@githerb -c user.name=smoke commit -qm first || return 1
  git_as "$WORK/id" push -q "$(remote)" main
}

do_clone() {
  git_as "$WORK/id" clone -q "$(remote)" "$WORK/clone" || return 1
  [ "$(cat "$WORK/clone/a.txt")" = "hello" ]
}

do_pull() {
  cd "$WORK/work" || return 1
  echo again > b.txt && git add b.txt &&
    git -c user.email=smoke@githerb -c user.name=smoke commit -qm second || return 1
  git_as "$WORK/id" push -q "$(remote)" main || return 1
  cd "$WORK/clone" || return 1
  git_as "$WORK/id" pull -q || return 1
  [ -f "$WORK/clone/b.txt" ]
}

do_refuse_stranger() {
  ssh-keygen -q -t ed25519 -f "$WORK/stranger" -N "" -C stranger || return 1
  ! git_as "$WORK/stranger" ls-remote "$(remote)" >/dev/null 2>&1
}

command -v agent-browser >/dev/null || { echo "smoke needs agent-browser on PATH"; exit 1; }

echo
echo "githerb smoke  ·  $WEB  ·  ssh $SSH_HOST:$SSH_PORT"
echo

step "sign up"                 "$LOGIN"        do_register
step "confirm by magic link"   ""              do_confirm
step "generate a keypair"      ""              do_keygen
step "register the ssh key"    ""              do_add_key
step "create the repository"   "$LOGIN/$REPO"  do_create_repo
step "push main"               ""              do_push
step "clone it back"           ""              do_clone
step "second push, then pull"  ""              do_pull
step "refuse unregistered key" ""              do_refuse_stranger

printf '%s\n' "${REPORT[@]}"
echo
if [ "$FAILED" -eq 0 ]; then
  echo "  $PASSED passed in $((  $(date +%s) - STARTED ))s"
  exit 0
else
  echo "  $PASSED passed, $FAILED failed in $(( $(date +%s) - STARTED ))s"
  exit 1
fi

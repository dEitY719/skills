#!/bin/sh
# register_runner.sh -- Steps 1-4 of devenv:runner-setup: register a
# Docker-container self-hosted GitHub Actions runner for one repo on a host
# reached over SSH, then prove it came online.
#
# Usage:
#   register_runner.sh [--env internal|public] [--repo owner/name]
#                      [--label name] [--host alias] [--plan]
#   register_runner.sh --self-test
#
# Steps (the duplicate check runs before the token is minted, so a refusal
# never leaves a live credential behind):
#   1  resolve repo (--repo, else `git remote get-url origin`), label, host
#   2  SSH: refuse when a container named <repo-name>-runner already exists
#   3  gh api: mint a registration token (GHES: GH_HOST=<ghes host>)
#   4  SSH: (public) build the minimal image if absent, start the container,
#      then poll the runners API until it is online with its labels
#
# The two envs start different images under different contracts:
#   public    this script's own image, run through an entrypoint override
#             that runs config.sh/run.sh in /actions-runner with RUNNER_* env
#             and --labels (self-hosted,Linux,X64,<label>).
#   internal  the site image run as is: its own entrypoint
#             (/home/runner/start.sh) registers from REPO, NAME and REG_TOKEN
#             with the default labels only, so --label is rejected (exit 2).
#
# --plan prints the resolved key=value facts and stops: no SSH, no API call.
#
# The token never reaches the ssh or docker run command line: the remote
# script travels on `ssh <host> sh -s` stdin, and the container reads it from
# its environment. Inside the container the public entrypoint passes it to
# config.sh --token, and the internal image's start.sh likely does the same.
#
# Every site-specific value is an env override with a documented default
# (references/internal.md, references/public.md):
#   RUNNER_GHES_HOST       internal API host            (github.samsungds.net;
#                          the image itself always registers against
#                          INTERNAL_IMAGE_HOST, so --plan warns on a mismatch)
#   RUNNER_INTERNAL_IMAGE_HOST  host the internal image registers against
#                          (github.samsungds.net; change it with the image)
#   RUNNER_INTERNAL_HOST   internal default SSH alias   (ssai-ops)
#   RUNNER_INTERNAL_IMAGE  internal image               (skills_runner:26.09)
#   RUNNER_PROXY           internal http(s)_proxy       (http://12.26.204.100:8080)
#   RUNNER_NO_PROXY        internal no_proxy            (localhost,127.0.0.1,<ghes>,.<ghes parent domain>)
#   RUNNER_PUBLIC_IMAGE    public image tag             (runner-setup-public:22.04)
#   RUNNER_VERSION         actions/runner release       (2.328.0)
#   RUNNER_EXTRA_CA        public: CA file on the runner host baked into the
#                          built image, for TLS-intercepting proxies (unset)
#   RUNNER_VERIFY_TIMEOUT  seconds to wait for online   (90)
#
# exit 0  runner online with its labels (or --plan printed)
# exit 1  a step failed (message names it)
# exit 2  usage error
# exit 3  container already exists -- refused, nothing changed
#
# Called explicitly, never sourced. POSIX sh only.

set -u

usage() {
    cat <<'EOF'
devenv:runner-setup -- self-hosted runner registration

Usage:
  register_runner.sh [--env internal|public] [--repo owner/name]
                     [--label name] [--host alias] [--plan]
  register_runner.sh --self-test
EOF
}

say() { printf '%s\n' "$@"; }
err() { printf '[FAIL] devenv:runner-setup %s\n' "$*" >&2; }

# The host baked into the internal image's start.sh: it builds its runner URL
# from REPO on this host, whatever RUNNER_GHES_HOST says.
INTERNAL_IMAGE_HOST=${RUNNER_INTERNAL_IMAGE_HOST:-github.samsungds.net}
INTERNAL_LABELS=self-hosted,Linux,X64

# q <value> -- single-quote for a POSIX shell.
q() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

# parse_remote <url> -- print "<host> <owner/name>" for scp-style, ssh:// and
# https:// remotes; nothing for anything else.
parse_remote() {
    printf '%s\n' "$1" | sed -n \
        -e 's#^[a-z+]*://\([^@/]*@\)\{0,1\}\([^/:]*\)\(:[0-9]*\)\{0,1\}/\([^/]*/[^/]*\)$#\2 \4#p' \
        -e 's#^\([^@/]*@\)\{0,1\}\([^/:]*\):\([^/]*/[^/]*\)$#\2 \3#p' |
        sed 's#\.git$##; s#/$##' | head -n 1
}

# resolve -- fill every fact from flags + env + git. Returns 2 on bad input.
resolve() {
    case "$ENV" in
        internal)
            [ -z "$LABEL" ] || { err "--label is public only: the internal image registers with the default labels $INTERNAL_LABELS"; return 2; }
            API_HOST=${RUNNER_GHES_HOST:-$INTERNAL_IMAGE_HOST}
            HOST=${HOST:-${RUNNER_INTERNAL_HOST:-ssai-ops}}
            IMAGE=${RUNNER_INTERNAL_IMAGE:-skills_runner:26.09}
            BUILD=0 EXTRA_CA=''
            PROXY=${RUNNER_PROXY:-http://12.26.204.100:8080}
            np=localhost,127.0.0.1,$API_HOST,.${API_HOST#*.}
            # The container talks to the image's host, which must bypass the proxy too.
            [ "$API_HOST" = "$INTERNAL_IMAGE_HOST" ] || np=$np,$INTERNAL_IMAGE_HOST
            NO_PROXY_V=${RUNNER_NO_PROXY:-$np}
            ;;
        public)
            API_HOST=github.com
            [ -n "$HOST" ] || { err "--host is required with --env public"; return 2; }
            IMAGE=${RUNNER_PUBLIC_IMAGE:-runner-setup-public:22.04}
            BUILD=1 PROXY='' NO_PROXY_V=''
            EXTRA_CA=${RUNNER_EXTRA_CA:-}
            ;;
        *) err "--env must be internal or public (got '$ENV')"; return 2 ;;
    esac
    REMOTE_HOST=''
    if [ -z "$REPO" ]; then
        url=$(git remote get-url origin 2>/dev/null) || url=''
        parsed=$(parse_remote "$url")
        [ -n "$parsed" ] || { err "cannot detect repo from origin ('$url'); pass --repo owner/name"; return 2; }
        REMOTE_HOST=${parsed% *} REPO=${parsed#* }
    fi
    case "$REPO" in */*/*|*' '*) false ;; ?*/?*) ;; *) false ;; esac ||
        { err "--repo must be owner/name (got '$REPO')"; return 2; }
    NAME=${REPO#*/}
    CONTAINER=$NAME-runner
    if [ "$ENV" = internal ]; then
        EXPECT=$INTERNAL_LABELS
        URL=https://$INTERNAL_IMAGE_HOST/$REPO
    else
        LABEL=${LABEL:-$NAME-build}
        EXPECT=$LABEL
        URL=https://$API_HOST/$REPO
    fi
}

facts() {
    say "env=$ENV" "repo=$REPO" "api_host=$API_HOST" "host=$HOST"
    if [ "$ENV" = internal ]; then say "labels=$EXPECT"; else say "label=$LABEL"; fi
    say "container=$CONTAINER" "image=$IMAGE" "build_image=$BUILD" "runner_url=$URL"
    if [ "$ENV" = internal ] && [ "$API_HOST" != "$INTERNAL_IMAGE_HOST" ]; then
        say "warn=RUNNER_GHES_HOST $API_HOST differs from $INTERNAL_IMAGE_HOST, the host the internal image registers to"
    fi
    [ "$ENV" = internal ] &&
        say "note=REG_TOKEN stays in the container env (docker inspect, job steps unless start.sh unsets it) until it expires"
    [ -n "$PROXY" ] && say "proxy=$PROXY" "no_proxy=$NO_PROXY_V"
    [ -n "$EXTRA_CA" ] && say "extra_ca=$EXTRA_CA"
    if [ -n "$REMOTE_HOST" ] && [ "$REMOTE_HOST" != "$API_HOST" ]; then
        say "warn=origin host $REMOTE_HOST differs from api_host $API_HOST (wrong --env?)"
    fi
    return 0
}

# remote_script <token> -- the script `ssh <host> sh -s` runs.
remote_script() {
    printf 'IMAGE=%s CONTAINER=%s BUILD=%s RUNNER_VERSION=%s\n' \
        "$(q "$IMAGE")" "$(q "$CONTAINER")" "$BUILD" "$(q "${RUNNER_VERSION:-2.328.0}")"
    printf 'RUNNER_NAME=%s RUNNER_TOKEN=%s REPO_SLUG=%s\n' "$(q "$CONTAINER")" "$(q "$1")" "$(q "$REPO")"
    # Only the public entrypoint reads these; the internal image never sees them.
    [ "$BUILD" = 1 ] && printf 'RUNNER_URL=%s RUNNER_LABELS=%s\n' "$(q "$URL")" "$(q "$LABEL")"
    printf 'PROXY=%s NO_PROXY_V=%s EXTRA_CA=%s\n' "$(q "$PROXY")" "$(q "$NO_PROXY_V")" "$(q "$EXTRA_CA")"
    cat <<'REMOTE'
set -eu
# With an extra CA, always build: an image cached from before the CA was set
# would silently lack it. Docker's layer cache keeps an unchanged CA cheap.
if [ "$BUILD" = 1 ] && { [ -n "$EXTRA_CA" ] || ! docker image inspect "$IMAGE" >/dev/null 2>&1; }; then
    # A context dir, not a stdin Dockerfile: COPY needs one. ca/ stays empty
    # unless RUNNER_EXTRA_CA names the CA of a TLS-intercepting proxy.
    ctx=$(mktemp -d)
    trap 'rm -rf "$ctx"' EXIT
    mkdir "$ctx/ca"
    [ -z "$EXTRA_CA" ] || cp "$EXTRA_CA" "$ctx/ca/extra-ca.crt"
    cat > "$ctx/Dockerfile" <<'DOCKERFILE'
FROM ubuntu:22.04
ARG RUNNER_VERSION
ENV DEBIAN_FRONTEND=noninteractive
COPY ca/ /usr/local/share/ca-certificates/
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git \
 && update-ca-certificates \
 && mkdir /actions-runner && cd /actions-runner \
 && curl -fsSL "https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz" | tar xz \
 && ./bin/installdependencies.sh \
 && rm -rf /var/lib/apt/lists/* \
 && useradd -m runner && chown -R runner /actions-runner
# Node (JavaScript actions) ignores the OS store unless pointed at it.
ENV NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt
USER runner
DOCKERFILE
    docker build -q -t "$IMAGE" --build-arg RUNNER_VERSION="$RUNNER_VERSION" "$ctx"
fi
if [ "$BUILD" = 1 ]; then
    export RUNNER_URL RUNNER_NAME RUNNER_LABELS RUNNER_TOKEN
    set -- -e RUNNER_URL -e RUNNER_NAME -e RUNNER_LABELS -e RUNNER_TOKEN
else
    # The internal image's own entrypoint registers from these three. The
    # token stays readable in `docker inspect` on the host (references/internal.md).
    REPO=$REPO_SLUG NAME=$RUNNER_NAME REG_TOKEN=$RUNNER_TOKEN
    export REPO NAME REG_TOKEN
    set -- -e REPO -e NAME -e REG_TOKEN
fi
if [ -n "$PROXY" ]; then
    export http_proxy="$PROXY" https_proxy="$PROXY" HTTP_PROXY="$PROXY" HTTPS_PROXY="$PROXY"
    export no_proxy="$NO_PROXY_V" NO_PROXY="$NO_PROXY_V"
    set -- "$@" -e http_proxy -e https_proxy -e HTTP_PROXY -e HTTPS_PROXY -e no_proxy -e NO_PROXY
fi
[ "$BUILD" = 1 ] || exec docker run -d --name "$CONTAINER" --restart always "$@" "$IMAGE"
# config.sh only on first start: a restart reuses .runner, the token has expired.
# /actions-runner is fixed by the Dockerfile above; run.sh never sees the token.
docker run -d --name "$CONTAINER" --restart unless-stopped "$@" \
    --entrypoint /bin/sh "$IMAGE" -c 'cd /actions-runner && { [ -f .runner ] || ./config.sh --unattended --replace --url "$RUNNER_URL" --token "$RUNNER_TOKEN" --name "$RUNNER_NAME" --labels "$RUNNER_LABELS" --work _work; } && unset RUNNER_TOKEN && exec ./run.sh'
REMOTE
}

register() {
    ENV=internal REPO='' LABEL='' HOST='' PLAN=0
    while [ $# -gt 0 ]; do
        case "$1" in
            --env|--repo|--label|--host)
                [ $# -ge 2 ] || { usage >&2; return 2; }
                case "$1" in --env) ENV=$2 ;; --repo) REPO=$2 ;; --label) LABEL=$2 ;; --host) HOST=$2 ;; esac
                shift ;;
            --plan) PLAN=1 ;;
            *) usage >&2; return 2 ;;
        esac
        shift
    done
    resolve || return $?
    facts
    [ "$PLAN" -eq 1 ] && return 0

    say "[..] step 2: duplicate check on $HOST"
    names=$(ssh -o BatchMode=yes "$HOST" "docker ps -a --format '{{.Names}}'") ||
        { err "ssh $HOST docker ps failed (host alias / docker access?)"; return 1; }
    if printf '%s\n' "$names" | grep -qx "$CONTAINER"; then
        err "container $CONTAINER already exists on $HOST -- remove it first: ssh $HOST docker rm -f $CONTAINER"
        return 3
    fi
    # Checked before the token is minted, like the duplicate check above.
    if [ -n "$EXTRA_CA" ] && ! ssh -o BatchMode=yes "$HOST" "test -r $(q "$EXTRA_CA")"; then
        err "RUNNER_EXTRA_CA $EXTRA_CA is not a readable file on $HOST"
        return 1
    fi

    say "[..] step 3: registration token from $API_HOST"
    if ! token=$(GH_HOST=$API_HOST gh api -X POST "repos/$REPO/actions/runners/registration-token" --jq .token 2>&1) ||
        [ -z "$token" ]; then
        err "registration token: $token"
        [ "$ENV" = internal ] && say "hint: GHES needs GH_ENTERPRISE_TOKEN + GH_HOST=$API_HOST, and no_proxy must cover $API_HOST (references/internal.md)" >&2
        return 1
    fi

    say "[..] step 4: start $CONTAINER from $IMAGE"
    remote_script "$token" | ssh -o BatchMode=yes "$HOST" sh -s ||
        { err "docker run on $HOST failed"; return 1; }

    left=${RUNNER_VERIFY_TIMEOUT:-90}
    while :; do
        got=$(GH_HOST=$API_HOST gh api "repos/$REPO/actions/runners" \
            --jq ".runners[] | select(.name == \"$CONTAINER\") | .status + \" \" + ([.labels[].name] | join(\",\"))" 2>/dev/null) || got=''
        status=${got%% *} labels=${got#* } missing=''
        # Split on commas only: a label may contain spaces.
        set -f; IFS=,   # no globbing: a label may hold * ? [
        for l in $EXPECT; do
            case ",$labels," in *",$l,"*) ;; *) missing=$missing${missing:+,}$l ;; esac
        done
        unset IFS; set +f
        if [ "$status" = online ] && [ -z "$missing" ]; then
            say "status=online" "labels=$labels"
            say "[OK] devenv:runner-setup runner $CONTAINER online on $HOST for $REPO (labels=$EXPECT)"
            return 0
        fi
        [ "$left" -le 0 ] && break
        sleep 5; left=$((left - 5))
    done
    err "runner $CONTAINER not online with labels $EXPECT (missing: ${missing:-none}; last: '${got:-absent}') -- ssh $HOST docker logs $CONTAINER"
    return 1
}

self_test() {
    tmp=$(mktemp -d) || return 1
    trap 'rm -rf "$tmp"' EXIT INT TERM
    fail=0
    # ck <label> -- judge the exit status of the command right before it.
    ck() { if [ $? -eq 0 ]; then printf 'ok    %s\n' "$1"; else printf 'FAIL  %s\n' "$1"; fail=1; fi; }

    [ "$(parse_remote git@github.com:o/r.git)" = "github.com o/r" ]; ck "remote: scp style"
    [ "$(parse_remote https://ghe.example.com/o/r)" = "ghe.example.com o/r" ]; ck "remote: https"
    [ "$(parse_remote ssh://git@ghe.example.com:2222/o/r.git)" = "ghe.example.com o/r" ]; ck "remote: ssh:// with port"
    [ -z "$(parse_remote /local/path)" ]; ck "remote: local path rejected"
    [ "$(eval "printf %s $(q "a'b \$c")")" = "a'b \$c" ]; ck "q round-trips quotes and dollars"

    out=$(register --plan --repo o/myrepo 2>&1)
    printf '%s\n' "$out" | grep -qx 'labels=self-hosted,Linux,X64' &&
        printf '%s\n' "$out" | grep -qx 'runner_url=https://github.samsungds.net/o/myrepo' &&
        ! printf '%s\n' "$out" | grep -q '^warn=' &&
        printf '%s\n' "$out" | grep -qx 'container=myrepo-runner' &&
        printf '%s\n' "$out" | grep -qx 'host=ssai-ops' &&
        printf '%s\n' "$out" | grep -qx 'no_proxy=localhost,127.0.0.1,github.samsungds.net,.samsungds.net'
    ck "plan: internal defaults"
    register --plan --env public --repo o/r > /dev/null 2>&1; [ $? -eq 2 ]; ck "public without --host exits 2"
    register --plan --env bogus --repo o/r > /dev/null 2>&1; [ $? -eq 2 ]; ck "bad --env exits 2"
    out=$(register --plan --repo o/r --label x 2>&1); [ $? -eq 2 ] && printf '%s\n' "$out" | grep -q 'public only'
    ck "internal: --label exits 2"
    out=$(RUNNER_GHES_HOST=ghe.example.com register --plan --repo o/r 2>&1)
    printf '%s\n' "$out" | grep -qx 'runner_url=https://github.samsungds.net/o/r' &&
        printf '%s\n' "$out" | grep -q '^warn=RUNNER_GHES_HOST ghe.example.com differs from github.samsungds.net' &&
        printf '%s\n' "$out" | grep -qx 'no_proxy=localhost,127.0.0.1,ghe.example.com,.example.com,github.samsungds.net'
    ck "plan: internal host override warns, image host kept"
    register --plan --repo nope > /dev/null 2>&1; [ $? -eq 2 ]; ck "bad --repo exits 2"
    out=$(register --plan --env public --host box --repo o/r --label x 2>&1)
    printf '%s\n' "$out" | grep -qx 'label=x' && ! printf '%s\n' "$out" | grep -q '^proxy='; ck "plan: public, no proxy"

    # End to end against stub ssh/gh on PATH.
    mkdir "$tmp/bin"
    cat > "$tmp/bin/ssh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$STUB/ssh.argv"
case "$*" in
    *"docker ps"*) cat "$STUB/names" 2>/dev/null || true ;;
    *"test -r"*) [ -f "$STUB/ca_ok" ] ;;
    *"sh -s") cat > "$STUB/remote.sh" ;;
esac
EOF
    cat > "$tmp/bin/gh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$STUB/gh.argv"
case "$*" in
    *registration-token*) echo SECRET-TKN ;;
    *runners*) cat "$STUB/runners" 2>/dev/null || echo "online self-hosted,Linux,X64,r-build" ;;
esac
EOF
    chmod +x "$tmp/bin/ssh" "$tmp/bin/gh"
    out=$(STUB=$tmp PATH="$tmp/bin:$PATH" register --env public --host box --repo o/r 2>&1); rc=$?
    [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -q '^\[OK\]'; ck "e2e: registers and verifies online"
    ! grep -q SECRET-TKN "$tmp/ssh.argv"; ck "e2e: token never on an ssh command line"
    grep -q "RUNNER_TOKEN='SECRET-TKN'" "$tmp/remote.sh" && sh -n "$tmp/remote.sh"; ck "e2e: remote script carries token and parses"
    cat > "$tmp/bin/docker" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$STUB/docker.argv"
case "$1" in
    image) [ ! -f "$STUB/noimage" ]; exit ;;
    run) printf '%s|%s|%s\n' "${REPO:-}" "${NAME:-}" "${REG_TOKEN:-}" > "$STUB/docker.env" ;;
    build) for a; do ctx=$a; done
        ls "$ctx/ca" > "$STUB/ctx.ca"; cp "$ctx/Dockerfile" "$STUB/Dockerfile" ;;
esac
EOF
    chmod +x "$tmp/bin/docker"
    STUB=$tmp PATH="$tmp/bin:$PATH" sh "$tmp/remote.sh" &&
        grep -q '^run -d --name r-runner' "$tmp/docker.argv" && ! grep -q RUNASROOT "$tmp/docker.argv"
    ck "e2e: public container runs without RUNNER_ALLOW_RUNASROOT"
    # shellcheck disable=SC2016 # the -c script is compared literally
    want='run -d --name r-runner --restart unless-stopped -e RUNNER_URL -e RUNNER_NAME -e RUNNER_LABELS -e RUNNER_TOKEN --entrypoint /bin/sh runner-setup-public:22.04 -c cd /actions-runner && { [ -f .runner ] || ./config.sh --unattended --replace --url "$RUNNER_URL" --token "$RUNNER_TOKEN" --name "$RUNNER_NAME" --labels "$RUNNER_LABELS" --work _work; } && unset RUNNER_TOKEN && exec ./run.sh'
    [ "$(grep '^run ' "$tmp/docker.argv")" = "$want" ]; ck "e2e: public docker run argv exact"

    # Internal: the site image runs through its own entrypoint.
    rm -f "$tmp/ssh.argv" "$tmp/docker.argv" "$tmp/remote.sh"
    out=$(STUB=$tmp PATH="$tmp/bin:$PATH" register --repo o/r 2>&1); rc=$?
    [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -q '^\[OK\].*labels=self-hosted,Linux,X64'
    ck "internal e2e: registers and verifies online with default labels"
    ! grep -q SECRET-TKN "$tmp/ssh.argv" && grep -q "RUNNER_TOKEN='SECRET-TKN'" "$tmp/remote.sh" &&
        ! grep -q 'RUNNER_LABELS=' "$tmp/remote.sh"
    ck "internal e2e: token only on ssh stdin"
    STUB=$tmp PATH="$tmp/bin:$PATH" sh "$tmp/remote.sh" &&
        [ "$(grep '^run ' "$tmp/docker.argv")" = 'run -d --name r-runner --restart always -e REPO -e NAME -e REG_TOKEN -e http_proxy -e https_proxy -e HTTP_PROXY -e HTTPS_PROXY -e no_proxy -e NO_PROXY skills_runner:26.09' ] &&
        [ "$(cat "$tmp/docker.env")" = 'o/r|r-runner|SECRET-TKN' ] &&
        ! grep -q '^build' "$tmp/docker.argv"
    ck "internal e2e: image run as is with REPO/NAME/REG_TOKEN, --restart always"
    printf 'online self-hosted,Linux,r-build\n' > "$tmp/runners"
    out=$(STUB=$tmp RUNNER_VERIFY_TIMEOUT=0 PATH="$tmp/bin:$PATH" register --repo o/r 2>&1); rc=$?
    [ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -q 'not online with labels self-hosted,Linux,X64 (missing: X64;'
    ck "internal e2e: runner without X64 fails verification"
    printf 'online self-hosted,Linux,X64,gpu box\n' > "$tmp/runners"
    STUB=$tmp RUNNER_VERIFY_TIMEOUT=0 PATH="$tmp/bin:$PATH" register --env public --host box --repo o/r --label 'gpu box' > /dev/null 2>&1
    ck "e2e: a label with a space verifies"
    rm -f "$tmp/runners" "$tmp/docker.argv"
    printf 'other\nr-runner\n' > "$tmp/names"
    STUB=$tmp PATH="$tmp/bin:$PATH" register --env public --host box --repo o/r > /dev/null 2>&1; [ $? -eq 3 ]
    ck "e2e: existing container refused with exit 3"

    # RUNNER_EXTRA_CA: a proxy CA baked into the public image (#39).
    out=$(RUNNER_EXTRA_CA=/ca.crt register --plan --env public --host box --repo o/r 2>&1)
    printf '%s\n' "$out" | grep -qx 'extra_ca=/ca.crt'; ck "plan: public shows extra_ca"
    out=$(RUNNER_EXTRA_CA=/ca.crt register --plan --repo o/r 2>&1)
    ! printf '%s\n' "$out" | grep -q '^extra_ca='; ck "plan: internal ignores RUNNER_EXTRA_CA"
    rm -f "$tmp/names" "$tmp/gh.argv"
    STUB=$tmp PATH="$tmp/bin:$PATH" RUNNER_EXTRA_CA=/missing.crt \
        register --env public --host box --repo o/r > /dev/null 2>&1; [ $? -eq 1 ] &&
        ! grep -q registration-token "$tmp/gh.argv" 2>/dev/null
    ck "e2e: unreadable RUNNER_EXTRA_CA fails before the token"
    printf 'CERT\n' > "$tmp/ca.crt"; : > "$tmp/ca_ok"
    STUB=$tmp PATH="$tmp/bin:$PATH" RUNNER_EXTRA_CA=$tmp/ca.crt \
        register --env public --host box --repo o/r > /dev/null 2>&1; ck "e2e: registers with RUNNER_EXTRA_CA"
    : > "$tmp/noimage"
    STUB=$tmp PATH="$tmp/bin:$PATH" sh "$tmp/remote.sh" &&
        [ "$(cat "$tmp/ctx.ca")" = extra-ca.crt ] &&
        grep -q '^COPY ca/ /usr/local/share/ca-certificates/' "$tmp/Dockerfile" &&
        grep -q 'update-ca-certificates' "$tmp/Dockerfile" &&
        grep -q '^ENV NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt' "$tmp/Dockerfile"
    ck "e2e: build context carries the CA and trusts it (OS and Node)"
    rm -f "$tmp/noimage" "$tmp/ctx.ca"
    STUB=$tmp PATH="$tmp/bin:$PATH" sh "$tmp/remote.sh" && [ "$(cat "$tmp/ctx.ca")" = extra-ca.crt ]
    ck "e2e: RUNNER_EXTRA_CA rebuilds over a cached image"
    rm -f "$tmp/ca_ok" "$tmp/ctx.ca"; : > "$tmp/noimage"
    STUB=$tmp PATH="$tmp/bin:$PATH" register --env public --host box --repo o/r > /dev/null 2>&1 &&
        STUB=$tmp PATH="$tmp/bin:$PATH" sh "$tmp/remote.sh" && [ -f "$tmp/ctx.ca" ] && [ ! -s "$tmp/ctx.ca" ]
    ck "e2e: default build context has no extra CA"

    [ "$fail" -eq 0 ] && printf 'ok    register_runner.sh self-test passed\n'
    return "$fail"
}

case "${1:-}" in
    -h|--help|help) usage; exit 0 ;;
    --self-test) self_test; exit $? ;;
esac

register "$@"

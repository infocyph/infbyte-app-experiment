#!/usr/bin/env bash
set -Eeuo pipefail
source "$GITHUB_WORKSPACE/qa/workloads/fixture-container-evidence.sh"
cd "$PROJECT"
export LAB_QUORUM_ROOT="$(mktemp -d "$RUNNER_TEMP/amqp-quorum.XXXXXXXX")"
worker=""
cleanup() {
  if [[ -n "$worker" ]]; then kill "$worker" 2>/dev/null || :; wait "$worker" 2>/dev/null || :; fi
  for n in 1 2 3; do
    if [[ "$(docker inspect -f '{{.State.Running}}' "lab-q$n" 2>/dev/null)" == true ]]; then
      timeout 10 docker exec -u rabbitmq "lab-q$n" rabbitmqctl -q list_queues name leader members online messages_ready messages_unacknowledged consumers --formatter json > "$EVIDENCE/quorum-final-$n.json" 2>&1 || :
    fi
    fixture_container_evidence "lab-q$n" || :
    docker rm -f "lab-q$n" >/dev/null 2>&1 || :
  done
  docker network rm lab-quorum >/dev/null 2>&1 || :
  rm -rf "$LAB_QUORUM_ROOT"
}
trap cleanup EXIT
docker network create lab-quorum >/dev/null
cookie="$(openssl rand -hex 24)"
for n in 1 2 3; do
  docker run -d --name "lab-q$n" --hostname "lab-q$n" --network lab-quorum \
    -p "127.0.0.1:$((15671+n)):5672" -e RABBITMQ_ERLANG_COOKIE="$cookie" \
    -e RABBITMQ_DEFAULT_USER=experiment -e RABBITMQ_DEFAULT_PASS=fixture-only-password \
    --entrypoint sh rabbitmq:4 -ec '
      umask 077
      install -o rabbitmq -g rabbitmq -m 0400 /dev/null /var/lib/rabbitmq/.erlang.cookie
      printf "%s" "$RABBITMQ_ERLANG_COOKIE" > /var/lib/rabbitmq/.erlang.cookie
      unset RABBITMQ_ERLANG_COOKIE
      exec docker-entrypoint.sh rabbitmq-server
    ' >/dev/null
  fixture_rabbit_ready "lab-q$n" "$((15671+n))" 90
  if [[ "$n" != 1 ]]; then
    docker exec -u rabbitmq "lab-q$n" rabbitmqctl stop_app
    docker exec -u rabbitmq "lab-q$n" rabbitmqctl reset
    docker exec -u rabbitmq "lab-q$n" rabbitmqctl join_cluster rabbit@lab-q1
    docker exec -u rabbitmq "lab-q$n" rabbitmqctl start_app
  fi
done
docker exec -u rabbitmq lab-q1 rabbitmqctl cluster_status > "$EVIDENCE/quorum-cluster.txt"
composer require php-amqplib/php-amqplib --no-interaction --prefer-dist --no-progress
composer check-platform-reqs --no-dev
composer show --format=json > "$EVIDENCE/packages.json"
probe="$GITHUB_WORKSPACE/qa/workloads/ecosystem.php"
# Do not begin recovery until the broker independently confirms that all
# twelve original publications are available and the old reservation is gone.
await_seed_requeue() {
  local node="$1"
  for attempt in {1..60}; do
    if timeout 5 docker exec -u rabbitmq "$node" rabbitmqctl -q list_queues name leader members online messages_ready messages_unacknowledged consumers --formatter json > "$EVIDENCE/quorum-before-recovery.json" 2>&1 \
      && php -r '$queues=json_decode(file_get_contents($argv[1]),true,flags:JSON_THROW_ON_ERROR);foreach($queues as $q){if($q["name"]==="quorum-contract" && count($q["online"])===2 && (int)$q["messages_ready"]===12 && (int)$q["messages_unacknowledged"]===0)exit(0);}exit(1);' "$EVIDENCE/quorum-before-recovery.json"; then
      cat "$EVIDENCE/quorum-before-recovery.json"
      return
    fi
    sleep 1
  done
  cat "$EVIDENCE/quorum-before-recovery.json" >&2
  echo 'Independent broker did not return all twelve confirmed messages after reservation owner exit.' >&2
  return 1
}

timeout 180s php "$probe" amqp-quorum-seed > "$EVIDENCE/quorum-seed.log" 2>&1 &
worker=$!
for attempt in {1..600}; do
  [[ -f "$LAB_QUORUM_ROOT/seeded" ]] && break
  kill -0 "$worker"
  sleep 0.1
done
test -f "$LAB_QUORUM_ROOT/seeded"
docker exec -u rabbitmq lab-q1 rabbitmqctl -q list_queues name leader members online --formatter json > "$EVIDENCE/quorum-before.json"
fault_queue=quorum-contract
if [[ "$SCENARIO" == ecosystem-amqp-quorum-minority-*-publish ]]; then fault_queue=quorum-publication; fi
leader="$(php -r '$a=json_decode(file_get_contents($argv[1]),true,flags:JSON_THROW_ON_ERROR);foreach($a as $q){if($q["name"]===$argv[2]&&count($q["members"])===3&&count($q["online"])===3){echo $q["leader"];exit;}}exit(1);' "$EVIDENCE/quorum-before.json" "$fault_queue")"
case "$leader" in rabbit@lab-q1|rabbit@lab-q2|rabbit@lab-q3) ;; *) exit 1 ;; esac
target="${leader#rabbit@}"
case "$SCENARIO" in
  ecosystem-amqp-quorum-minority-leader-*|ecosystem-amqp-quorum-minority-follower-*)
    survivor="$target"
    if [[ "$SCENARIO" == ecosystem-amqp-quorum-minority-follower-* ]]; then
      for n in 1 2 3; do if [[ "lab-q$n" != "$target" ]]; then survivor="lab-q$n"; break; fi; done
    fi
    stopped=()
    for n in 1 2 3; do
      if [[ "lab-q$n" == "$survivor" ]]; then export LAB_QUORUM_PORT="$((15671+n))"; else stopped+=("lab-q$n"); docker kill "lab-q$n" >/dev/null; fi
    done
    touch "$LAB_QUORUM_ROOT/member-stopped"
    wait "$worker"
    worker=""
    for node in "${stopped[@]}"; do test "$(docker inspect -f '{{.State.Running}}' "$node")" = false; done
    docker exec -u rabbitmq "$survivor" rabbitmq-diagnostics -q check_running
    docker exec -u rabbitmq "$survivor" rabbitmq-diagnostics -q check_port_connectivity
    timeout 45s php "$probe" amqp-quorum-minority "${SCENARIO##*-}" 2>&1 | tee "$EVIDENCE/quorum-minority.log"
    docker start "${stopped[0]}" >/dev/null
    ready=0
    for attempt in {1..90}; do
      if docker exec -u rabbitmq "$survivor" rabbitmqctl -q list_queues name leader members online --formatter json > "$EVIDENCE/quorum-restored.json" 2>/dev/null \
        && php -r '$a=json_decode(file_get_contents($argv[1]),true,flags:JSON_THROW_ON_ERROR); $wanted=array_unique(["quorum-contract",$argv[2]]);foreach($a as $q){if(count($q["members"])===3&&count($q["online"])===2&&is_string($q["leader"])&&$q["leader"]!==""&&in_array($q["leader"],$q["online"],true)){$wanted=array_diff($wanted,[$q["name"]]);}}exit($wanted===[]?0:1);' "$EVIDENCE/quorum-restored.json" "$fault_queue"; then ready=1; break; fi
      sleep 1
    done
    test "$ready" = 1
    test "$(docker inspect -f '{{.State.Running}}' "${stopped[1]}")" = false
    await_seed_requeue "$survivor"
    timeout 90s php "$probe" amqp-quorum-verify | tee "$EVIDENCE/quorum-recovery.log"
    if [[ "$SCENARIO" == *-publish ]]; then
      timeout 90s php "$probe" amqp-quorum-minority-retry | tee "$EVIDENCE/quorum-publication-recovery.log"
    fi
    exit 0 ;;
esac
if [[ "$SCENARIO" == ecosystem-amqp-quorum-follower ]]; then
  for n in 1 2 3; do if [[ "lab-q$n" != "$target" ]]; then target="lab-q$n"; break; fi; done
fi
docker kill "$target" >/dev/null
touch "$LAB_QUORUM_ROOT/member-stopped"
wait "$worker"
worker=""
for n in 1 2 3; do
  if [[ "lab-q$n" != "$target" ]]; then survivor="lab-q$n"; export LAB_QUORUM_PORT="$((15671+n))"; break; fi
done
ready=0
for attempt in {1..60}; do
  if docker exec -u rabbitmq "$survivor" rabbitmqctl -q list_queues name leader members online --formatter json > "$EVIDENCE/quorum-after.json" 2>/dev/null \
    && php -r '$a=json_decode(file_get_contents($argv[1]),true,flags:JSON_THROW_ON_ERROR);foreach($a as $q){if($q["name"]==="quorum-contract"&&count($q["online"])===2&&$q["leader"]!=="rabbit@".$argv[2]&&$q["leader"]!==""){exit(0);}}exit(1);' "$EVIDENCE/quorum-after.json" "$target"; then ready=1; break; fi
  sleep 1
done
test "$ready" = 1
await_seed_requeue "$survivor"
timeout 90s php "$probe" amqp-quorum-verify | tee "$EVIDENCE/quorum-recovery.log"

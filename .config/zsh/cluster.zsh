# cluster: manage the local k3s cluster (ported from fish; needs systemd)

cluster() {
  local sub=$1; shift 2>/dev/null
  case $sub in
    start)   __cluster_service start started active ;;
    stop)    __cluster_service stop stopped inactive ;;
    restart) __cluster_service restart restarted active ;;
    enable)  echo "Enabling cluster service...";  sudo systemctl enable k3s ;;
    disable) echo "Disabling cluster service..."; sudo systemctl disable k3s ;;
    status)  sudo systemctl status k3s --no-pager "$@" ;;
    info)    kubectl cluster-info "$@" ;;
    nodes)   kubectl get nodes -o wide "$@" ;;
    pods)    kubectl get pods -A -o wide "$@" ;;
    logs|apply|delete) kubectl $sub "$@" ;;
    help|-h|--help)
      print -l 'usage: cluster <command> [args]' '' \
        'service:  start | stop | restart | enable | disable | status' \
        'kubectl:  info | nodes | pods | logs | apply | delete' ;;
    '') cluster help; return 1 ;;
    *)  echo "cluster: unknown command '$sub'" >&2; cluster help >&2; return 1 ;;
  esac
}

__cluster_service() {
  local action=$1 label=$2 target=$3 timeout=180
  local current=$(systemctl is-active k3s 2>/dev/null)

  [[ $action == start && $current == active ]]  && { echo "Cluster is already running."; return 0; }
  [[ $action == stop && $current == inactive ]] && { echo "Cluster is already stopped."; return 0; }

  # A restart keeps the old invocation ID until systemd starts the new one.
  local previous=
  [[ $action == restart ]] && previous=$(systemctl show k3s --property=InvocationID --value 2>/dev/null)

  case $action in
    start)   echo "Starting cluster..." ;;
    stop)    echo "Stopping cluster..." ;;
    restart) echo "Restarting cluster..." ;;
  esac

  sudo systemctl --no-block $action k3s || { echo "cluster: failed to queue systemctl $action" >&2; return 1; }

  local started=$(date +%s) frame=0 last_key= interactive=0
  [[ -t 1 ]] && interactive=1

  local active sub invocation line elapsed key
  while true; do
    active=unknown sub=unknown invocation=
    for line in "${(@f)$(systemctl show k3s --property=ActiveState --property=SubState --property=InvocationID 2>/dev/null)}"; do
      case $line in
        ActiveState=*)  active=${line#ActiveState=} ;;
        SubState=*)     sub=${line#SubState=} ;;
        InvocationID=*) invocation=${line#InvocationID=} ;;
      esac
    done

    elapsed=$(( $(date +%s) - started ))
    key="$active/$sub"

    if [[ $active == $target ]] && [[ -z $previous || $invocation != $previous ]]; then
      (( interactive )) && printf '\r\033[K'
      printf 'Cluster %s (%s/%s after %ss)\n' $label $active $sub $elapsed
      return 0
    fi

    if [[ $active == failed ]]; then
      (( interactive )) && printf '\r\033[K'
      echo "cluster: k3s entered a failed state while trying to $action" >&2
      __cluster_diagnostics; return 1
    fi

    if (( elapsed >= timeout )); then
      (( interactive )) && printf '\r\033[K'
      printf 'cluster: timed out after %ss trying to %s k3s\n' $elapsed $action >&2
      __cluster_diagnostics; return 1
    fi

    if (( interactive )); then
      printf '\r\033[K  %s %s/%s %ss' "$(__cluster_bar $frame)" $active $sub $elapsed
    elif [[ $key != $last_key ]]; then
      printf '  %s/%s\n' $active $sub
      last_key=$key
    fi

    (( frame++ ))
    sleep 0.2
  done
}

__cluster_bar() {
  local width=24 block=6 pos=$(( $1 % 24 )) bar= i
  for (( i = 0; i < width; i++ )); do
    (( (i - pos + width) % width < block )) && bar+='#' || bar+='-'
  done
  printf '[%s]' $bar
}

__cluster_diagnostics() {
  { echo; echo "Recent service status:"
    sudo systemctl status k3s --no-pager --lines=20
    echo; echo "Recent journal entries:"
    sudo journalctl -u k3s --no-pager --lines=40; } >&2
}

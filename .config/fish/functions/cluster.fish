function cluster --description "Manage the local k3s cluster"
    set -l subcommand "$argv[1]"
    set -l args $argv[2..-1]

    switch "$subcommand"
        case start
            __cluster_service start started active
        case stop
            __cluster_service stop stopped inactive
        case restart
            __cluster_service restart restarted active
        case enable
            echo "Enabling cluster service..."
            sudo systemctl enable k3s
        case disable
            echo "Disabling cluster service..."
            sudo systemctl disable k3s
        case status
            sudo systemctl status k3s --no-pager $args
        case info
            kubectl cluster-info $args
        case nodes
            kubectl get nodes -o wide $args
        case pods
            kubectl get pods -A -o wide $args
        case logs
            kubectl logs $args
        case apply
            kubectl apply $args
        case delete
            kubectl delete $args
        case help -h --help
            printf '%s\n' \
                'usage: cluster <command> [args]' \
                '' \
                'service:  start | stop | restart | enable | disable | status' \
                'kubectl:  info | nodes | pods | logs | apply | delete'
        case ''
            cluster help
            return 1
        case '*'
            echo "cluster: unknown command '$subcommand'" >&2
            cluster help >&2
            return 1
    end
end

function __cluster_service --description 'Run a k3s systemd action and show progress'
    set -l action $argv[1]
    set -l label $argv[2]
    set -l target $argv[3]
    set -l timeout 180

    set -l current (systemctl is-active k3s 2>/dev/null)

    if test "$action" = start; and test "$current" = active
        echo "Cluster is already running."
        return 0
    end
    if test "$action" = stop; and test "$current" = inactive
        echo "Cluster is already stopped."
        return 0
    end

    # A restart keeps the old invocation ID until systemd starts the new one.
    set -l previous ''
    if test "$action" = restart
        set previous (systemctl show k3s --property=InvocationID --value 2>/dev/null)
    end

    switch $action
        case start
            echo "Starting cluster..."
        case stop
            echo "Stopping cluster..."
        case restart
            echo "Restarting cluster..."
    end

    sudo systemctl --no-block $action k3s
    or begin
        echo "cluster: failed to queue systemctl $action" >&2
        return 1
    end

    set -l started (date +%s)
    set -l frame 0
    set -l last_key ''
    set -l interactive 0
    isatty stdout; and set interactive 1

    while true
        set -l active unknown
        set -l sub unknown
        set -l invocation ''

        for line in (systemctl show k3s \
                --property=ActiveState \
                --property=SubState \
                --property=InvocationID 2>/dev/null)
            switch $line
                case 'ActiveState=*'
                    set active (string replace 'ActiveState=' '' -- $line)
                case 'SubState=*'
                    set sub (string replace 'SubState=' '' -- $line)
                case 'InvocationID=*'
                    set invocation (string replace 'InvocationID=' '' -- $line)
            end
        end

        set -l elapsed (math (date +%s) - $started)
        set -l key "$active/$sub"

        if test "$active" = "$target"
            if test -z "$previous"; or test "$invocation" != "$previous"
                test $interactive -eq 1; and printf '\r\033[K'
                printf 'Cluster %s (%s/%s after %ss)\n' $label $active $sub $elapsed
                return 0
            end
        end

        if test "$active" = failed
            test $interactive -eq 1; and printf '\r\033[K'
            echo "cluster: k3s entered a failed state while trying to $action" >&2
            __cluster_diagnostics
            return 1
        end

        if test $elapsed -ge $timeout
            test $interactive -eq 1; and printf '\r\033[K'
            printf 'cluster: timed out after %ss trying to %s k3s\n' $elapsed $action >&2
            __cluster_diagnostics
            return 1
        end

        if test $interactive -eq 1
            printf '\r\033[K  %s %s/%s %ss' (__cluster_bar $frame) $active $sub $elapsed
        else if test "$key" != "$last_key"
            printf '  %s/%s\n' $active $sub
            set last_key $key
        end

        set frame (math "$frame + 1")
        sleep 0.2
    end
end

function __cluster_bar --description 'Render an indeterminate progress bar'
    set -l width 24
    set -l block 6
    set -l pos (math "$argv[1] % $width")
    set -l bar

    for i in (seq 0 (math "$width - 1"))
        set -l offset (math "($i - $pos + $width) % $width")
        if test $offset -lt $block
            set bar "$bar#"
        else
            set bar "$bar-"
        end
    end

    printf '[%s]' $bar
end

function __cluster_diagnostics --description 'Show recent k3s diagnostics'
    echo >&2
    echo "Recent service status:" >&2
    sudo systemctl status k3s --no-pager --lines=20 >&2
    echo >&2
    echo "Recent journal entries:" >&2
    sudo journalctl -u k3s --no-pager --lines=40 >&2
end

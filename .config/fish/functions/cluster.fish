function cluster --description "Manage the local k3s cluster"
    set -l subcommand "$argv[1]"
    set -l args $argv[2..-1]

    switch "$subcommand"
        case start
            sudo systemctl start k3s
        case stop
            sudo systemctl stop k3s
        case restart
            sudo systemctl restart k3s
        case enable
            sudo systemctl enable k3s
        case disable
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

<!-- ai-generated: 100% - recorded by Junie from Prometheus on the isolated three-node ring -->

# Shards per core

The throwaway ring started `n3` with `--smp 2`; `n1` and `n2` remained at one shard. This is the Prometheus API result for:

```promql
group by (instance, shard) (scylla_reactor_utilization)
```

```text
{"status":"success","data":{"resultType":"vector","result":[{"metric":{"instance":"n3:9180","shard":"0"},"value":[1797076951.711,"1"]},{"metric":{"instance":"n3:9180","shard":"1"},"value":[1797076951.711,"1"]},{"metric":{"instance":"n2:9180","shard":"0"},"value":[1797076951.711,"1"]},{"metric":{"instance":"n1:9180","shard":"0"},"value":[1797076951.711,"1"]}]}}
```

There are two distinct shard labels for `n3:9180` and one each for the other nodes, matching the configured core count.
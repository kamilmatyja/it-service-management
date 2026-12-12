---
lab7_ai_draft:
  source: instructor
  verdict: refuted
  slice: practice
  slice_sha256: fd55ad9aaebfb382484d237f4bd49165ab0fcc35b466052f3db4cd7bb586c901
  scylla_yaml_sha256: 5806b13274cf2500f400e389d3280996e4797d7a83131a08925d5a6522f92766
  reason: "instructor.events_by_actor convicted on n1, n2, n3: github-actions[bot], 10792 rows"
lab7_stress:
  image: scylladb/cassandra-stress:3.21.1
  command: "write n=60000 cl=QUORUM -schema replication(strategy=NetworkTopologyStrategy,replication_factor=3) -rate threads=32 fixed=2000/s -node 172.28.70.11 -mode native cql3"
  op_rate: 1963
  p99_ms: 2.1
  p999_ms: 3.6
  max_ms: 6.1
---
<!-- ai-generated: 100% - written by Junie from local checker, ring and load-test output -->

# Lab 7 evidence

## AI draft

I used the explicitly permitted no-AI path: `db/ai-model-proposal.cql` is a byte-for-byte copy of the course's `db/instructor-hot-partition.cql`, with no edits to its CQL or comments. It creates keyspace `instructor` at RF 3 and two GH tables. `events_by_actor` is partitioned only by `actor`, then clustered by `created_at` and `event_id`; `events_by_repo` is partitioned only by `repo` with the same clustering columns. Loading the practice slice wrote 66,249 rows to each table. Before a flush, the local large-partitions query returned zero rows; after the flush the database recorded the bot's actor partition as 10,792 rows on each node. The verdict is therefore `refuted`, based on ScyllaDB's record, not a prediction by an assistant. D-05 permits 12,000 events for one actor, so this unbucketed partition would remain unsafe on the withheld slice. The model I kept retains time and event ID for range reads and uniqueness, but adds `day` and `event_id mod B` to split actor and repository partitions.

```text
$ docker compose -f ring/compose.yml exec n1 cqlsh -e "SELECT keyspace_name, table_name, partition_key, rows, partition_size FROM system.large_partitions WHERE keyspace_name = 'instructor' AND table_name = 'events_by_actor';"

 keyspace_name | table_name      | partition_key       | rows  | partition_size
---------------+-----------------+---------------------+-------+----------------
    instructor | events_by_actor | github-actions[bot] | 10792 |         714677

(1 rows)
```

## Guardrails

The first query was run after loading but before flushing; the second was run after the `guardrails` command flushed all three nodes. It confirms that SSTable writes, not the successful in-memory insert, produce the conviction. The repeated row on each node is each node judging its own replica; `rows` counts the events in that partition, not the number of replica copies.

```text
$ docker compose -f ring/compose.yml exec n1 cqlsh -e "SELECT keyspace_name, table_name, partition_key, rows, partition_size FROM system.large_partitions WHERE keyspace_name = 'instructor' AND table_name = 'events_by_actor';"

 keyspace_name | table_name | partition_key | rows | partition_size
---------------+------------+---------------+------+----------------

(0 rows)

$ ./itsmlab.sh guardrails 7 --keyspace instructor
guardrails 7: 3 nodes flushed (instructor) and read in 6 s
n1 (172.28.70.11): 1 record(s)
  instructor.events_by_actor        large_partitions  partition 'github-actions[bot]' 10792 rows 714677 bytes
n2 (172.28.70.12): 1 record(s)
  instructor.events_by_actor        large_partitions  partition 'github-actions[bot]' 10792 rows 714677 bytes
n3 (172.28.70.13): 1 record(s)
  instructor.events_by_actor        large_partitions  partition 'github-actions[bot]' 10792 rows 714677 bytes
convicted:     instructor.events_by_actor
not convicted: instructor.events_by_repo

$ docker compose -f ring/compose.yml exec n1 cqlsh -e "SELECT keyspace_name, table_name, partition_key, rows, partition_size FROM system.large_partitions WHERE keyspace_name = 'instructor' AND table_name = 'events_by_actor';"

 keyspace_name | table_name      | partition_key       | rows  | partition_size
---------------+-----------------+---------------------+-------+----------------
    instructor | events_by_actor | github-actions[bot] | 10792 |         714677

(1 rows)
```

## Model

The three prepared queries in `db/model.yaml` are:

```text
repo_events:   SELECT event_id FROM gh.events_by_repo WHERE repo = :repo AND day = :day AND bucket IN :buckets AND created_at >= :from_ts AND created_at < :to_ts
actor_events:  SELECT event_id FROM gh.events_by_actor WHERE actor = :actor AND day = :day AND bucket IN :buckets AND created_at >= :from_ts AND created_at < :to_ts
ticket_events: SELECT at, phase FROM gh.events_by_ticket WHERE ticket_id = :ticket_id
```

`events_by_repo` has partition key `(repo, day, bucket)` and clustering columns `(created_at, event_id)`; `events_by_actor` substitutes `actor` for `repo`. Equality on the entity and day plus `IN` over all bucket values addresses the needed partitions, while the clustering timestamp bounds answer a window without filtering. Event ID is the final clustering column, so events at the same second cannot overwrite one another. `events_by_ticket` uses `(ticket_id)` as its partition key and `(at, phase)` for clustering and uniqueness; a ticket has at most four lifecycle instants, so bucketing that table would add fan-out without reducing a large partition.

The sizing uses withheld-slice limits, not the smaller practice sample. With `B=4`, a repository's 1,500 events average `1500/4 = 375` rows per partition; the binomial spread is about `sqrt(1500 × 1/4 × 3/4) = 16.8`, so a +5σ reference is about 459, roughly 541 below the 1,000-row threshold. With `B=32`, an actor's 12,000 events average `12000/32 = 375`; spread is about `sqrt(12000 × 1/32 × 31/32) = 19.1`, and +5σ is about 471, roughly 529 below threshold. These spreads describe near-uniform event-ID remainders, not a deterministic bound for arbitrary IDs; the GH Archive IDs distribute across these moduli. `day` does not split a 15-minute slice, which is within one UTC day, but prevents one actor/repository partition growing across days. The read pays for 4 or 32 partitions per query. In the actual practice slice, the largest actor had 10,792 events but its largest B=32 bucket had 367; the largest repository had 521 events and its largest B=4 bucket had 140. Those measurements corroborate the design but do not replace D-05 sizing.

| table | partition key | clustering columns | B | rows per partition at D-05 bound | against 1,000 |
|---|---|---|---:|---:|---|
| `events_by_repo` | `(repo, day, bucket)` | `(created_at, event_id)` | 4 | 375 average; about 459 at +5σ | about 541 headroom |
| `events_by_actor` | `(actor, day, bucket)` | `(created_at, event_id)` | 32 | 375 average; about 471 at +5σ | about 529 headroom |
| `events_by_ticket` | `(ticket_id)` | `(at, phase)` | — | at most 4 | at least 996 headroom |

## CAP

The first pass stopped n2 and n3, showed `ONE` serving and `QUORUM` refusing, and issued the schema operation once. Its exact server-side refusal is separated here from the later short-window read transcript; the CQL statement was not retried. The later pass repeats the data-plane check with the handout's two-second window and uses `start n2 n3` for recovery.

```text
$ docker compose -f ring/compose.yml exec n1 cqlsh --request-timeout=90 -e "CREATE TABLE gh.cap_probe (id int PRIMARY KEY);"
<stdin>:1:NoHostAvailable: ('Unable to complete the operation against any hosts', {<Host: 172.28.70.11:9042 datacenter1>: <Error from server: code=0000 [Server error] message="group [f808e710-f622-11f1-b6bd-965c2a4d6e38] raft operation [read_barrier] timed out, there is no raft quorum, total voters count 3, alive voters count 1, dead voters [e4f1f644-2b6b-4cd8-937f-24e1f1bdc581,1e9c6e8d-d2e9-4d38-99e3-0a333ce806d8]">})
```

```text
$ docker compose -f ring/compose.yml stop n2 n3
Container itsm-lab7-n2-1 Stopped
Container itsm-lab7-n3-1 Stopped

$ docker compose -f ring/compose.yml exec n1 nodetool status
UN 172.28.70.11 10.38 MiB 256    ?    6dac3701-8238-44b4-87d5-94d4ddcf6167 rack1
DN 172.28.70.12 10.38 MiB 256    ?    1e9c6e8d-d2e9-4d38-99e3-0a333ce806d8 rack1
DN 172.28.70.13 10.42 MiB 256    ?    e4f1f644-2b6b-4cd8-937f-24e1f1bdc581 rack1

$ B=$(seq 0 31 | paste -sd, -)
$ Q="SELECT event_id FROM gh.events_by_actor WHERE actor = 'github-actions[bot]' AND day = '2025-01-15' AND bucket IN ($B) AND created_at >= '2025-01-15 15:00:00+0000' AND created_at < '2025-01-15 15:00:02+0000';"
$ docker compose -f ring/compose.yml exec n1 cqlsh -e "CONSISTENCY ONE; $Q"
Consistency level set to ONE.

 event_id
-------------
 45588038818
 45588039013
 45588038824
 45588038153
 45588039114
 45588038539
 45588038155
 45588038220
 45588038284
 45588038670
 45588038096
 45588038448
 45588038097
 45588038325
 45588038902
 45588038776
 45588038808
 45588039128
 45588039065
 45588038682
 45588038655

(21 rows)

$ docker compose -f ring/compose.yml exec n1 cqlsh -e "CONSISTENCY QUORUM; $Q"
<stdin>:1:NoHostAvailable: ('Unable to complete the operation against any hosts', {<Host: 172.28.70.11:9042 datacenter1>: Unavailable('Error from server: code=1000 [Unavailable exception] message="Cannot achieve consistency level for cl QUORUM. Requires 2, alive 1" info={'consistency': 'QUORUM', 'required_replicas': 2, 'alive_replicas': 1}')})
Consistency level set to QUORUM.

$ docker compose -f ring/compose.yml start n2 n3
Container itsm-lab7-n3-1 Started
Container itsm-lab7-n2-1 Started
$ sleep 10 && docker compose -f ring/compose.yml exec n1 nodetool status
UN 172.28.70.11 10.38 MiB 256    ?    6dac3701-8238-44b4-87d5-94d4ddcf6167 rack1
UN 172.28.70.12 24.15 MiB 256    ?    1e9c6e8d-d2e9-4d38-99e3-0a333ce806d8 rack1
UN 172.28.70.13 24.20 MiB 256    ?    e4f1f644-2b6b-4cd8-937f-24e1f1bdc581 rack1

$ docker compose -f ring/compose.yml exec n1 cqlsh -e "SELECT table_name FROM system_schema.tables WHERE keyspace_name = 'gh' AND table_name = 'cap_probe';"
 table_name
------------

(0 rows)
```

`ONE` needs one replica, and n1 still had its local replica, so it returned 21 events. `QUORUM` needs two of the three replicas; only one node was alive, so ScyllaDB refused immediately with `Requires 2, alive 1`. A schema change is control-plane work coordinated by Raft group 0, whose three voters also need a majority; with one live voter its read barrier timed out and the table was not created. This is the server-side Raft response, not a client-side timeout. Restoring n2 and n3 returned the ring to three `UN` nodes.

## Stress

```text
$ docker run --rm --network itsm-lab7_ring scylladb/cassandra-stress:3.21.1 write n=60000 cl=QUORUM -schema 'replication(strategy=NetworkTopologyStrategy,replication_factor=3)' -rate threads=32 fixed=2000/s -node 172.28.70.11 -mode native cql3

Results:
Op rate                   :    1,963 op/s  [WRITE: 1,963 op/s]
Partition rate            :    1,963 pk/s  [WRITE: 1,963 pk/s]
Row rate                  :    1,963 row/s [WRITE: 1,963 row/s]
Latency mean              :    0.5 ms [WRITE: 0.5 ms]
Latency median            :    0.4 ms [WRITE: 0.4 ms]
Latency 95th percentile   :    1.1 ms [WRITE: 1.1 ms]
Latency 99th percentile   :    2.1 ms [WRITE: 2.1 ms]
Latency 99.9th percentile :    3.6 ms [WRITE: 3.6 ms]
Latency max               :    6.1 ms [WRITE: 6.1 ms]
Total partitions          :     60,000 [WRITE: 60,000]
Total errors              :          0 [WRITE: 0]
```

The measured 1,963 op/s is within 10% of the fixed 2,000/s target, with no write errors. p99 is the 99th-percentile latency (2.1 ms), while the maximum is the single slowest operation (6.1 ms); p99.9 at 3.6 ms shows the much smaller tail between those questions. Fixed-rate mode schedules each operation independently and measures from when it should have started, so a slow response does not suppress the next scheduled measurement as it can with a response-paced generator (coordinated omission). `cl=QUORUM` on RF 3 requires acknowledgements from two replicas for each write; the ring had all three nodes available during this run.
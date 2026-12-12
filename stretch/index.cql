-- ai-generated: 100% - written by Junie from the course recipe to expose an indexed materialized view
-- Stretch 3 (DATA-SPEC.md D-23): a secondary index is a materialized view. This table copy demonstrates the same
-- partitioning columns as db/schema.cql. The D-03 tablets keyspace refuses an index on the one-rack ring:
--   "Materialized views and secondary indexes are not supported on the keyspace '...': The keyspace '...' is
--    required to be RF-rack-valid. That condition is violated for DC 'datacenter1': RF=3 vs. rack count=1."
-- so the index goes on a copy of one of your tables in a keyspace with tablets disabled. The checker applies this file
-- on its own ring and looks for the index's view in system_schema.views; keep IF NOT EXISTS, so applying it twice
-- is harmless.
--
--   docker compose -f ring/compose.yml exec n1 cqlsh -e "SELECT keyspace_name, view_name, base_table_name FROM system_schema.views;"
--   docker compose -f ring/compose.yml exec -T n1 cqlsh < stretch/index.cql
--   docker compose -f ring/compose.yml exec n1 cqlsh -e "SELECT keyspace_name, view_name, base_table_name FROM system_schema.views;"

CREATE KEYSPACE IF NOT EXISTS gh_vnodes
  WITH replication = {'class': 'NetworkTopologyStrategy', 'replication_factor': 3}
  AND tablets = {'enabled': false};

CREATE TABLE IF NOT EXISTS gh_vnodes.events_by_repo (
  repo text,
  day date,
  bucket int,
  created_at timestamp,
  event_id text,
  type text,
  actor text,
  org text,
  hour int,
  minute int,
  PRIMARY KEY ((repo, day, bucket), created_at, event_id)
) WITH CLUSTERING ORDER BY (created_at DESC, event_id ASC);

-- Indexing type creates the secondary-index materialized view by event type.
CREATE INDEX IF NOT EXISTS events_by_repo_type_idx ON gh_vnodes.events_by_repo (type);

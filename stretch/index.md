<!-- ai-generated: 100% - written by Junie from live system_schema output on the local ScyllaDB ring -->

# Secondary index view

Before applying `stretch/index.cql`, the local ring reported no materialized views:

```text
 keyspace_name | view_name | base_table_name
---------------+-----------+-----------------

(0 rows)
```

After applying the CQL, `system_schema.views` returned:

```text
 keyspace_name | view_name                      | base_table_name
---------------+--------------------------------+-----------------
     gh_vnodes | events_by_repo_type_idx_index |  events_by_repo

(1 rows)
```

The corresponding `system_schema.columns` query returned:

```text
 column_name | kind          | position | type
-------------+---------------+----------+-----------
      bucket |    clustering |        3 |       int
  created_at |    clustering |        4 | timestamp
         day |    clustering |        2 |      date
    event_id |    clustering |        5 |      text
   idx_token |    clustering |        0 |    bigint
        repo |    clustering |        1 |      text
        type | partition_key |        0 |       text

(7 rows)
```

The view's indexed partition key is `type`; the base table's primary-key columns are carried as clustering columns. This is the storage structure behind the secondary index, rather than a separate lightweight lookup maintained without a table.
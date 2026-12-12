<!-- ai-generated: 100% - recorded by Junie from the local ScyllaDB 2026.4.1 ring and vector-store 1.11.0 -->

# Vector search transcript

The vector index reached `SERVING` with all three sample rows. The query requests the two nearest tickets to an access-heavy query vector.

```sql
SELECT ticket_id, title FROM vec.tickets ORDER BY embedding ANN OF [0.9, 0.1, 0.0] LIMIT 2;
```

```text
 ticket_id | title
-----------+---------------------------------
       T-2 |                Password expired
       T-1 | Cannot log in to the VPN portal

(2 rows)
```
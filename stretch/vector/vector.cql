-- ai-generated: 100% - adapted by Junie from the course example as a three-axis ticket-topic search
-- Stretch 1 (DATA-SPEC.md D-21): each vector dimension represents access, network or hardware relevance.
-- The sample tickets give a small, interpretable dataset for the nearest-neighbour query in transcript.md.
--   docker compose -f ring/compose.yml -f stretch/vector/compose.override.yml exec -T n1 cqlsh < stretch/vector/vector.cql
--
-- A keyspace of D-03's kind (NetworkTopologyStrategy, RF 3, tablets) accepts a vector index - unlike a secondary
-- index (Stretch 3) - and cqlsh prints a warning that it is not RF-rack-valid; that is expected on a one-rack ring.

CREATE KEYSPACE IF NOT EXISTS vec
  WITH replication = {'class': 'NetworkTopologyStrategy', 'replication_factor': 3};

-- One row per sample ticket; the three vector coordinates are its access, network and hardware relevance scores.
-- Hand-made vectors make the nearest-neighbour results interpretable without a separate embedding model.
CREATE TABLE IF NOT EXISTS vec.tickets (
  ticket_id text PRIMARY KEY,
  title text,
  embedding vector<float, 3>             -- axes: access, network, hardware
);

CREATE CUSTOM INDEX IF NOT EXISTS tickets_embedding_idx ON vec.tickets (embedding) USING 'vector_index'
  WITH OPTIONS = {'similarity_function': 'COSINE'};

INSERT INTO vec.tickets (ticket_id, title, embedding) VALUES ('T-1', 'Cannot log in to the VPN portal', [0.7, 0.7, 0.0]);
INSERT INTO vec.tickets (ticket_id, title, embedding) VALUES ('T-2', 'Password expired', [1.0, 0.0, 0.1]);
INSERT INTO vec.tickets (ticket_id, title, embedding) VALUES ('T-3', 'Docking station gives no signal', [0.0, 0.1, 1.0]);

-- Then, once .../api/v1/indexes says "SERVING" with your row count (about a second for a few rows), the query of
-- transcript.md - LIMIT is required, from 1 to 1000:
-- SELECT ticket_id, title FROM vec.tickets ORDER BY embedding ANN OF [0.9, 0.1, 0.0] LIMIT 2;

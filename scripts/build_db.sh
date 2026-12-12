#!/bin/zsh
# Converts the olam source database into Thenga's compact, indexed, read-only database.
# Usage: scripts/build_db.sh [path/to/source.db]
set -euo pipefail
ROOT=${0:A:h:h}
SRC=${1:-$ROOT/../olam/src/database.db}
OUT=$ROOT/Resources/thenga.db
rm -f "$OUT"
sqlite3 "$OUT" <<SQL
PRAGMA page_size = 4096;
ATTACH '$SRC' AS src;
CREATE TABLE words (
  id   INTEGER PRIMARY KEY,
  word TEXT NOT NULL UNIQUE COLLATE NOCASE
);
CREATE TABLE senses (
  word_id INTEGER NOT NULL REFERENCES words(id),
  pos     TEXT    NOT NULL,
  ml      TEXT    NOT NULL
);
-- Headwords: lower-case unless the entry looks like an acronym (e.g. "USA").
INSERT INTO words (word)
  SELECT CASE WHEN length(e) > 1 AND e = upper(e) THEN e ELSE lower(e) END
  FROM (SELECT DISTINCT trim(english) AS e FROM src.dictionary WHERE trim(english) <> '')
  GROUP BY lower(e) ORDER BY lower(e);
INSERT INTO senses (word_id, pos, ml)
  SELECT DISTINCT w.id, trim(d.type, '{} '), trim(d.malayalam)
  FROM src.dictionary d JOIN words w ON w.word = trim(d.english)
  WHERE trim(d.malayalam) <> '';
CREATE INDEX senses_word ON senses(word_id);
CREATE INDEX senses_ml   ON senses(ml);
DETACH src;
ANALYZE;
VACUUM;
SQL
echo "Built $OUT ($(du -h "$OUT" | cut -f1))"

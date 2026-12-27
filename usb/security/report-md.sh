#!/usr/bin/env bash
# Print a supercheck JSON report as Markdown. usage: report-md.sh FILE.json
set -uo pipefail
FILE="${1:?report file}"
SQLITE="${PORTABLE_RUNTIME:-}/bin/sqlite3"
[ -x "$SQLITE" ] || SQLITE=sqlite3
path="$(printf '%s' "$FILE" | sed "s/'/''/g")"
"$SQLITE" -batch -noheader :memory: <<SQL
CREATE TABLE doc AS SELECT CAST(readfile('$path') AS TEXT) AS j;
CREATE TABLE f AS SELECT key AS n, value->>'module' AS module, value->>'severity' AS sev, value->>'title' AS title,
  value->>'detail' AS detail, value->>'status' AS status, value->>'ignored' AS ignored, value->>'first_seen' AS seen,
  COALESCE(value->>'why', '') AS why, COALESCE(value->>'confidence', '') AS sure, COALESCE(value->>'note', '') AS note
  FROM doc, json_each(j, '\$.findings');
CREATE TABLE sev(name, rank);
INSERT INTO sev VALUES ('critical',1),('high',2),('medium',3),('low',4),('info',5);
CREATE VIEW open AS SELECT f.*, COALESCE(rank, 6) AS rank FROM f LEFT JOIN sev ON name = sev WHERE status IN ('new','known','reopened') AND ignored = 0;

SELECT '# ' || (j->>'\$.host[0].hostname') || char(10,10) || (j->>'\$.host[0].os') || ', kernel ' || (j->>'\$.host[0].kernel')
  || char(10) || 'Report from ' || replace(substr(j->>'\$.generated_at', 1, 16), 'T', ' ') || ' UTC' || char(10) FROM doc;
SELECT '**Open findings: ' || COUNT(*) || '** (' || COALESCE(SUM(rank <= 2), 0) || ' high or critical, '
  || COALESCE(SUM(status = 'new'), 0) || ' new)' || char(10) FROM open;

CREATE TABLE ran AS SELECT DISTINCT value->>'module' AS m FROM doc, json_each(j, '\$.runs') WHERE value->>'status' = 'ok';
SELECT CASE WHEN j->>'\$.complete' = 1 THEN 'Every scan completed. Each one only covers what it can detect.' || char(10)
  ELSE '**INCOMPLETE ASSESSMENT:** these scans did not complete, so problems may be missing.' || char(10) END FROM doc WHERE json_type(j, '\$.coverage') = 'array';
SELECT '- **' || (value->>'module') || ': ' || (value->>'status') || '**' || CASE value->>'why' WHEN '' THEN '' ELSE ', not checked: ' || (value->>'why') END
  FROM doc, json_each(j, '\$.coverage') WHERE value->>'status' <> 'completed';
SELECT '' FROM doc WHERE json_type(j, '\$.coverage') = 'array';
-- reports from before coverage was recorded
SELECT 'Not checked on this PC yet, so this is not a complete assessment: ' || group_concat(value, ', ') || char(10)
  FROM json_each('["sysinfo","audit","secrets","agents","personal","net","malware","vuln","traces"]') WHERE value NOT IN (SELECT m FROM ran) AND (SELECT json_type(j, '\$.coverage') FROM doc) IS NULL HAVING COUNT(*) > 0;

SELECT CASE WHEN ROW_NUMBER() OVER (PARTITION BY rank ORDER BY module, n) = 1
    THEN char(10) || '## ' || upper(sev) || ' (' || COUNT(*) OVER (PARTITION BY rank) || ')' || char(10) || char(10) ELSE '' END
  || '### ' || title || char(10) || char(10) || '- ' || module || ', ' || status || ', first seen ' || substr(seen, 1, 10)
  || CASE WHEN COALESCE(detail, '') = '' THEN '' ELSE char(10) || '- ' || replace(replace(trim(detail, '; '), ' ;', char(10) || '- '), ' Fix: ', char(10) || '- **Fix:** ') END
  || CASE why WHEN '' THEN '' ELSE char(10) || '- **Why it matters:** ' || why END || CASE sure WHEN '' THEN '' ELSE char(10) || '- **How sure:** ' || sure END || char(10)
  FROM open ORDER BY rank, module, n;

SELECT char(10) || '## Fixed since earlier scans' || char(10) WHERE EXISTS (SELECT 1 FROM f WHERE status = 'fixed');
SELECT '- ' || title FROM f WHERE status = 'fixed';
SELECT char(10) || '## Ignored by you' || char(10) WHERE EXISTS (SELECT 1 FROM f WHERE ignored = 1);
SELECT '- ' || title || CASE note WHEN '' THEN '' ELSE ' (' || note || ')' END FROM f WHERE ignored = 1;
SELECT char(10) || '## What your AI agents can reach' || char(10,10) || '\`\`\`' || char(10) || (j->>'\$.agent_map[0].map') || '\`\`\`' FROM doc WHERE j->>'\$.agent_map[0].map' IS NOT NULL;
SELECT char(10) || '## Your notes' || char(10) FROM doc WHERE json_array_length(j, '\$.notes') > 0;
SELECT '- ' || substr(value->>'created_at', 1, 10) || ': ' || (value->>'note') FROM doc, json_each(j, '\$.notes');

SELECT char(10) || '## About this PC';
SELECT CASE WHEN ROW_NUMBER() OVER (PARTITION BY value->>'module' ORDER BY key) = 1
    THEN char(10) || '### ' || (value->>'module') || char(10) || char(10) ELSE '' END
  || '- **' || replace(value->>'key', '_', ' ') || ':** ' || replace(trim(COALESCE(value->>'value', ''), '; '), ' ;', char(10) || '  - ')
  FROM doc, json_each(j, '\$.inventory') ORDER BY value->>'module', key;

SELECT char(10) || '## Scans run' || char(10);
SELECT '- ' || replace(substr(value->>'finished_at', 1, 16), 'T', ' ') || ' ' || (value->>'module') || ': ' || (value->>'status')
  || ', ' || (value->>'findings_total') || ' findings, ' || (value->>'findings_new') || ' new'
  FROM doc, json_each(j, '\$.runs');
SQL

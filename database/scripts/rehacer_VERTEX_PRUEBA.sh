#!/bin/bash
# Corre EN EL SERVIDOR desde /root/s3r: restaura VERTEX_PRUEBA vacia (copia de S2 etapa 1), aplica V017-V031,
# todos los procedimientos R__ (varias pasadas por dependencias) y las pruebas S2_A-D, S3_V030_A-B y S3_V031.
set -u
cd /root/s3r
P=$(cat /root/.vertex-sql-sa); DB=VERTEX_PRUEBA
Q(){ /opt/mssql-tools18/bin/sqlcmd -C -S 127.0.0.1 -U sa -P "$P" -b -f 65001 -I "$@" < /dev/null; }
# a UTF-8 sin CR
for f in mig/*.sql proc/*.sql tests/*.sql; do
  if head -c2 "$f" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$f" | sed '1s/^\xEF\xBB\xBF//' > t && mv t "$f"; fi
  sed -i 's/\r$//' "$f"
done
echo "== $(date -u +%FT%TZ) restaurar"
Q -d master -Q "ALTER DATABASE [$DB] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; RESTORE DATABASE [$DB] FROM DISK=N'/var/opt/mssql/backup/VERTEX_PRUEBA-S2-etapa1-vacia.bak' WITH REPLACE; ALTER DATABASE [$DB] SET MULTI_USER;" >/dev/null || { echo FALLO_RESTORE; exit 1; }
for f in $(ls mig/V0*.sql | sort); do b=$(basename $f .sql); v=${b%%__*}; d=${b#*__}; h=$(sha256sum $f | cut -c1-64)
  if ! Q -d $DB -i $f > log_$v.txt 2>&1; then echo "FALLO $v"; tail -15 log_$v.txt; exit 1; fi
  grep -h "^!!" log_$v.txt
  Q -d $DB -Q "IF NOT EXISTS (SELECT 1 FROM dbo.schema_migrations WHERE version='$v') INSERT dbo.schema_migrations(version,description,checksum,execution_ms) VALUES('$v',N'$d','$h',0);" >/dev/null
  echo "OK $v"; done
echo "== procedimientos"
ls proc/*.sql > pend.txt
for pasada in 1 2 3 4; do
  : > falla.txt
  while read f; do Q -d $DB -i $f > /tmp/pp.txt 2>&1 || { echo $f >> falla.txt; cp /tmp/pp.txt "err_$(basename $f).txt"; }; done < pend.txt
  echo "pasada $pasada: $(wc -l < pend.txt) intentados, $(wc -l < falla.txt) fallan"
  [ ! -s falla.txt ] && break; cp falla.txt pend.txt
done
while read f; do echo "PROC_FALLA $f"; grep -m3 "Msg\|Invalid\|Cannot" "err_$(basename $f).txt"; done < falla.txt
echo "== pruebas"
for t in tests/S2_A*.sql tests/S2_B*.sql tests/S2_C*.sql tests/S2_D*.sql tests/S3_V030_*.sql tests/S3_V031_*.sql; do
  Q -d $DB -W -i $t > out_$(basename $t).txt 2>&1; rc=$?
  ok=$(grep -c "^OK\b\|| *1 *|\| OK " out_$(basename $t).txt)
  echo "$(basename $t) rc=$rc"; grep -iE "FALLO|total|Msg [0-9]" out_$(basename $t).txt | head -12
done
echo "== $(date -u +%FT%TZ) fin"

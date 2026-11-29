#!/bin/bash
## Runs `Rscript -e <R code>` from the project folder with its output in <log>, and appends to the
## log the exit status, the wall time and the peak resident memory of the Rscript process and its
## descendants (sampled every 5 s), and exits with Rscript's exit status. Usage, from anywhere:
##   scripts/runMeasured.sh logs/run-2b-B.log 'outputRoot <- "outputs/check-2b-full"; source("global.R"); source("scripts/saveRunObjects.R")'
cd "$(dirname "$0")/.." || exit 1
mkdir -p "$(dirname "$1")" || exit 1
start=$(date +%s)
Rscript -e "$2" > "$1" 2>&1 &
pid=$!
peak=0
while kill -0 $pid 2>/dev/null; do
  pids=$(pstree -p $pid 2>/dev/null | grep -o '([0-9]\+)' | tr -d '()' | paste -sd, -)
  [ -z "$pids" ] && pids=$pid
  rss=$(ps -o rss= -p "$pids" 2>/dev/null | awk '{s+=$1} END {print s+0}')
  [ "$rss" -gt "$peak" ] && peak=$rss
  sleep 5
done
wait $pid; ec=$?
end=$(date +%s)
echo "runMeasured: exit=$ec wall_s=$((end-start)) peakRSS_GB=$(awk -v p=$peak 'BEGIN{printf "%.1f", p/1048576}')" >> "$1"
exit $ec

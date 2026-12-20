#!/bin/bash
# cut-ledger.sh - list every cut of a rendered video with both sides of the cut.
#
#   bash cut-ledger.sh VIDEO OUTDIR [--threshold 0.30] [--times 1.2,3.45,...]
#
# Writes:
#   OUTDIR/cuts.tsv        n, time_s, shot_len_s, level_before_db, level_after_db, flags
#   OUTDIR/pairs/NNN.jpg   last frame before the cut | first frame after it
#   OUTDIR/ledger.md       one row for each cut, with empty "pull" and "sound" cells to fill
#
# Cuts come from ffmpeg scene detection. A code-made film with soft scene changes
# may show none: pass the scene boundaries with --times (seconds, comma separated).
# Needs ffmpeg and ffprobe. Exit 1 on bad input, 2 when no cut is found.
set -u

usage() { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }
[ $# -ge 2 ] || usage
VIDEO=$1; OUT=$2; shift 2
THRESHOLD=0.30; TIMES=""
while [ $# -gt 0 ]; do
  case $1 in
    --threshold) THRESHOLD=$2; shift 2 ;;
    --times) TIMES=$2; shift 2 ;;
    *) usage ;;
  esac
done

command -v ffmpeg >/dev/null && command -v ffprobe >/dev/null || { echo "error: ffmpeg and ffprobe are required" >&2; exit 1; }
[ -f "$VIDEO" ] || { echo "error: no such file: $VIDEO" >&2; exit 1; }

DURATION=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$VIDEO")
FPS=$(ffprobe -v error -select_streams v:0 -show_entries stream=avg_frame_rate -of csv=p=0 "$VIDEO" | awk -F/ '{ if ($2 > 0) printf "%.3f", $1 / $2; else print $1 }')
HAS_AUDIO=$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_type -of csv=p=0 "$VIDEO")
[ -n "$DURATION" ] && [ -n "$FPS" ] || { echo "error: cannot read duration or frame rate of $VIDEO" >&2; exit 1; }

mkdir -p "$OUT/pairs" || exit 1
CUTS="$OUT/cuts.raw"
if [ -n "$TIMES" ]; then
  echo "$TIMES" | tr ',' '\n' | awk 'NF { printf "%.3f\n", $1 }' > "$CUTS"
else
  ffmpeg -v info -i "$VIDEO" -an -vf "select='gt(scene,$THRESHOLD)',showinfo" -f null - 2>&1 \
    | sed -n 's/.*pts_time:\([0-9.]*\).*/\1/p' | awk '{ printf "%.3f\n", $1 }' > "$CUTS"
fi
COUNT=$(wc -l < "$CUTS" | tr -d ' ')
if [ "$COUNT" -eq 0 ]; then
  echo "no cut found at threshold $THRESHOLD. For soft scene changes pass --times, or lower --threshold." >&2
  exit 2
fi

level() { # start seconds, length seconds -> mean volume in dB, or "na"
  [ -n "$HAS_AUDIO" ] || { echo na; return; }
  v=$(ffmpeg -v info -ss "$1" -t "$2" -i "$VIDEO" -vn -af volumedetect -f null - 2>&1 | sed -n 's/.*mean_volume: \([-0-9.]*\) dB.*/\1/p')
  echo "${v:-na}"
}

FRAME=$(awk -v f="$FPS" 'BEGIN { printf "%.4f", 1 / f }')
printf 'n\ttime_s\tshot_len_s\tlevel_before_db\tlevel_after_db\tflags\n' > "$OUT/cuts.tsv"
{
  echo "# Cut ledger: $(basename "$VIDEO")"
  echo
  echo "Duration ${DURATION}s, ${FPS} fps, ${COUNT} cuts. Fill **pull** and **sound at the cut** for every row (see the pull table in SKILL.md). A row with no pull is a swap: fix it or remove the cut."
  echo
  echo "| # | time | shot before | level before / after (dB) | flags | pull | sound at the cut | verdict |"
  echo "|---|---|---|---|---|---|---|---|"
} > "$OUT/ledger.md"

n=0; prev=0
while read -r t; do
  n=$((n + 1)); id=$(printf '%03d' "$n")
  len=$(awk -v a="$t" -v b="$prev" 'BEGIN { printf "%.2f", a - b }')
  before=$(awk -v a="$t" -v f="$FRAME" 'BEGIN { x = a - 2 * f; if (x < 0) x = 0; printf "%.3f", x }')
  after=$(awk -v a="$t" -v f="$FRAME" 'BEGIN { printf "%.3f", a + f }')
  ffmpeg -v error -y -ss "$before" -i "$VIDEO" -ss "$after" -i "$VIDEO" \
    -filter_complex "[0:v]scale=-2:360[a];[1:v]scale=-2:360[b];[a][b]hstack=inputs=2" -frames:v 1 -q:v 4 "$OUT/pairs/$id.jpg" \
    || echo "warning: no pair image for cut $n at ${t}s" >&2
  lb=$(level "$(awk -v a="$t" 'BEGIN { x = a - 0.5; if (x < 0) x = 0; printf "%.3f", x }')" 0.5)
  la=$(level "$t" 0.5)
  flags=""
  awk -v l="$len" 'BEGIN { exit !(l < 0.40) }' && flags="${flags}short-shot "
  if [ "$lb" != na ] && [ "$la" != na ]; then
    awk -v b="$lb" -v a="$la" 'BEGIN { exit !(a < b - 15) }' && flags="${flags}hard-audio-drop "
    awk -v b="$lb" -v a="$la" 'BEGIN { exit !(a > b + 15) }' && flags="${flags}hard-audio-jump "
  fi
  flags=${flags% }
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$n" "$t" "$len" "$lb" "$la" "$flags" >> "$OUT/cuts.tsv"
  echo "| $n | ${t}s | ${len}s | $lb / $la | ${flags:--} | | | |" >> "$OUT/ledger.md"
  prev=$t
done < "$CUTS"

ROWS=$(($(wc -l < "$OUT/cuts.tsv") - 1))
PAIRS=$(find "$OUT/pairs" -name '*.jpg' | wc -l | tr -d ' ')
[ "$ROWS" -eq "$COUNT" ] || { echo "error: expected $COUNT rows, wrote $ROWS" >&2; exit 1; }
{
  echo
  echo "Flags: \`short-shot\` under 0.40 s (check rule 7: is the main shape locked?). \`hard-audio-drop\` or \`hard-audio-jump\`: level changes over 15 dB across the cut (check rules 15 and 16: is it a chosen stop, or a chopped sound?)."
  echo
  echo "Pair images: \`pairs/NNN.jpg\` shows the last frame before the cut on the left and the first frame after it on the right."
} >> "$OUT/ledger.md"
echo "$COUNT cuts, $PAIRS pair images -> $OUT/ledger.md"

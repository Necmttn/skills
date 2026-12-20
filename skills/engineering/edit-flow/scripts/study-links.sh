#!/bin/bash
# study-links.sh - study how an editor made a choice, from tutorial links, by watching with sound.
#
#   bash study-links.sh LINKS.tsv OUTDIR
#
# LINKS.tsv, one row for each link, tab separated:
#   id <TAB> url-or-local-video-path <TAB> second <TAB> focus
#   01 <TAB> https://www.youtube.com/watch?v=pdLEHfkwgV8 <TAB> 43 <TAB> compressing an action
#
# For each row it cuts a 3 minute window (40 s before the second, 140 s after),
# gets a transcript (captions, else whisper.cpp when WHISPER_MODEL is set), and
# asks a model that reads video with sound to write OUTDIR/notes/ID.md.
#
# Needs: yt-dlp, ffmpeg, and a viewer command.
#   STUDY_VIEWER   default: agy --model "Gemini Carbon (Medium)" --print-timeout 900s -p
#                  It runs inside a folder that holds clip.mp4 and transcript.txt
#                  and gets the prompt as its last argument.
#   STUDY_JOBS     links studied at the same time, default 3
#   WHISPER_MODEL  path to a whisper.cpp model, used when a link has no captions
#
# A finished note is not made again. Exit 1 when any link failed; the summary names them.
# Clips over about 15 MB can fail to open in the viewer, so clips are encoded small.
set -u

[ $# -eq 2 ] || { sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }
LINKS=$1; OUT=$2
[ -f "$LINKS" ] || { echo "error: no such file: $LINKS" >&2; exit 1; }
for tool in yt-dlp ffmpeg; do command -v "$tool" >/dev/null || { echo "error: $tool is required" >&2; exit 1; }; done
mkdir -p "$OUT/raw" "$OUT/work" "$OUT/notes" || exit 1
OUT=$(cd "$OUT" && pwd)
JOBS=${STUDY_JOBS:-3}

vtt_to_text() { # VTT -> "[m:ss] text" paragraphs of about 30 s
  awk '
    /-->/ { split($1, p, ":"); n = length(p); ts = (n == 3 ? p[1] * 3600 + p[2] * 60 + p[3] : p[1] * 60 + p[2]); next }
    /^WEBVTT|^Kind:|^Language:|^NOTE|^[0-9]+$/ || !NF { next }
    { gsub(/<[^>]*>/, ""); if ($0 == last) next; last = $0
      if (start == "") start = ts
      buf = buf " " $0
      if (ts - start >= 30) { printf "[%d:%02d]%s\n", start / 60, start % 60, buf; buf = ""; start = "" } }
    END { if (buf != "") printf "[%d:%02d]%s\n", start / 60, start % 60, buf }' "$1"
}

prepare() { # id url second -> raw/ID.clip.mp4, raw/ID.transcript.txt
  id=$1; url=$2; sec=$3
  s=$((sec > 40 ? sec - 40 : 0)); clip="$OUT/raw/$id.clip.mp4"; text="$OUT/raw/$id.transcript.txt"
  if [ ! -s "$clip" ]; then
    if [ -f "$url" ]; then src=$url
    else
      src="$OUT/raw/$id.source.mp4"
      [ -s "$src" ] || yt-dlp -q --no-warnings -f 'bv*[height<=480]+ba/b[height<=480]/b' --merge-output-format mp4 -o "$src" "$url" \
        || { echo "$id: download failed" >&2; return 1; }
    fi
    ffmpeg -v error -y -ss "$s" -t 180 -i "$src" -vf scale=-2:360 -c:v libx264 -crf 30 -c:a aac -b:a 96k "$clip" \
      || { echo "$id: cannot cut the clip" >&2; return 1; }
  fi
  if [ ! -s "$text" ]; then
    if [ ! -f "$url" ]; then
      yt-dlp -q --no-warnings --skip-download --write-subs --write-auto-subs --sub-langs 'en.*' --sub-format vtt -o "$OUT/raw/$id.%(ext)s" "$url" 2>/dev/null
    fi
    vtt=$(ls "$OUT/raw/$id".*.vtt 2>/dev/null | head -1)
    if [ -z "$vtt" ] && [ -n "${WHISPER_MODEL:-}" ] && command -v whisper-cli >/dev/null; then
      src=${src:-$OUT/raw/$id.source.mp4}; [ -f "$url" ] && src=$url
      ffmpeg -v error -y -i "$src" -vn -ar 16000 -ac 1 "$OUT/raw/$id.wav" \
        && whisper-cli -m "$WHISPER_MODEL" -f "$OUT/raw/$id.wav" -ovtt -of "$OUT/raw/$id.whisper" -np >/dev/null 2>&1
      vtt="$OUT/raw/$id.whisper.vtt"
    fi
    if [ -n "$vtt" ] && [ -s "$vtt" ]; then vtt_to_text "$vtt" > "$text"
    else echo "(no transcript available for this link)" > "$text"; fi
  fi
}

study() { # id second focus -> notes/ID.md
  id=$1; sec=$2; focus=$3; note="$OUT/notes/$id.md"
  [ -s "$note" ] && { echo "$id: note exists"; return 0; }
  dir="$OUT/work/$id"; mkdir -p "$dir" && cp "$OUT/raw/$id.clip.mp4" "$dir/clip.mp4" && cp "$OUT/raw/$id.transcript.txt" "$dir/transcript.txt" || return 1
  at=$((sec > 40 ? 40 : sec))
  prompt="You study how a human video editor makes choices. Two files are in this folder.
- ./clip.mp4: a 3 minute window of a tutorial or breakdown. The moment that matters is near ${at} seconds into the clip (${sec}s in the full video). Watch the whole clip natively WITH ITS SOUND. Do not run ffmpeg, whisper or any other tool on it.
- ./transcript.txt: the transcript of the full video with [m:ss] times. Read it for the lessons outside the clip.
The person who chose this link wrote this focus: \"$focus\".

Study the editor's choice. Write Markdown with exactly these headings:
## Choice
What the editor does, in plain words, with clip timestamps. State what you SAW and what you HEARD separately.
## Both sides of the cut
For the 2 or 3 clearest cuts in the clip: the last second of the outgoing shot, the first second of the incoming shot, and what pulls the viewer into the next shot (matched motion, matched shape or position, sound that leads, sound that continues, a look, a beat). Give clip timestamps.
## What breaks if you remove it
## Why it works
## When to skip it
## How to spot the same problem in a different edit
A concrete symptom an editor or an AI agent can check for in a draft.
## Sound at the cut
What music, effects, voice and silence do at each cut. Levels relative to each other, what starts early, what continues, what stops.
## Other choices in this tutorial
Up to 6 more transferable editing choices from the transcript, each one line: rule, the reason, transcript time.
## Could not verify
Anything you could not see or hear. If you could not hear the audio at all, or could not see the frames, say so on the first line of your answer.
Be specific and short: at most 700 words in total. Watch the clip once, then write. Times to the nearest half second are enough. Numbers (seconds, frames, dB, percent) only when the tutorial gives them. No praise, no filler."
  ( cd "$dir" && if [ -n "${STUDY_VIEWER:-}" ]; then $STUDY_VIEWER "$prompt"; else agy --model "Gemini Carbon (Medium)" --print-timeout 900s -p "$prompt"; fi ) > "$note.tmp" 2> "$OUT/notes/$id.err"
  if grep -q '^## Choice' "$note.tmp" && ! head -3 "$note.tmp" | grep -qi 'could not \(hear\|see\)'; then
    mv "$note.tmp" "$note"; echo "$id: ok"
  else
    mv "$note.tmp" "$OUT/notes/$id.failed.txt"; echo "$id: FAILED (see notes/$id.failed.txt)"; return 1
  fi
}

fail=0; running=0; total=0
while IFS=$'\t' read -r id url sec focus; do
  [ -n "${id:-}" ] || continue
  case $id in \#*) continue ;; esac
  total=$((total + 1))
  ( prepare "$id" "$url" "$sec" && study "$id" "$sec" "$focus" ) &
  running=$((running + 1))
  if [ "$running" -ge "$JOBS" ]; then wait; running=0; fi
done < "$LINKS"
wait

done_count=$(find "$OUT/notes" -name '*.md' | wc -l | tr -d ' ')
failed=$(find "$OUT/notes" -name '*.failed.txt' | sed 's/.*\///; s/\.failed\.txt//' | tr '\n' ' ')
echo "$done_count of $total notes in $OUT/notes. Failed: ${failed:-none}"
[ "$done_count" -ge "$total" ] || fail=1
exit $fail

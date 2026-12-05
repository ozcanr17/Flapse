#!/usr/bin/env bash
set -euo pipefail
video="${1:?Pass a local exported movie}"
test -s "$video"
ffprobe -v error -show_entries 'format=duration,size:stream=codec_name,width,height,r_frame_rate,nb_frames' -of json "$video"
ffmpeg -hide_banner -loglevel error -xerror -i "$video" -f null -

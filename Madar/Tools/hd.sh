#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
case_dir="${1:-$(cat build/madar-last)}"
for PORTRAIT in 0 1;do
  export PORTRAIT
  if [[ "$PORTRAIT" == 1 ]];then export SEQUENCE="$case_dir/portrait";else export SEQUENCE="$case_dir/hd";fi
"$BLENDER" -b --disable-autoexec -t 3 --python-exit-code 1 "$case_dir/Documents/Madar/Projects/أرشيف تجريبي/Edited.blend" -P Madar/Tests/sequence.py
for codec in libx264 libx265;do
  ffmpeg -y -loglevel error -framerate 24 -start_number 1 -i "$SEQUENCE/%07d.png" -pix_fmt yuv420p -threads 2 -c:v "$codec" -movflags +faststart "$SEQUENCE/$codec.mp4"
  ffmpeg -loglevel error -xerror -i "$SEQUENCE/$codec.mp4" -f null -
  ffprobe -v error -select_streams v -show_entries stream=width,height,nb_frames,r_frame_rate,duration,codec_name -of json "$SEQUENCE/$codec.mp4" | python3 -c '
import json,sys,os
v=json.load(sys.stdin)["streams"][0]
assert v["nb_frames"]=="3" and v["r_frame_rate"]=="24/1" and float(v["duration"])==.125 and (v["width"],v["height"])==((1080,1920) if os.environ["PORTRAIT"]=="1" else (1920,1080))
print("HD_VIDEO_PASS",v)'
done
done

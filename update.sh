#!/bin/bash
set -eu
cd "$(dirname "$0")"
umask 077
dest="$HOME/Library/Application Support/Jerry/Engine"
cp {bridge,call,jerry,engine,multilingual,neural,persona,remote12,vision12,world}.py Jerry.txt Jerry.png start12.sh "$dest/"
cp Remote/{index.html,phone.js} "$dest/Remote/"
chmod +x "$dest/start12.sh"
(cd "$dest" && .venv/bin/python -c 'import call,engine,neural,mlx_whisper,aiohttp,qrcode; print("Jerry engine ready")')
bash build.sh

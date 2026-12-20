#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
export PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"
command -v uv >/dev/null || { echo "Install uv and retry"; exit 1; }
dest="$HOME/Library/Application Support/Jerry/Engine"
mkdir -p "$dest"/{Chat,voices,speech,Remote}
uv venv --allow-existing --python 3.12 "$dest/.venv"
uv pip install --python "$dest/.venv/bin/python" -r requirements.txt
uv pip install --target "$dest/voices/runtime11" --python "$dest/.venv/bin/python" --no-deps piper-tts==1.9.2
fetch_model(){
  if [[ ! -s "$dest/$2" ]]; then
    curl -fLSs --retry 3 "https://huggingface.co/$1/${2##*/}" -o "$dest/$2.part"
    mv "$dest/$2.part" "$dest/$2"
  fi
}
for f in config.json weights.npz; do fetch_model mlx-community/whisper-small-mlx/resolve/main "speech/$f"; done
for f in model.config.json phonikud-1.0.onnx piper_medium_{male,female}.onnx; do fetch_model notmax123/piper-medium-heb/resolve/main "voices/$f"; done
for lang in en/en_US/ryan ru/ru_RU/dmitri; do
  base=${lang#*/}; base=${base/\//-}
  for ext in onnx onnx.json; do fetch_model "rhasspy/piper-voices/resolve/main/$lang/medium" "voices/$base-medium.$ext"; done
done
bash update.sh

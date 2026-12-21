# Jerry

<img src="Jerry.png" alt="Jerry, a green-eyed ginger tabby" width="250" align="right">

A Hebrew-first talking cat for Apple Silicon Macs. Jerry plays board games, heckles your moves, hums in meows and reacts to touch. A Metal relief surface animates a single original ginger portrait. The paper look uses flat colour bands. This is a frontal puppet, not a full 360° scan.

**Created by Jonathan Sh.** With love and thanks to Chopin for the inspiration.

### Getting started

Use a recent Apple Silicon Mac with Xcode command line tools, [uv](https://docs.astral.sh/uv/), and the ChatGPT Mac app with a signed-in bundled Codex CLI. Live voice depends on account availability and the experimental Codex realtime interface. The optional Claude mode expects Claude Desktop's bundled CLI at the path in engine.py. No API keys are bundled.

1. Download this repository and unpack it. Review Install.command before running it.
2. In Terminal, change to the unpacked directory and run `bash Install.command`. This downloads Python dependencies and speech weights, builds the app and signs locally. For subsequent source changes quit Jerry and run `bash update.sh`.
3. Open Jerry in your home Applications folder. Choose שיחה חיה for a live call or use the mic for a recorded message. The paw menu contains scenes, outfits and games. Adjust the persona in Jerry.txt and run the update script.

### Data and access

The app keeps local runtime files and conversation history under ~/Library/Application Support/Jerry/Engine. Keep that directory private. Live speech goes to OpenAI. Recorded messages are transcribed locally and text goes to the selected provider. Providers use your existing sign-ins and usage limits. Voice selection may temporarily change the account voice setting. Camera, screen sharing and file tasks are optional. Use only your own devices. Explicit task execution can edit files in the chosen workspace.

The optional phone feature uses cloudflared at /opt/homebrew/bin/cloudflared to start a temporary public tunnel to an authenticated voice client. Anyone with the pairing link can use the session. Keep it secret. Stop the service from the Mac when done. No tunnel is needed for desktop use.

### Dependencies and notices

Run `node arcade-test.cjs` to exercise the games. The bundled chess.js has its [BSD notice](Arcade/chess-LICENSE.txt). The installer obtains [MLX Whisper](https://huggingface.co/mlx-community/whisper-small-mlx), [Hebrew Piper and Phonikud](https://huggingface.co/notmax123/piper-medium-heb) (CC BY-NC 4.0), [Piper voices](https://huggingface.co/rhasspy/piper-voices) including Ryan (non-commercial dataset terms) and Dmitri, and [Piper](https://github.com/OHF-Voice/piper1-gpl) separately. Check each license before redistribution or commercial use. This repository does not grant a commercial license.

### Scene studio

In the 3D cat view choose העולם של ג׳רי → סטודיו. Type a scene or say “Take us to Kyoto at night” or “קח אותנו לקיוטו בלילה”. After the transcript is final, the app asks Codex to create a landscape in an ephemeral session. A new image can take tens of seconds and uses account quota. The current scene stays visible while you talk. Exact repeats load from the local cache. Choose a built-in scene to go back.

To try a different face, choose בחירת דיוקן מהמק and select a front-facing head with open eyes and a closed mouth. Mark the eye on the left of the picture, then the right, then the mouth. Press החלפה. Foreground extraction uses Apple Vision locally. The custom face stays in memory for this session and keeps Jerry’s voice and character. A transparent PNG works best for complex outlines. The relief still uses feline anatomy, so results vary for other animals.

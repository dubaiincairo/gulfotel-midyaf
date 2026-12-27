# background.js

Blur and pictures behind a person in /meet/: `@livekit/track-processors` 0.9.1 with `@mediapipe/tasks-vision` 0.10.14 (both Apache-2.0), bundled once with esbuild:

```bash
echo "module.exports=window.LivekitClient" > shim.cjs
echo "export {BackgroundProcessor} from '@livekit/track-processors'" > e.js
npx esbuild e.js --bundle --format=esm --minify --alias:livekit-client=./shim.cjs --outfile=background.js
```

The pictures in `../bg/` are drawn (navy, night, sand) or a blurred still of our own sign-in film (room). No people in them.

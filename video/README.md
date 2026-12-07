# The film

A 41-second film about Helma, made in code: the picture is a web page photographed frame by frame, the soundtrack is synthesized by a script. Nothing in it was filmed or bought.

| File | What |
|---|---|
| `timeline.js` | What happens when: screens, button presses, captions, where the handheld is. Read by the picture and by the sound |
| `film.html` | Draws second `t` of the film (`seek(t)`). Open `film.html?play` in a browser to watch it without sound |
| `make_soundtrack.py` | The soundtrack: 120 BPM, C minor, drum machine, bass, arpeggio, pads and brass, plus a click for every button press |
| `render.mjs` | Photographs every frame with Chrome and joins them with the soundtrack using ffmpeg |
| `screens/` | Screens the film uses that the website doesn't. The others come from `../site/screens/` |

## Rendering

Needs Node, Google Chrome, ffmpeg and [uv](https://docs.astral.sh/uv/).

```sh
cd video
npm install --no-save playwright-core
uv run make_soundtrack.py          # build/soundtrack.wav
node render.mjs                    # build/helma.mp4, about a minute
node render.mjs --stills 5.6,21.5  # single frames, to check a change
```

The website's copy is a smaller encode of the result:

```sh
ffmpeg -i build/helma.mp4 -c:v libx264 -preset slow -crf 23 -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart ../site/helma.mp4
```

The screens are the app's own: `flutter test test/tools/theme_screens_test.dart test/tools/learn_screens_test.dart` in `app/` writes them to `app/build/screens/`. The handheld is drawn in `../site/device.js`.

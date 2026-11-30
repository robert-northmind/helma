# Learning games: speech and pictures

What the learning games say and show (see [the app's README](../../README.md#learn)):

- `de/`, `sv/`, `en/<clip>.wav`: what the games say (and the listening timer: `timer_*`, a chime and a jingle made by the script, and two sentences; and `power_on` and `power_off`, the sounds for switching on and off, made by the script too) in German, Swedish and English, in Git LFS. Recorded with OpenAI's text-to-speech (voice "marin") by `scripts/make_learn_speech.py`; the voice is computer-generated.
- `pictures/<picture>.png`: a picture for each word, shared by the languages, from [OpenMoji](https://openmoji.org), CC BY-SA 4.0, fetched by `scripts/fetch_learn_pictures.py`. One is drawn for the games instead, by `scripts/draw_learn_igloo.py`: there is no igloo emoji, and "igloo" is a word English needs for the short i.
- `flags/<language>.png`: each language's flag for the Learn screen, from OpenMoji too.

Without a clip the games skip that sentence; without a picture a pale square shows.

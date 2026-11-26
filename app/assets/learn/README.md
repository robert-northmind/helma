# Learning games: speech and pictures

What the learning games say and show (see [the app's README](../../README.md#learn)):

- `de/<clip>.wav`: what the games say, in Git LFS. Recorded with OpenAI's text-to-speech (voice "marin") by `scripts/make_learn_speech.py`; the voice is computer-generated.
- `pictures/<word>.png`: a picture for each word, from [OpenMoji](https://openmoji.org), CC BY-SA 4.0, fetched by `scripts/fetch_learn_pictures.py`.

Without a clip the games skip that sentence; without a picture a pale square shows.

# Learning games: speech and pictures

Generated files the learning games need (see [the app's README](../../README.md#learn)):

- `de/<clip>.wav`: what the games say. `OPENAI_API_KEY=… uv run scripts/make_learn_speech.py` records them with OpenAI's text-to-speech (voice "marin"); the voice is computer-generated. Not committed.
- `pictures/<word>.png`: a picture for each word. `python3 scripts/fetch_learn_pictures.py` fetches them from [OpenMoji](https://openmoji.org), CC BY-SA 4.0.

Without the clips the games run silently; without a picture a pale square shows.
